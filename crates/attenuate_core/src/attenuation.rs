//! Section 7: whether a child link only restricts its parent. Used both by the
//! verifier and by offline delegation.

use crate::{Capability, DenialReason, Link};

/// Checks capabilities and caveats, then `exp`, then `nbf`.
pub fn check_attenuation(parent: &Link, child: &Link) -> Result<(), DenialReason> {
    check_capabilities(&parent.capabilities, &child.capabilities)?;

    if child.expires_at > parent.expires_at {
        Err(DenialReason::ExpExceedsParent)
    } else if child.not_before < parent.not_before {
        Err(DenialReason::NbfBeforeParent)
    } else {
        Ok(())
    }
}

/// Every child capability must be covered by a single parent capability.
pub fn check_capabilities(parent: &[Capability], child: &[Capability]) -> Result<(), DenialReason> {
    child.iter().try_for_each(|c| check_capability(parent, c))
}

fn check_capability(parent: &[Capability], child: &Capability) -> Result<(), DenialReason> {
    let mut first_failure = None;

    for candidate in parent.iter().filter(|p| p.covers(child)) {
        match check_inheritance(candidate, child) {
            Ok(()) => return Ok(()),
            Err(failure) => {
                first_failure.get_or_insert(failure);
            }
        }
    }

    Err(first_failure.unwrap_or(DenialReason::CapabilityWidened))
}

/// Each parent caveat needs a child caveat that implies it.
fn check_inheritance(parent: &Capability, child: &Capability) -> Result<(), DenialReason> {
    parent.caveats.iter().try_for_each(|inherited| {
        if child.caveats.iter().any(|c| c.implies(inherited)) {
            Ok(())
        } else if child.caveats.iter().any(|c| c.field == inherited.field) {
            Err(DenialReason::CaveatWidened)
        } else {
            Err(DenialReason::CaveatRemoved)
        }
    })
}
