//! Shows that `denied-small-order-key-internal-api` demands strict Ed25519
//! verification and is not denied for any other reason.

#![allow(clippy::unwrap_used, clippy::panic, clippy::indexing_slicing)]

use std::fs;
use std::path::Path;

use attenuate_core::{
    ContextValue, Decision, DenialReason, Request, Scalar, SigningKey, did_key, verify,
};
use base64::Engine;
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use ed25519_dalek::{Signature, Signer, Verifier, VerifyingKey};
use serde_json::Value;

fn read(file: &str) -> Value {
    let directory = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../spec/vectors");
    serde_json::from_slice(&fs::read(directory.join(file)).unwrap()).unwrap()
}

fn vector() -> Value {
    read("denied-small-order-key-internal-api.json")
}

/// The three base64url parts of a compact JWS.
fn parts(token: &str) -> [&str; 3] {
    token.split('.').collect::<Vec<_>>().try_into().unwrap()
}

fn claims(token: &str) -> String {
    String::from_utf8(URL_SAFE_NO_PAD.decode(parts(token)[1]).unwrap()).unwrap()
}

/// Verifies a token against the request and settings of the vector.
fn verify_as_the_vector_does(token: &str) -> Decision {
    let vector = vector();
    let request = &vector["request"];
    let context = request["request_context"]
        .as_object()
        .unwrap()
        .iter()
        .map(|(field, value)| {
            let text = value.as_str().unwrap().to_owned();
            (field.clone(), ContextValue::Scalar(Scalar::String(text)))
        })
        .collect();
    let trusted = [vector["trusted_root_issuers"][0]
        .as_str()
        .unwrap()
        .to_owned()];

    verify(
        token,
        &Request {
            with: request["requested_resource"].as_str().unwrap().to_owned(),
            can: request["requested_action"].as_str().unwrap().to_owned(),
            context,
        },
        &trusted,
        &[],
        vector["verification_time"].as_i64().unwrap(),
    )
}

#[test]
fn the_forged_link_passes_lax_verification_and_fails_strict_verification() {
    let vector = vector();
    let [header, payload, signature] = parts(vector["token"].as_str().unwrap());
    let signing_input = format!("{header}.{payload}");

    let claims: Value = serde_json::from_str(&claims(vector["token"].as_str().unwrap())).unwrap();
    let public_key = did_key::decode(claims["iss"].as_str().unwrap()).unwrap();
    let key = VerifyingKey::from_bytes(&public_key).unwrap();
    let signature = Signature::from_slice(&URL_SAFE_NO_PAD.decode(signature).unwrap()).unwrap();

    assert!(key.is_weak());
    assert!(key.verify(signing_input.as_bytes(), &signature).is_ok());
    assert!(
        key.verify_strict(signing_input.as_bytes(), &signature)
            .is_err()
    );
}

/// The control case: the same two links, with an ordinary key in the place of
/// the small-order one, are accepted. Only the key and the signatures differ.
#[test]
fn the_same_chain_with_an_ordinary_key_is_accepted() {
    let keys = read("keys.json");
    let test_key = |label: &str| {
        let entry = keys["test_keys"]
            .as_array()
            .unwrap()
            .iter()
            .find(|k| k["key_label"] == label)
            .unwrap();
        let hex = entry["seed_hex"].as_str().unwrap();
        let seed: [u8; 32] =
            std::array::from_fn(|i| u8::from_str_radix(&hex[2 * i..2 * i + 2], 16).unwrap());
        SigningKey::from_bytes(&seed)
    };
    let sign = |header: &str, claims: &str, key: &SigningKey| {
        let input = format!(
            "{}.{}",
            URL_SAFE_NO_PAD.encode(header),
            URL_SAFE_NO_PAD.encode(claims)
        );
        let signature = key.sign(input.as_bytes()).to_bytes();
        format!("{input}.{}", URL_SAFE_NO_PAD.encode(signature))
    };
    let header =
        |token: &str| String::from_utf8(URL_SAFE_NO_PAD.decode(parts(token)[0]).unwrap()).unwrap();

    let token = vector()["token"].as_str().unwrap().to_owned();
    let leaf_claims: Value = serde_json::from_str(&claims(&token)).unwrap();
    let root = leaf_claims["prf"][0].as_str().unwrap();

    // The part after "did:key:" appears in iss, aud and kid.
    let multibase = |public_key: &[u8; 32]| did_key::encode(public_key)[8..].to_owned();
    let weak = multibase(&did_key::decode(leaf_claims["iss"].as_str().unwrap()).unwrap());
    let ordinary_key = test_key("alice");
    let ordinary = multibase(ordinary_key.verifying_key().as_bytes());
    let swap = |text: String| text.replace(&weak, &ordinary);

    let new_root = sign(&header(root), &swap(claims(root)), &test_key("issuer"));
    let new_token = sign(
        &swap(header(&token)),
        &swap(claims(&token)).replace(root, &new_root),
        &ordinary_key,
    );

    assert!(matches!(
        verify_as_the_vector_does(&new_token),
        Decision::Accepted(_)
    ));
    assert_eq!(
        verify_as_the_vector_does(&token),
        Decision::Denied {
            denial_reason: DenialReason::InvalidSignature,
            failed_link_index: Some(1),
        }
    );
}
