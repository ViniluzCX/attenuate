use std::process::ExitCode;

use attenuate_core::strict_json::{self, Json};
use attenuate_core::{Context, ContextValue, Decision, Request, Scalar, verify};
use serde_json::json;

use crate::{Failure, io};

#[derive(clap::Args)]
pub struct Args {
    #[arg(
        help = "Arquivo com o token folha, ou `-` para ler do stdin",
        long,
        value_name = "ARQUIVO"
    )]
    token: String,

    #[arg(
        help = "did:key aceito como emissor da raiz. Pode ser repetido",
        long = "trusted-issuer",
        value_name = "DID",
        required = true
    )]
    trusted_issuers: Vec<String>,

    #[arg(help = "Recurso pedido", long = "with", value_name = "URI")]
    resource: String,

    #[arg(help = "Ação pedida", long = "can", value_name = "AÇÃO")]
    action: String,

    #[arg(
        help = "Contexto do pedido: objeto JSON plano",
        long,
        value_name = "JSON",
        default_value = "{}"
    )]
    context: String,

    #[arg(
        help = "`jti` revogado. Pode ser repetido",
        long = "revoked",
        value_name = "JTI",
        allow_hyphen_values = true
    )]
    revoked_jtis: Vec<String>,

    #[arg(
        help = "Horário da verificação, em segundos Unix. Padrão: agora",
        long,
        value_name = "UNIX"
    )]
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
            "--context: esperado um objeto JSON estrito (só inteiros, sem chave repetida)"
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
