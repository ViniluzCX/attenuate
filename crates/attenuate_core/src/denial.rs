//! Every `denial_reason` of section 9.3 of the spec, in verification order.

macro_rules! denial_reasons {
    ($($variant:ident => $text:literal,)+) => {
        #[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
        pub enum DenialReason {
            $($variant,)+
        }

        impl DenialReason {
            pub const ALL: &'static [DenialReason] = &[$(DenialReason::$variant,)+];

            /// The name used in the spec, the vectors and the database.
            pub fn as_str(self) -> &'static str {
                match self {
                    $(DenialReason::$variant => $text,)+
                }
            }
        }
    };
}

denial_reasons! {
    MalformedToken => "malformed_token",
    UnknownOperator => "unknown_operator",
    MalformedCaveat => "malformed_caveat",
    ChainTooDeep => "chain_too_deep",
    InvalidHeader => "invalid_header",
    InvalidSignature => "invalid_signature",
    UntrustedRootIssuer => "untrusted_root_issuer",
    IssuerAudienceMismatch => "issuer_audience_mismatch",
    CapabilityWidened => "capability_widened",
    CaveatRemoved => "caveat_removed",
    CaveatWidened => "caveat_widened",
    ExpExceedsParent => "exp_exceeds_parent",
    NbfBeforeParent => "nbf_before_parent",
    TokenNotYetValid => "token_not_yet_valid",
    TokenExpired => "token_expired",
    TokenRevoked => "token_revoked",
    CapabilityNotGranted => "capability_not_granted",
    CaveatFieldMissing => "caveat_field_missing",
    CaveatNotSatisfied => "caveat_not_satisfied",
}
