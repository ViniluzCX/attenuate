//! Delegation and verification through the binary, from a root token of the vectors.

#![allow(clippy::unwrap_used, clippy::panic, clippy::indexing_slicing)]

use std::fs;
use std::path::{Path, PathBuf};
use std::process::{Command, Output};

use serde_json::{Value, json};

const RESOURCE: &str = "https://api.internal.example/reports/monthly";

fn spec(name: &str) -> Value {
    let path = Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("../spec/vectors")
        .join(name);
    serde_json::from_slice(&fs::read(path).unwrap()).unwrap()
}

fn run(directory: &Path, args: &[&str]) -> Output {
    Command::new(env!("CARGO_BIN_EXE_attenuate"))
        .current_dir(directory)
        .args(args)
        .output()
        .unwrap()
}

fn stdout(output: &Output) -> String {
    assert!(
        output.status.success(),
        "{}",
        String::from_utf8_lossy(&output.stderr)
    );
    String::from_utf8(output.stdout.clone())
        .unwrap()
        .trim()
        .to_owned()
}

struct Scenario {
    directory: PathBuf,
    time: String,
    nbf: String,
    parent_exp: i64,
    issuer: String,
    bob: String,
}

/// The vector's root (issued to Alice), Alice's key and a new key for Bob.
fn scenario(name: &str) -> Scenario {
    let directory = Path::new(env!("CARGO_TARGET_TMPDIR")).join(name);
    let _ = fs::remove_dir_all(&directory);
    fs::create_dir_all(&directory).unwrap();

    let vector = spec("accepted-root-only-internal-api.json");
    let keys = spec("keys.json");
    let alice = keys["test_keys"]
        .as_array()
        .unwrap()
        .iter()
        .find(|key| key["key_label"] == "alice")
        .unwrap();
    fs::write(
        directory.join("root.jwt"),
        vector["token"].as_str().unwrap(),
    )
    .unwrap();
    fs::write(
        directory.join("alice.key"),
        alice["seed_hex"].as_str().unwrap(),
    )
    .unwrap();
    let bob = stdout(&run(&directory, &["keygen", "--out", "bob.key"]));

    let root: Value = serde_json::from_str(&stdout(&run(
        &directory,
        &["inspect", "--token", "root.jwt"],
    )))
    .unwrap();
    let time = vector["verification_time"].as_i64().unwrap();

    Scenario {
        time: time.to_string(),
        nbf: (time - 60).to_string(),
        parent_exp: root["links"][0]["exp"].as_i64().unwrap(),
        issuer: vector["trusted_root_issuers"][0]
            .as_str()
            .unwrap()
            .to_owned(),
        bob,
        directory,
    }
}

impl Scenario {
    fn delegate(&self, key: &str, extra: &[&str]) -> Output {
        let mut args = vec![
            "delegate",
            "--token",
            "root.jwt",
            "--key",
            key,
            "--audience",
            &self.bob,
            "--nbf",
            &self.nbf,
            "--out",
            "leaf.jwt",
        ];
        args.extend_from_slice(extra);
        run(&self.directory, &args)
    }

    fn verify(&self, token: &str, action: &str, method: &str) -> (Option<i32>, Value) {
        let context = json!({"tenant_id": "t-42", "http_method": method}).to_string();
        let output = run(
            &self.directory,
            &[
                "verify",
                "--token",
                token,
                "--trusted-issuer",
                &self.issuer,
                "--with",
                RESOURCE,
                "--can",
                action,
                "--context",
                &context,
                "--time",
                &self.time,
            ],
        );
        (
            output.status.code(),
            serde_json::from_slice(&output.stdout).unwrap(),
        )
    }

    fn assert_refused(&self, output: &Output, denial_reason: &str) {
        let stderr = String::from_utf8_lossy(&output.stderr);
        assert_eq!(output.status.code(), Some(1), "{stderr}");
        assert!(stderr.contains(denial_reason), "{stderr}");
        assert!(output.stdout.is_empty());
        assert!(!self.directory.join("leaf.jwt").exists());
    }
}

fn accepted() -> (Option<i32>, Value) {
    (
        Some(0),
        json!({"authorization_result": "accepted", "denial_reason": null, "failed_link_index": null}),
    )
}

fn denied(denial_reason: &str, index: u64) -> (Option<i32>, Value) {
    (
        Some(1),
        json!({"authorization_result": "denied", "denial_reason": denial_reason, "failed_link_index": index}),
    )
}

#[test]
fn a_delegated_token_only_allows_what_was_delegated() {
    let s = scenario("delegated");

    stdout(&s.delegate(
        "alice.key",
        &[
            "--ttl",
            "1h",
            "--with",
            RESOURCE,
            "--can",
            "reports/*",
            "--caveat",
            "http_method",
            "in",
            r#"["GET"]"#,
        ],
    ));

    assert_eq!(s.verify("leaf.jwt", "reports/read", "GET"), accepted());
    // The root allows both requests below; the derived token does not.
    assert_eq!(s.verify("root.jwt", "reports/read", "POST"), accepted());
    assert_eq!(
        s.verify("leaf.jwt", "reports/read", "POST"),
        denied("caveat_not_satisfied", 1)
    );
    assert_eq!(
        s.verify("leaf.jwt", "users/delete", "GET"),
        denied("capability_not_granted", 1)
    );
}

#[test]
fn a_widened_caveat_is_refused() {
    let s = scenario("widened");

    let output = s.delegate(
        "alice.key",
        &[
            "--ttl",
            "1h",
            "--caveat",
            "http_method",
            "in",
            r#"["GET","DELETE"]"#,
        ],
    );

    s.assert_refused(&output, "caveat_widened");
}

#[test]
fn a_validity_past_the_parent_is_refused_and_never_shortened() {
    let s = scenario("exp");
    let past_parent = (s.parent_exp + 1).to_string();

    s.assert_refused(
        &s.delegate("alice.key", &["--exp", &past_parent]),
        "exp_exceeds_parent",
    );
    s.assert_refused(
        &s.delegate("alice.key", &["--ttl", "3650d"]),
        "exp_exceeds_parent",
    );
}

#[test]
fn only_the_audience_of_the_parent_can_delegate() {
    let s = scenario("audience");

    let output = s.delegate("bob.key", &["--ttl", "1h"]);

    s.assert_refused(&output, "issuer_audience_mismatch");
    assert!(String::from_utf8_lossy(&output.stderr).contains("--key"));
}
