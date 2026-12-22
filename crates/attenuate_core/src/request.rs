use crate::Context;

/// What is being asked for: a concrete resource and action, and the values the
/// caveats are evaluated against.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Request {
    pub with: String,
    pub can: String,
    pub context: Context,
}
