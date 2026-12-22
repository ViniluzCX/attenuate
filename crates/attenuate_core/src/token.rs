//! Step 1 of verification: structure only, no signatures.
//!
//! Two passes. The first unnests the chain from the leaf, which is the only way
//! to reach the root, and enforces the depth limit. The second validates the
//! links from the root to the leaf and stops at the first violation.

use std::collections::BTreeMap;

use crate::coverage::{valid_action, valid_resource};
use crate::jws::{self, Decoded};
use crate::limits::{MAX_CHAIN_DEPTH, MAX_TOKEN_BYTES};
use crate::strict_json::Json;
use crate::{Capability, Caveat, DenialReason, did_key};

use DenialReason::MalformedToken;

/// One structurally valid link. Its signature has not been checked.
#[derive(Debug, Clone)]
pub struct Link {
    /// Position in the chain, counting from the root (0).
    pub index: usize,
    pub issuer: String,
    pub audience: String,
    pub not_before: i64,
    pub expires_at: i64,
    pub token_id: String,
    pub capabilities: Vec<Capability>,
    pub(crate) header: Json,
    pub(crate) issuer_public_key: [u8; 32],
    pub(crate) signing_input: String,
    pub(crate) signature: Vec<u8>,
}

/// Parses a leaf token into its links, ordered from the root to the leaf.
pub fn parse(token: &str) -> Result<Vec<Link>, DenialReason> {
    unnest(token)?
        .into_iter()
        .enumerate()
        .map(|(index, layer)| build_link(index, layer))
        .collect()
}

fn unnest(token: &str) -> Result<Vec<Decoded>, DenialReason> {
    if token.len() > MAX_TOKEN_BYTES {
        return Err(MalformedToken);
    }

    let mut layers = Vec::new();
    let mut next = Some(token.to_owned());

    while let Some(current) = next {
        if layers.len() == MAX_CHAIN_DEPTH {
            return Err(DenialReason::ChainTooDeep);
        }
        let layer = jws::decode(&current).ok_or(MalformedToken)?;
        next = parent_of(&layer.claims)?;
        layers.push(layer);
    }

    layers.reverse();
    Ok(layers)
}

fn parent_of(claims: &Json) -> Result<Option<String>, DenialReason> {
    let proofs = claims
        .as_object()
        .and_then(|c| c.get("prf"))
        .and_then(Json::as_array)
        .ok_or(MalformedToken)?;

    match proofs {
        [] => Ok(None),
        [Json::String(parent)] => Ok(Some(parent.clone())),
        _ => Err(MalformedToken),
    }
}

fn build_link(index: usize, layer: Decoded) -> Result<Link, DenialReason> {
    check_fields(&layer.header, &["alg", "typ", "kid"])?;
    let claims = check_fields(
        &layer.claims,
        &["iss", "aud", "nbf", "exp", "jti", "att", "prf"],
    )?;

    let issuer = text(claims, "iss")?;
    let issuer_public_key = did_key::decode(issuer).ok_or(MalformedToken)?;
    let audience = text(claims, "aud")?;
    did_key::decode(audience).ok_or(MalformedToken)?;

    let not_before = integer(claims, "nbf")?;
    let expires_at = integer(claims, "exp")?;
    if not_before > expires_at {
        return Err(MalformedToken);
    }

    // 16 bytes in base64url.
    let token_id = text(claims, "jti")?;
    if token_id.len() != 22 || jws::base64url_decode(token_id).is_none_or(|id| id.len() != 16) {
        return Err(MalformedToken);
    }

    let capabilities = match claims.get("att").and_then(Json::as_array) {
        Some(items @ [_, ..]) => items
            .iter()
            .map(parse_capability)
            .collect::<Result<Vec<_>, _>>()?,
        _ => return Err(MalformedToken),
    };

    Ok(Link {
        index,
        issuer: issuer.to_owned(),
        audience: audience.to_owned(),
        not_before,
        expires_at,
        token_id: token_id.to_owned(),
        capabilities,
        header: layer.header.clone(),
        issuer_public_key,
        signing_input: layer.signing_input,
        signature: layer.signature,
    })
}

fn parse_capability(value: &Json) -> Result<Capability, DenialReason> {
    let members = check_fields(value, &["with", "can", "caveats"])?;
    let with = text(members, "with")?;
    let can = text(members, "can")?;
    if !valid_resource(with) || !valid_action(can) {
        return Err(MalformedToken);
    }

    let caveats = members
        .get("caveats")
        .and_then(Json::as_array)
        .ok_or(MalformedToken)?
        .iter()
        .map(parse_caveat)
        .collect::<Result<Vec<_>, _>>()?;

    Ok(Capability {
        with: with.to_owned(),
        can: can.to_owned(),
        caveats,
    })
}

fn parse_caveat(value: &Json) -> Result<Caveat, DenialReason> {
    let members = check_fields(value, &["field", "op", "value"])?;
    match (
        members.get("field"),
        members.get("op"),
        members.get("value"),
    ) {
        (Some(field), Some(op), Some(value)) => Caveat::from_json(field, op, value),
        _ => Err(MalformedToken),
    }
}

/// An object with exactly these fields: none missing, none unknown.
fn check_fields<'a>(
    value: &'a Json,
    fields: &[&str],
) -> Result<&'a BTreeMap<String, Json>, DenialReason> {
    value
        .as_object()
        .filter(|members| {
            members.len() == fields.len() && fields.iter().all(|f| members.contains_key(*f))
        })
        .ok_or(MalformedToken)
}

fn text<'a>(members: &'a BTreeMap<String, Json>, field: &str) -> Result<&'a str, DenialReason> {
    members
        .get(field)
        .and_then(Json::as_str)
        .ok_or(MalformedToken)
}

fn integer(members: &BTreeMap<String, Json>, field: &str) -> Result<i64, DenialReason> {
    members
        .get(field)
        .and_then(Json::as_integer)
        .ok_or(MalformedToken)
}
