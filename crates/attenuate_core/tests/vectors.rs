#![allow(clippy::unwrap_used, clippy::panic, clippy::indexing_slicing)]

use std::collections::BTreeSet;
use std::fs;
use std::path::Path;

use attenuate_core::{Context, ContextValue, Decision, DenialReason, Request, Scalar, verify};
use serde_json::Value;

fn vectors() -> Vec<(String, Value)> {
    let directory = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../spec/vectors");
    let mut vectors: Vec<_> = fs::read_dir(directory)
        .unwrap()
        .map(|entry| entry.unwrap().path())
        .filter_map(|path| {
            let name = path.file_name()?.to_str()?.to_owned();
            (name.starts_with("accepted-") || name.starts_with("denied-")).then(|| {
                (
                    name,
                    serde_json::from_slice(&fs::read(path).unwrap()).unwrap(),
                )
            })
        })
        .collect();
    vectors.sort_by(|a, b| a.0.cmp(&b.0));
    vectors
}

fn strings(value: &Value) -> Vec<String> {
    value
        .as_array()
        .unwrap()
        .iter()
        .map(|v| v.as_str().unwrap().to_owned())
        .collect()
}

fn context(value: &Value) -> Context {
    value
        .as_object()
        .unwrap()
        .iter()
        .map(|(field, value)| {
            let value = match value {
                Value::String(s) => ContextValue::Scalar(Scalar::String(s.clone())),
                Value::Bool(b) => ContextValue::Scalar(Scalar::Boolean(*b)),
                Value::Number(n) if n.is_i64() => {
                    ContextValue::Scalar(Scalar::Integer(n.as_i64().unwrap()))
                }
                _ => ContextValue::Unsupported,
            };
            (field.clone(), value)
        })
        .collect()
}

#[test]
fn every_vector_reaches_the_expected_result() {
    let vectors = vectors();
    assert!(vectors.len() >= 43, "only {} vectors found", vectors.len());

    let mut mismatches = Vec::new();
    for (name, vector) in &vectors {
        let request = &vector["request"];
        let request = Request {
            with: request["requested_resource"].as_str().unwrap().to_owned(),
            can: request["requested_action"].as_str().unwrap().to_owned(),
            context: context(&request["request_context"]),
        };
        let decision = verify(
            vector["token"].as_str().unwrap(),
            &request,
            &strings(&vector["trusted_root_issuers"]),
            &strings(&vector["revoked_jtis"]),
            vector["verification_time"].as_i64().unwrap(),
        );
        let actual = match decision {
            Decision::Accepted(_) => ("accepted", None, None),
            Decision::Denied {
                denial_reason,
                failed_link_index,
            } => (
                "denied",
                Some(denial_reason.as_str()),
                failed_link_index.map(|i| i as u64),
            ),
        };
        let expected = (
            vector["expected_authorization_result"].as_str().unwrap(),
            vector["expected_denial_reason"].as_str(),
            vector["expected_failed_link_index"].as_u64(),
        );
        if actual != expected {
            mismatches.push(format!("{name}: expected {expected:?}, got {actual:?}"));
        }
    }

    assert!(mismatches.is_empty(), "{}", mismatches.join("\n"));
}

#[test]
fn the_vectors_cover_every_denial_reason() {
    let covered: BTreeSet<String> = vectors()
        .iter()
        .filter_map(|(_, v)| v["expected_denial_reason"].as_str().map(str::to_owned))
        .collect();
    let all: BTreeSet<String> = DenialReason::ALL
        .iter()
        .map(|d| d.as_str().to_owned())
        .collect();

    assert_eq!(covered, all);
}
