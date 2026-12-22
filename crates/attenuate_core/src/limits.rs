//! Numeric limits fixed by the spec.

/// Maximum number of links in a chain, counting the root.
pub const MAX_CHAIN_DEPTH: usize = 5;

/// Maximum size of the leaf token, with the whole chain nested.
pub const MAX_TOKEN_BYTES: usize = 16 * 1024;

/// Largest integer both sides can represent exactly: 2^53 - 1.
pub const MAX_SAFE_INTEGER: i64 = 9_007_199_254_740_991;

pub fn is_safe_integer(n: i64) -> bool {
    (-MAX_SAFE_INTEGER..=MAX_SAFE_INTEGER).contains(&n)
}
