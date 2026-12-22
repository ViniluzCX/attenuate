use std::path::PathBuf;
use std::process::ExitCode;

use attenuate_core::{SigningKey, did_key};

use crate::{Failure, io};

#[derive(clap::Args)]
pub struct Args {
    #[arg(
        help = "Arquivo novo onde gravar a chave privada. Nunca é sobrescrito",
        long,
        value_name = "ARQUIVO"
    )]
    out: PathBuf,
}

pub fn run(args: Args) -> Result<ExitCode, Failure> {
    let mut seed = [0u8; 32];
    getrandom::fill(&mut seed)
        .map_err(|e| io::invalid(format!("sem fonte de aleatoriedade: {e}")))?;

    io::create_key_file(&args.out, &seed)?;
    let public_key = SigningKey::from_bytes(&seed).verifying_key();
    io::print(&did_key::encode(public_key.as_bytes()))?;
    Ok(ExitCode::SUCCESS)
}
