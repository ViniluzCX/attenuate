#![allow(clippy::unwrap_used, clippy::panic, clippy::indexing_slicing)]

mod support;

use attenuate_core::{
    Capability, Caveat, Condition, Decision, DenialReason, IssueError, delegate, did_key,
    issue_root, parse, verify, verify_with_chain,
};
use support::*;

fn limit(max: i64) -> Capability {
    Capability {
        with: "res://a/".to_owned(),
        can: "x/*".to_owned(),
        caveats: vec![Caveat {
            field: "f".to_owned(),
            condition: Condition::Lte(max),
        }],
    }
}

#[test]
fn a_delegated_chain_is_accepted() {
    let root = issue_root(&key(1), grant(2, vec![limit(10)])).unwrap();
    let token = delegate(&root, &key(2), grant(3, vec![limit(5)])).unwrap();

    let decision = verify(
        &token,
        &request("res://a/b", "x/r", &[("f", 5)]),
        &trusted(1),
        &[],
        NOW,
    );

    assert_eq!(decision, Decision::Accepted(limit(5)));
    assert_eq!(parse(&token).unwrap().len(), 2);
}

#[test]
fn delegation_refuses_to_widen() {
    let root = issue_root(&key(1), grant(2, vec![limit(10)])).unwrap();

    assert_eq!(
        delegate(&root, &key(2), grant(3, vec![limit(11)])),
        Err(IssueError::Denied(DenialReason::CaveatWidened))
    );
    let mut longer = grant(3, vec![limit(5)]);
    longer.expires_at += 1;
    assert_eq!(
        delegate(&root, &key(2), longer),
        Err(IssueError::Denied(DenialReason::ExpExceedsParent))
    );
}

#[test]
fn only_the_audience_can_delegate() {
    let root = issue_root(&key(1), grant(2, vec![limit(10)])).unwrap();

    assert_eq!(
        delegate(&root, &key(3), grant(4, vec![limit(5)])),
        Err(IssueError::Denied(DenialReason::IssuerAudienceMismatch))
    );
}

#[test]
fn the_sixth_link_is_refused() {
    let mut token = issue_root(&key(1), grant(2, vec![limit(10)])).unwrap();
    for signer in 2..=5 {
        token = delegate(&token, &key(signer), grant(signer + 1, vec![limit(10)])).unwrap();
    }

    assert_eq!(
        delegate(&token, &key(6), grant(7, vec![limit(10)])),
        Err(IssueError::Denied(DenialReason::ChainTooDeep))
    );
}

/// The identity point is a public key of order 1. Lax verification accepts the
/// signature `(identity, 0)` for any message, so anyone could sign as this key.
#[test]
fn a_small_order_key_cannot_sign() {
    let mut identity = [0u8; 32];
    identity[0] = 1;
    let mut signature = [0u8; 64];
    signature[0] = 1;

    let mut weak = grant(2, vec![limit(10)]);
    weak.audience = did_key::encode(&identity);
    let root = issue_root(&key(1), weak).unwrap();
    let forged = forge_link(&identity, &signature, &root);

    let decision = verify(
        &forged,
        &request("res://a/b", "x/r", &[("f", 5)]),
        &trusted(1),
        &[],
        NOW,
    );

    assert_eq!(
        decision,
        Decision::Denied {
            denial_reason: DenialReason::InvalidSignature,
            failed_link_index: Some(1),
        }
    );
}

#[test]
fn an_authentic_chain_is_returned_even_when_denied() {
    let root = issue_root(&key(1), grant(2, vec![limit(10)])).unwrap();
    let token = delegate(&root, &key(2), grant(3, vec![limit(5)])).unwrap();

    let (decision, chain) = verify_with_chain(
        &token,
        &request("res://a/b", "x/r", &[("f", 5)]),
        &trusted(1),
        &[],
        NOW + 1_000,
    );

    assert!(matches!(decision, Decision::Denied { .. }));
    assert_eq!(chain.len(), 2);
}

#[test]
fn a_chain_that_is_not_authentic_is_not_returned() {
    let root = issue_root(&key(1), grant(2, vec![limit(10)])).unwrap();
    let ask = request("res://a/b", "x/r", &[("f", 5)]);
    let mut identity = [0u8; 32];
    identity[0] = 1;

    for (token, trusted_issuer, expected) in [
        (
            forge_link(&identity, &[0; 64], &root),
            1,
            DenialReason::InvalidSignature,
        ),
        (signed_link(2, &root), 9, DenialReason::UntrustedRootIssuer),
        (
            signed_link(4, &root),
            1,
            DenialReason::IssuerAudienceMismatch,
        ),
        ("not a token".to_owned(), 1, DenialReason::MalformedToken),
    ] {
        let (decision, chain) = verify_with_chain(&token, &ask, &trusted(trusted_issuer), &[], NOW);

        assert!(
            matches!(decision, Decision::Denied { denial_reason, .. } if denial_reason == expected),
            "{decision:?}"
        );
        assert!(chain.is_empty(), "{expected:?}");
    }
}
