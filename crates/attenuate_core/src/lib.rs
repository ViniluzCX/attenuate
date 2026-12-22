//! Attenuable capability tokens, as defined in `spec/token-format.md`.
//!
//! Everything here is pure: no database, network or clock. The only source of
//! outside input is the random `jti` of a new link when the caller gives none.

mod attenuation;
mod capability;
mod caveat;
pub mod coverage;
mod delegate;
mod denial;
pub mod did_key;
mod jws;
pub mod limits;
mod request;
pub mod strict_json;
mod token;
mod verify;

pub use attenuation::{check_attenuation, check_capabilities};
pub use capability::Capability;
pub use caveat::{Caveat, Condition, Context, ContextValue, Scalar};
pub use delegate::{Grant, IssueError, delegate, issue_root};
pub use denial::DenialReason;
pub use request::Request;
pub use token::{Link, parse};
pub use verify::{Decision, verify, verify_with_chain};

pub use ed25519_dalek::SigningKey;
