use std::collections::BTreeMap;
use std::path::{Path, PathBuf};
use std::process::ExitCode;

use attenuate_core::strict_json::{self, Json};
use attenuate_core::{
    Capability, DenialReason, Grant, IssueError, Link, SigningKey, delegate, did_key, parse,
};

use crate::{Failure, io};

#[derive(clap::Args)]
#[command(group(clap::ArgGroup::new("validity").required(true).args(["ttl", "exp"])))]
pub struct Args {
    #[arg(
        help = "Arquivo com o token pai, ou `-` para ler do stdin",
        long,
        value_name = "ARQUIVO"
    )]
    token: String,

    #[arg(
        help = "Chave de quem delega. Precisa ser a do `aud` do token pai",
        long,
        value_name = "ARQUIVO"
    )]
    key: PathBuf,

    #[arg(help = "did:key de quem recebe", long, value_name = "DID")]
    audience: String,

    #[arg(help = "Duração a partir do `nbf`: 30s, 15m, 1h ou 7d", long, value_name = "DURAÇÃO", value_parser = parse_duration)]
    ttl: Option<i64>,

    #[arg(
        help = "Instante em que o token deixa de valer, em segundos Unix",
        long,
        value_name = "UNIX"
    )]
    exp: Option<i64>,

    #[arg(
        help = "Início da validade. Padrão: o maior entre agora e o `nbf` do pai",
        long,
        value_name = "UNIX"
    )]
    nbf: Option<i64>,

    #[arg(
        help = "Recurso. Padrão: o da capacidade do pai",
        long = "with",
        value_name = "URI"
    )]
    resource: Option<String>,

    #[arg(
        help = "Ação. Padrão: a da capacidade do pai",
        long = "can",
        value_name = "AÇÃO"
    )]
    action: Option<String>,

    #[arg(
        help = "Restrição, com o valor em JSON (strings entre aspas: '\"t-42\"'). Pode ser repetida. Substitui a herdada de mesmo campo e operador; as demais são acrescentadas",
        long = "caveat",
        num_args = 3,
        value_names = ["CAMPO", "OP", "VALOR"],
        action = clap::ArgAction::Append,
        allow_hyphen_values = true
    )]
    caveats: Vec<String>,

    #[arg(
        help = "Qual capacidade do pai usar como base, contando de 0",
        long,
        value_name = "N"
    )]
    from: Option<usize>,

    #[arg(help = "Arquivo com o array `att` completo do filho, sem herança automática", long, value_name = "ARQUIVO", conflicts_with_all = ["resource", "action", "caveats", "from"])]
    att: Option<PathBuf>,

    #[arg(
        help = "Onde gravar o token. Padrão: stdout",
        long,
        value_name = "ARQUIVO"
    )]
    out: Option<PathBuf>,
}

/// Builds the proposed link. `attenuate_core::delegate` accepts or refuses it.
pub fn run(args: Args) -> Result<ExitCode, Failure> {
    let parent_token = io::read_token(&args.token)?;
    let links = parse(&parent_token)
        .map_err(|d| io::invalid(format!("token pai ilegível: {}", d.as_str())))?;
    let parent = links
        .last()
        .ok_or_else(|| io::invalid("token pai sem elos".to_owned()))?;
    let delegator = io::read_key(&args.key)?;

    let capabilities = match &args.att {
        Some(path) => read_capabilities(path)?,
        None => vec![derive_capability(parent, &args)?],
    };

    let not_before = match args.nbf {
        Some(nbf) => nbf,
        None => io::now()?.max(parent.not_before),
    };
    // Never shortened to fit the parent: the crate refuses with exp_exceeds_parent.
    let expires_at = args
        .exp
        .or_else(|| args.ttl.and_then(|ttl| not_before.checked_add(ttl)))
        .ok_or_else(|| io::invalid("validade fora do intervalo".to_owned()))?;

    let grant = Grant {
        audience: args.audience,
        capabilities,
        not_before,
        expires_at,
        token_id: None,
    };
    // `delegate` checks the parent's `aud` before signing, and the attenuation
    // before returning the token.
    let token = delegate(&parent_token, &delegator, grant)
        .map_err(|error| explain(error, parent, &delegator))?;

    match &args.out {
        Some(path) => io::write_file(path, &format!("{token}\n"))?,
        None => io::print(&token)?,
    }
    Ok(ExitCode::SUCCESS)
}

