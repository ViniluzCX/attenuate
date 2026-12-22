use std::path::PathBuf;
use std::process::ExitCode;

use attenuate_core::{SigningKey, did_key};

use crate::{Failure, io};

#[derive(clap::Args)]
pub struct Args {
    /// New file to write the private key to. Never overwritten.
    #[arg(long, value_name = "FILE")]
    out: PathBuf,
}

pub fn run(args: Args) -> Result<ExitCode, Failure> {
    let mut seed = [0u8; 32];
    getrandom::fill(&mut seed).map_err(|e| io::invalid(format!("no source of randomness: {e}")))?;

    io::create_key_file(&args.out, &seed)?;
    let public_key = SigningKey::from_bytes(&seed).verifying_key();
    io::print(&did_key::encode(public_key.as_bytes()))?;
    Ok(ExitCode::SUCCESS)
}
