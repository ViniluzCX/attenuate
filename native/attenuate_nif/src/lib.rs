//! Thin Rustler layer over `attenuate_core`: converts Elixir terms and calls it.
//!
//! No decision is taken here. Every argument is decoded by hand so that bad input
//! is an `{:error, _}` value instead of an `ArgumentError`.

use std::panic::{self, AssertUnwindSafe};

use attenuate_core::{
    Capability, Caveat, Condition, Context, ContextValue, Decision, Request, Scalar, parse, verify,
};
use rustler::{Atom, Binary, Encoder, Env, MapIterator, Term};

mod atoms {
    rustler::atoms! {
        ok,
        accepted,
        denied,
        error,
        invalid_argument,
        internal_failure,
        with,
        can,
        context,
        caveats,
        field,
        op,
        value,
    }
}

struct Input {
    token: String,
    request: Request,
    trusted_root_issuers: Vec<String>,
    revoked_jtis: Vec<String>,
    verification_time: i64,
}

#[rustler::nif(schedule = "DirtyCpu")]
fn verify_chain<'a>(
    env: Env<'a>,
    token: Term<'a>,
    request: Term<'a>,
    trusted_root_issuers: Term<'a>,
    revoked_jtis: Term<'a>,
    verification_time: Term<'a>,
) -> Term<'a> {
    let Some(input) = decode_input(
        token,
        request,
        trusted_root_issuers,
        revoked_jtis,
        verification_time,
    ) else {
        return (atoms::error(), atoms::invalid_argument()).encode(env);
    };

    // The core denies instead of panicking. This is the last line of defence.
    let outcome = panic::catch_unwind(AssertUnwindSafe(|| {
        verify(
            &input.token,
            &input.request,
            &input.trusted_root_issuers,
            &input.revoked_jtis,
            input.verification_time,
        )
    }));

    outcome
        .ok()
        .and_then(|decision| encode_decision(env, decision))
        .unwrap_or_else(|| (atoms::error(), atoms::internal_failure()).encode(env))
}

/// The `jti` of each link, from the root to the leaf, read by the strict parser.
///
/// NOT TRUSTED: no signature is checked here. These values serve only to look up
/// revocation before `verify_chain`, and say nothing about who issued the token.
/// An unreadable token has none, and `verify_chain` denies it.
#[rustler::nif(schedule = "DirtyCpu")]
fn chain_link_ids<'a>(env: Env<'a>, token: Term<'a>) -> Term<'a> {
    let Ok(token) = token.decode::<Binary>() else {
        return (atoms::error(), atoms::invalid_argument()).encode(env);
    };
    let token = std::str::from_utf8(token.as_slice()).unwrap_or_default();

    panic::catch_unwind(|| {
        parse(token)
            .map(|links| links.into_iter().map(|link| link.token_id).collect())
            .unwrap_or_else(|_| Vec::<String>::new())
    })
    .map(|ids| (atoms::ok(), ids).encode(env))
    .unwrap_or_else(|_| (atoms::error(), atoms::internal_failure()).encode(env))
}

fn decode_input(
    token: Term,
    request: Term,
    trusted_root_issuers: Term,
    revoked_jtis: Term,
    verification_time: Term,
) -> Option<Input> {
    let token: Binary = token.decode().ok()?;

    Some(Input {
        // A token that is not UTF-8 is not a JWS: the core denies the empty one.
        token: std::str::from_utf8(token.as_slice())
            .unwrap_or_default()
            .to_owned(),
        request: decode_request(request)?,
        trusted_root_issuers: trusted_root_issuers.decode().ok()?,
        revoked_jtis: revoked_jtis.decode().ok()?,
        verification_time: verification_time.decode().ok()?,
    })
}

fn decode_request(request: Term) -> Option<Request> {
    let member = |key: Atom| request.map_get(key.to_term(request.get_env())).ok();

    Some(Request {
        with: member(atoms::with())?.decode().ok()?,
        can: member(atoms::can())?.decode().ok()?,
        context: decode_context(member(atoms::context())?)?,
    })
}

/// A flat map with string keys. Values of other types satisfy no caveat.
fn decode_context(context: Term) -> Option<Context> {
    MapIterator::new(context)?
        .map(|(field, value)| Some((field.decode::<String>().ok()?, decode_value(value))))
        .collect()
}

fn decode_value(value: Term) -> ContextValue {
    if let Ok(boolean) = value.decode::<bool>() {
        ContextValue::Scalar(Scalar::Boolean(boolean))
    } else if let Ok(integer) = value.decode::<i64>() {
        ContextValue::Scalar(Scalar::Integer(integer))
    } else if let Ok(text) = value.decode::<String>() {
        ContextValue::Scalar(Scalar::String(text))
    } else {
        ContextValue::Unsupported
    }
}

/// `None` only if the runtime refuses to build a term.
fn encode_decision(env: Env, decision: Decision) -> Option<Term> {
    match decision {
        Decision::Accepted(capability) => {
            Some((atoms::accepted(), encode_capability(env, capability)?).encode(env))
        }
        Decision::Denied {
            denial_reason,
            failed_link_index,
        } => {
            let denial_reason = Atom::from_str(env, denial_reason.as_str()).ok()?;
            Some((atoms::denied(), denial_reason, failed_link_index).encode(env))
        }
    }
}

/// `%{with: _, can: _, caveats: [_]}`
fn encode_capability(env: Env, capability: Capability) -> Option<Term> {
    let caveats = capability
        .caveats
        .into_iter()
        .map(|caveat| encode_caveat(env, caveat))
        .collect::<Option<Vec<_>>>()?;

    Term::map_from_term_arrays(
        env,
        &[
            atoms::with().encode(env),
            atoms::can().encode(env),
            atoms::caveats().encode(env),
        ],
        &[
            capability.with.encode(env),
            capability.can.encode(env),
            caveats.encode(env),
        ],
    )
    .ok()
}

/// `%{field: _, op: _, value: _}`
fn encode_caveat(env: Env, caveat: Caveat) -> Option<Term> {
    use Condition::*;

    let op = caveat.condition.operator();
    let value = match caveat.condition {
        Lte(v) | Lt(v) | Gte(v) | Gt(v) | Before(v) | After(v) => v.encode(env),
        Eq(v) => encode_scalar(env, v),
        In(values) => values
            .into_iter()
            .map(|v| encode_scalar(env, v))
            .collect::<Vec<_>>()
            .encode(env),
        Prefix(v) => v.encode(env),
    };

    Term::map_from_term_arrays(
        env,
        &[
            atoms::field().encode(env),
            atoms::op().encode(env),
            atoms::value().encode(env),
        ],
        &[caveat.field.encode(env), op.encode(env), value],
    )
    .ok()
}

fn encode_scalar(env: Env, scalar: Scalar) -> Term {
    match scalar {
        Scalar::String(s) => s.encode(env),
        Scalar::Integer(n) => n.encode(env),
        Scalar::Boolean(b) => b.encode(env),
    }
}

rustler::init!("Elixir.Attenuate.Native");