/// The parent's capability, with what the arguments replace or add.
fn derive_capability(parent: &Link, args: &Args) -> Result<Capability, Failure> {
    let base = match (args.from, parent.capabilities.as_slice()) {
        (Some(n), capabilities) => capabilities.get(n).ok_or_else(|| {
            io::invalid(format!(
                "--from {n}: o pai tem {} capacidade(s)",
                capabilities.len()
            ))
        })?,
        (None, [only]) => only,
        (None, capabilities) => {
            return Err(io::invalid(format!(
                "o pai tem {} capacidades: escolha uma com --from",
                capabilities.len()
            )));
        }
    };

    let (given, _) = args.caveats.as_chunks::<3>();
    let given = given
        .iter()
        .map(|[field, op, value]| caveat_json(field, op, value))
        .collect::<Result<Vec<_>, _>>()?;

    let mut capability = parse_capability(&object([
        (
            "with",
            Json::String(args.resource.clone().unwrap_or_else(|| base.with.clone())),
        ),
        (
            "can",
            Json::String(args.action.clone().unwrap_or_else(|| base.can.clone())),
        ),
        ("caveats", Json::Array(given)),
    ]))?;

    let inherited = base.caveats.iter().filter(|inherited| {
        !capability.caveats.iter().any(|new| {
            new.field == inherited.field
                && new.condition.operator() == inherited.condition.operator()
        })
    });
    capability.caveats = inherited
        .cloned()
        .chain(capability.caveats.iter().cloned())
        .collect();

    Ok(capability)
}

fn caveat_json(field: &str, op: &str, value: &str) -> Result<Json, Failure> {
    let value = strict_json::decode(value.as_bytes()).ok_or_else(|| {
        io::invalid(format!(
            "--caveat {field} {op}: `{value}` não é JSON aceito (strings entre aspas, só inteiros)"
        ))
    })?;

    Ok(object([
        ("field", Json::String(field.to_owned())),
        ("op", Json::String(op.to_owned())),
        ("value", value),
    ]))
}

fn read_capabilities(path: &Path) -> Result<Vec<Capability>, Failure> {
    let text = io::read_file(path)?;
    match strict_json::decode(text.as_bytes()) {
        Some(Json::Array(items)) if !items.is_empty() => {
            items.iter().map(parse_capability).collect()
        }
        _ => Err(io::invalid(format!(
            "{}: esperado um array `att` não vazio, em JSON estrito",
            path.display()
        ))),
    }
}

fn parse_capability(value: &Json) -> Result<Capability, Failure> {
    Capability::from_json(value)
        .map_err(|d| io::invalid(format!("capacidade inválida: {}", d.as_str())))
}

fn explain(error: IssueError, parent: &Link, delegator: &SigningKey) -> Failure {
    let denial_reason = match error {
        IssueError::Denied(denial_reason) => denial_reason,
        IssueError::RandomnessUnavailable => {
            return io::invalid("sem fonte de aleatoriedade".to_owned());
        }
    };
    let code = denial_reason.as_str();
    let did = did_key::encode(delegator.verifying_key().as_bytes());

    match denial_reason {
        DenialReason::IssuerAudienceMismatch if parent.audience != did => Failure::Denied(format!(
            "{code}: a chave de --key é {did}, mas o token pai foi emitido para {}",
            parent.audience
        )),
        // The proposed link would not pass strict parsing.
        DenialReason::MalformedToken => io::invalid(format!(
            "{code}: confira --audience, a validade (nbf ≤ exp) e o tamanho do token"
        )),
        _ => Failure::Denied(format!("{code}: delegação recusada")),
    }
}

fn parse_duration(text: &str) -> Result<i64, String> {
    let units = [('s', 1), ('m', 60), ('h', 3_600), ('d', 86_400)];

    units
        .iter()
        .find_map(|(unit, seconds)| {
            let amount: i64 = text.strip_suffix(*unit)?.parse().ok()?;
            amount.checked_mul(*seconds).filter(|total| *total > 0)
        })
        .ok_or_else(|| "use um número positivo seguido de s, m, h ou d".to_owned())
}

fn object<const N: usize>(members: [(&str, Json); N]) -> Json {
    Json::Object(BTreeMap::from(
        members.map(|(key, value)| (key.to_owned(), value)),
    ))
}
