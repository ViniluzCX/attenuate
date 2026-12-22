//! Compact JWS with Ed25519. Decoding and signature checking are kept apart.

use base64::Engine;
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use ed25519_dalek::{Signature, Signer, SigningKey, VerifyingKey};

use crate::strict_json::{self, Json};

pub(crate) struct Decoded {
    pub header: Json,
    pub claims: Json,
    pub signing_input: String,
    pub signature: Vec<u8>,
}

/// Base64url without padding, accepting only the canonical encoding.
pub(crate) fn base64url_decode(text: &str) -> Option<Vec<u8>> {
    URL_SAFE_NO_PAD.decode(text).ok()
}

pub(crate) fn base64url_encode(bytes: impl AsRef<[u8]>) -> String {
    URL_SAFE_NO_PAD.encode(bytes)
}

/// Decodes without checking the signature, which may be empty here.
pub(crate) fn decode(compact: &str) -> Option<Decoded> {
    let mut parts = compact.split('.');
    let (Some(header), Some(claims), Some(signature), None) =
        (parts.next(), parts.next(), parts.next(), parts.next())
    else {
        return None;
    };

    Some(Decoded {
        header: decode_object(header)?,
        claims: decode_object(claims)?,
        signing_input: format!("{header}.{claims}"),
        signature: base64url_decode(signature)?,
    })
}

pub(crate) fn sign(header: &Json, claims: &Json, key: &SigningKey) -> String {
    let signing_input = format!(
        "{}.{}",
        base64url_encode(strict_json::encode(header)),
        base64url_encode(strict_json::encode(claims)),
    );
    let signature = key.sign(signing_input.as_bytes());
    format!("{signing_input}.{}", base64url_encode(signature.to_bytes()))
}

/// Strict verification (section 3): small-order keys and points are refused.
pub(crate) fn valid_signature(
    signing_input: &str,
    signature: &[u8],
    public_key: &[u8; 32],
) -> bool {
    let (Ok(key), Ok(signature)) = (
        VerifyingKey::from_bytes(public_key),
        Signature::from_slice(signature),
    ) else {
        return false;
    };
    key.verify_strict(signing_input.as_bytes(), &signature)
        .is_ok()
}

fn decode_object(part: &str) -> Option<Json> {
    let value = strict_json::decode(&base64url_decode(part)?)?;
    value.as_object().is_some().then_some(value)
}
