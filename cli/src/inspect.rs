use std::process::ExitCode;

use attenuate_core::{Capability, Link, parse};
use serde_json::{Value, json};

use crate::{Failure, io};

#[derive(clap::Args)]
pub struct Args {
    #[arg(
        help = "Arquivo com o token, ou `-` para ler do stdin",
        long,
        value_name = "ARQUIVO"
    )]
    token: String,
}

pub fn run(args: Args) -> Result<ExitCode, Failure> {
    let links = parse(&io::read_token(&args.token)?)
        .map_err(|d| io::invalid(format!("token ilegível: {}", d.as_str())))?;

    io::print_json(&json!({
        "signatures_verified": false,
        "links": links.iter().map(describe).collect::<Vec<_>>(),
    }))?;
    Ok(ExitCode::SUCCESS)
}

fn describe(link: &Link) -> Value {
    json!({
        "index": link.index,
        "iss": link.issuer,
        "aud": link.audience,
        "nbf": link.not_before,
        "exp": link.expires_at,
        "jti": link.token_id,
        "att": link.capabilities.iter().map(Capability::to_json).collect::<Vec<_>>(),
    })
}
