#![allow(dead_code)]

use attenuate_core::{Capability, ContextValue, Grant, Request, Scalar, SigningKey, did_key};
use base64::Engine;
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use ed25519_dalek::Signer;

pub const NOW: i64 = 1_798_000_000;

/// Fixed test-only keys.
pub fn key(seed: u8) -> SigningKey {
    SigningKey::from_bytes(&[seed; 32])
}

pub fn did(seed: u8) -> String {
    did_key::encode(key(seed).verifying_key().as_bytes())
}

pub fn trusted(seed: u8) -> Vec<String> {
    vec![did(seed)]
}

pub fn grant(audience: u8, capabilities: Vec<Capability>) -> Grant {
    Grant {
        audience: did(audience),
        capabilities,
        not_before: NOW - 100,
        expires_at: NOW + 100,
        token_id: None,
    }
}

pub fn request(with: &str, can: &str, context: &[(&str, i64)]) -> Request {
    Request {
        with: with.to_owned(),
        can: can.to_owned(),
        context: context
            .iter()
            .map(|(f, v)| ((*f).to_owned(), ContextValue::Scalar(Scalar::Integer(*v))))
            .collect(),
    }
}

/// A link really signed by `signer`, whether or not the parent granted it.
pub fn signed_link(signer: u8, parent: &str) -> String {
    let issuer = did(signer);
    let header = format!(
        r#"{{"alg":"EdDSA","typ":"cap+jwt","kid":"{}"}}"#,
        did_key::key_id(&issuer).unwrap_or_default()
    );
    let input = format!(
        "{}.{}",
        URL_SAFE_NO_PAD.encode(header),
        URL_SAFE_NO_PAD.encode(claims(&issuer, parent))
    );
    let signature = key(signer).sign(input.as_bytes()).to_bytes();

    format!("{input}.{}", URL_SAFE_NO_PAD.encode(signature))
}

fn claims(issuer: &str, parent: &str) -> String {
    format!(
        r#"{{"iss":"{issuer}","aud":"{}","nbf":{},"exp":{},"jti":"AAAAAAAAAAAAAAAAAAAAAA","att":[{{"with":"res://a/","can":"x/*","caveats":[{{"field":"f","op":"lte","value":10}}]}}],"prf":["{parent}"]}}"#,
        did(3),
        NOW - 100,
        NOW + 100,
    )
}

/// A link that claims to be signed by `public_key`, with a chosen signature.
pub fn forge_link(public_key: &[u8; 32], signature: &[u8; 64], parent: &str) -> String {
    let issuer = did_key::encode(public_key);
    let header = format!(
        r#"{{"alg":"EdDSA","typ":"cap+jwt","kid":"{}"}}"#,
        did_key::key_id(&issuer).unwrap_or_default()
    );
    format!(
        "{}.{}.{}",
        URL_SAFE_NO_PAD.encode(header),
        URL_SAFE_NO_PAD.encode(claims(&issuer, parent)),
        URL_SAFE_NO_PAD.encode(signature)
    )
}
