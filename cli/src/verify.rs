use std::process::ExitCode;

use attenuate_core::strict_json::{self, Json};
use attenuate_core::{Context, ContextValue, Decision, Request, Scalar, verify};
use serde_json::json;

use crate::{Failure, io};

#[derive(clap::Args)]
pub struct Args {
    /// File with the leaf token, or `-` to read it from stdin.
    #[arg(long, value_name = "FILE")]
    token: String,

    /// did:key accepted as the root issuer. May be repeated.
    #[arg(long = "trusted-issuer", value_name = "DID", required = true)]
    trusted_issuers: Vec<String>,

    /// Requested resource.
    #[arg(long = "with", value_name = "URI")]
    resource: String,

    /// Requested action.
    #[arg(long = "can", value_name = "ACTION")]
    action: String,

    /// Request context: a flat JSON object.
    #[arg(long, value_name = "JSON", default_value = "{}")]
    context: String,

    /// Revoked `jti`. May be repeated.
    #[arg(long = "revoked", value_name = "JTI", allow_hyphen_values = true)]
    revoked_jtis: Vec<String>,

    /// Verification time, in Unix seconds. Default: now.
    #[arg(long, value_name = "UNIX")]
    time: Option<i64>,
}

pub fn run(args: Args) -> Result<ExitCode, Failure> {
    let token = io::read_token(&args.token)?;
    let request = Request {
        with: args.resource,
        can: args.action,
        context: parse_context(&args.context)?,
    };
    let verification_time = match args.time {
        Some(time) => time,
        None => io::now()?,
    };

    let (authorization_result, denial_reason, failed_link_index, code) = match verify(
        &token,
        &request,
        &args.trusted_issuers,
        &args.revoked_jtis,
        verification_time,
    ) {
        Decision::Accepted(_) => ("accepted", None, None, ExitCode::SUCCESS),
        Decision::Denied {
            denial_reason,
            failed_link_index,
        } => (
            "denied",
            Some(denial_reason.as_str()),
            failed_link_index,
            ExitCode::from(1),
        ),
    };

    io::print_json(&json!({
        "authorization_result": authorization_result,
        "denial_reason": denial_reason,
        "failed_link_index": failed_link_index,
    }))?;
    Ok(code)
}

fn parse_context(text: &str) -> Result<Context, Failure> {
    let Some(Json::Object(members)) = strict_json::decode(text.as_bytes()) else {
        return Err(io::invalid(
            "--context: expected a strict JSON object (integers only, no duplicate keys)"
                .to_owned(),
        ));
    };

    Ok(members
        .into_iter()
        .map(|(field, value)| {
            let value =
                Scalar::from_json(&value).map_or(ContextValue::Unsupported, ContextValue::Scalar);
            (field, value)
        })
        .collect())
}
