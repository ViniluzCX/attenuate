//! Chain verification in the order of section 9.2. It stops at the first failure.

use crate::jws;
use crate::strict_json::Json;
use crate::{Capability, DenialReason, Link, Request, check_attenuation, did_key, parse};

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Decision {
    /// The leaf capability that authorized the request.
    Accepted(Capability),
    Denied {
        denial_reason: DenialReason,
        /// Counting from the root (0). `None` when no single link is at fault.
        failed_link_index: Option<usize>,
    },
}

type Denial = (DenialReason, Option<usize>);

/// Pure: the decision depends only on the arguments.
pub fn verify(
    token: &str,
    request: &Request,
    trusted_root_issuers: &[String],
    revoked_jtis: &[String],
    verification_time: i64,
) -> Decision {
    verify_with_chain(
        token,
        request,
        trusted_root_issuers,
        revoked_jtis,
        verification_time,
    )
    .0
}

/// Like [`verify`], with the chain once it is authentic: every signature valid,
/// a trusted root and each issuer the audience of its parent. Empty otherwise.
///
/// An authentic chain is returned even when the request is denied, so its links
/// may widen their parents, be expired or be revoked.
pub fn verify_with_chain(
    token: &str,
    request: &Request,
    trusted_root_issuers: &[String],
    revoked_jtis: &[String],
    verification_time: i64,
) -> (Decision, Vec<Link>) {
    match authenticate(token, trusted_root_issuers) {
        Ok(links) => {
            let outcome = check_restrictions(&links, request, revoked_jtis, verification_time);
            (decision(outcome), links)
        }
        Err(denial) => (decision(Err(denial)), Vec::new()),
    }
}

fn decision(outcome: Result<Capability, Denial>) -> Decision {
    outcome.map_or_else(
        |(denial_reason, failed_link_index)| Decision::Denied {
            denial_reason,
            failed_link_index,
        },
        Decision::Accepted,
    )
}

/// Steps 1 to 3: who signed each link.
fn authenticate(token: &str, trusted_root_issuers: &[String]) -> Result<Vec<Link>, Denial> {
    let links = parse(token).map_err(|d| (d, None))?;

    check_signatures(&links)?;

    let Some(root) = links.first() else {
        return Err((DenialReason::MalformedToken, None));
    };
    if !trusted_root_issuers.contains(&root.issuer) {
        return Err((DenialReason::UntrustedRootIssuer, Some(0)));
    }

    check_issuers(&links)?;
    Ok(links)
}

/// Steps 4 to 7: what the authentic chain allows now.
fn check_restrictions(
    links: &[Link],
    request: &Request,
    revoked_jtis: &[String],
    verification_time: i64,
) -> Result<Capability, Denial> {
    let Some(leaf) = links.last() else {
        return Err((DenialReason::MalformedToken, None));
    };

    check_links(links)?;

    each_link(links, |link| {
        if verification_time < link.not_before {
            Err(DenialReason::TokenNotYetValid)
        } else if verification_time >= link.expires_at {
            Err(DenialReason::TokenExpired)
        } else {
            Ok(())
        }
    })?;

    each_link(links, |link| {
        if revoked_jtis.contains(&link.token_id) {
            Err(DenialReason::TokenRevoked)
        } else {
            Ok(())
        }
    })?;

    check_request(leaf, request)
}

/// Step 2: header and signature of each link, from the root.
pub(crate) fn check_signatures(links: &[Link]) -> Result<(), Denial> {
    each_link(links, |link| {
        if !valid_header(link) {
            Err(DenialReason::InvalidHeader)
        } else if !jws::valid_signature(
            &link.signing_input,
            &link.signature,
            &link.issuer_public_key,
        ) {
            Err(DenialReason::InvalidSignature)
        } else {
            Ok(())
        }
    })
}

/// Second half of step 3: each issuer is the audience of its parent.
pub(crate) fn check_issuers(links: &[Link]) -> Result<(), Denial> {
    each_pair(links, |parent, child| {
        if child.issuer == parent.audience {
            Ok(())
        } else {
            Err(DenialReason::IssuerAudienceMismatch)
        }
    })
}

/// Step 4: each link only restricts its parent.
pub(crate) fn check_links(links: &[Link]) -> Result<(), Denial> {
    each_pair(links, check_attenuation)
}

fn valid_header(link: &Link) -> bool {
    let field = |name| {
        link.header
            .as_object()
            .and_then(|h| h.get(name))
            .and_then(Json::as_str)
    };

    field("alg") == Some("EdDSA")
        && field("typ") == Some("cap+jwt")
        && field("kid") == did_key::key_id(&link.issuer).as_deref()
}

fn check_request(leaf: &Link, request: &Request) -> Result<Capability, Denial> {
    let mut first_failure = None;
    let candidates = leaf
        .capabilities
        .iter()
        .filter(|c| c.applies_to(&request.with, &request.can));

    for candidate in candidates {
        match candidate.evaluate_caveats(&request.context) {
            Ok(()) => return Ok(candidate.clone()),
            Err(failure) => {
                first_failure.get_or_insert(failure);
            }
        }
    }

    Err((
        first_failure.unwrap_or(DenialReason::CapabilityNotGranted),
        Some(leaf.index),
    ))
}

fn each_link(
    links: &[Link],
    check: impl Fn(&Link) -> Result<(), DenialReason>,
) -> Result<(), Denial> {
    links
        .iter()
        .try_for_each(|link| check(link).map_err(|d| (d, Some(link.index))))
}

fn each_pair(
    links: &[Link],
    check: impl Fn(&Link, &Link) -> Result<(), DenialReason>,
) -> Result<(), Denial> {
    links
        .iter()
        .zip(links.iter().skip(1))
        .try_for_each(|(parent, child)| check(parent, child).map_err(|d| (d, Some(child.index))))
}
