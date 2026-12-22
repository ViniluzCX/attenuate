//! Root issuance and offline delegation. Delegation refuses to build a link that
//! widens its parent.

use std::collections::BTreeMap;

use ed25519_dalek::SigningKey;

use crate::strict_json::Json;
use crate::verify::{check_issuers, check_links, check_signatures};
use crate::{Capability, DenialReason, Link, check_attenuation, did_key, jws, parse};

/// What a new link grants, and to whom.
#[derive(Debug, Clone)]
pub struct Grant {
    /// `did:key` of the receiver.
    pub audience: String,
    pub capabilities: Vec<Capability>,
    pub not_before: i64,
    pub expires_at: i64,
    /// Random when `None`.
    pub token_id: Option<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum IssueError {
    /// The verifier would deny the resulting chain for this reason.
    Denied(DenialReason),
    RandomnessUnavailable,
}

impl From<DenialReason> for IssueError {
    fn from(denial_reason: DenialReason) -> Self {
        IssueError::Denied(denial_reason)
    }
}

pub fn issue_root(issuer: &SigningKey, grant: Grant) -> Result<String, IssueError> {
    build_link(issuer, grant, Vec::new()).map(|(token, _)| token)
}

/// Delegates from `parent_token`. `delegator` must be the audience of the parent.
///
/// Whether the root issuer is trusted, expiry and revocation are not checked:
/// they depend on the verifier.
pub fn delegate(
    parent_token: &str,
    delegator: &SigningKey,
    grant: Grant,
) -> Result<String, IssueError> {
    let parent_links = parse(parent_token)?;
    check_signatures(&parent_links)
        .and_then(|()| check_issuers(&parent_links))
        .and_then(|()| check_links(&parent_links))
        .map_err(|(denial_reason, _)| denial_reason)?;

    let parent = parent_links.last().ok_or(DenialReason::MalformedToken)?;
    if parent.audience != did_of(delegator) {
        return Err(DenialReason::IssuerAudienceMismatch.into());
    }

    let (token, links) = build_link(delegator, grant, vec![parent_token.to_owned()])?;
    // Checked on the parsed link, that is, on exactly what the verifier will read.
    let child = links.last().ok_or(DenialReason::MalformedToken)?;
    check_attenuation(parent, child)?;

    Ok(token)
}

/// Signs one link and parses the result, so that a token the verifier would
/// reject as malformed is never returned.
fn build_link(
    signer: &SigningKey,
    grant: Grant,
    proofs: Vec<String>,
) -> Result<(String, Vec<Link>), IssueError> {
    let issuer = did_of(signer);
    let key_id = did_key::key_id(&issuer).ok_or(DenialReason::MalformedToken)?;
    let token_id = match grant.token_id {
        Some(token_id) => token_id,
        None => new_token_id()?,
    };

    let header = object([
        ("alg", Json::String("EdDSA".to_owned())),
        ("typ", Json::String("cap+jwt".to_owned())),
        ("kid", Json::String(key_id)),
    ]);
    let claims = object([
        ("iss", Json::String(issuer)),
        ("aud", Json::String(grant.audience)),
        ("nbf", Json::Integer(grant.not_before)),
        ("exp", Json::Integer(grant.expires_at)),
        ("jti", Json::String(token_id)),
        (
            "att",
            Json::Array(grant.capabilities.iter().map(Capability::to_json).collect()),
        ),
        (
            "prf",
            Json::Array(proofs.into_iter().map(Json::String).collect()),
        ),
    ]);

    let token = jws::sign(&header, &claims, signer);
    let links = parse(&token)?;
    Ok((token, links))
}

fn did_of(key: &SigningKey) -> String {
    did_key::encode(key.verifying_key().as_bytes())
}

fn new_token_id() -> Result<String, IssueError> {
    let mut bytes = [0u8; 16];
    getrandom::fill(&mut bytes).map_err(|_| IssueError::RandomnessUnavailable)?;
    Ok(jws::base64url_encode(bytes))
}

fn object<const N: usize>(members: [(&str, Json); N]) -> Json {
    Json::Object(BTreeMap::from(
        members.map(|(key, value)| (key.to_owned(), value)),
    ))
}
