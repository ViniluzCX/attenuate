//! `did:key` identifiers for Ed25519 public keys.

const PREFIX: &str = "did:key:";
const MULTIBASE_PREFIX: &str = "did:key:z";
const ED25519_MULTICODEC: [u8; 2] = [0xED, 0x01];
/// An Ed25519 `did:key` is 56 bytes. The bound keeps base58 decoding cheap.
const MAX_DID_BYTES: usize = 64;

pub fn encode(public_key: &[u8; 32]) -> String {
    let mut bytes = ED25519_MULTICODEC.to_vec();
    bytes.extend_from_slice(public_key);
    format!("{MULTIBASE_PREFIX}{}", bs58::encode(bytes).into_string())
}

/// Extracts the 32 key bytes of a well-formed Ed25519 `did:key`. Whether they
/// are a usable curve point is only checked when a signature is verified.
pub fn decode(did: &str) -> Option<[u8; 32]> {
    if did.len() > MAX_DID_BYTES {
        return None;
    }
    let encoded = did.strip_prefix(MULTIBASE_PREFIX)?;
    let bytes = bs58::decode(encoded).into_vec().ok()?;
    let public_key: [u8; 32] = bytes.strip_prefix(&ED25519_MULTICODEC)?.try_into().ok()?;
    (encode(&public_key) == did).then_some(public_key)
}

/// The key identifier of a `did:key`: `<did>#<multibase part>`.
pub fn key_id(did: &str) -> Option<String> {
    did.strip_prefix(PREFIX)
        .map(|fragment| format!("{did}#{fragment}"))
}
