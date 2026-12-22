//! Offline CLI for capability tokens. It only reads arguments and files and
//! formats the output: parsing, attenuation and verification belong to
//! `attenuate_core`.

mod delegate;
mod inspect;
mod io;
mod keygen;
mod verify;

use std::process::ExitCode;

use clap::{Parser, Subcommand};

/// Attenuable capability tokens: keys, delegation and offline verification.
///
/// Exit codes: 0 success or accepted; 1 denied; 2 usage or read error, or
/// unreadable token.
#[derive(Parser)]
#[command(name = "attenuate", version)]
struct Cli {
    #[command(subcommand)]
    command: Command,
}

#[derive(Subcommand)]
enum Command {
    /// Generates an Ed25519 key and prints its did:key.
    Keygen(keygen::Args),
    /// Shows the links of a token, without verifying signatures.
    Inspect(inspect::Args),
    /// Creates a derived token, with permissions equal to or narrower than the parent's.
    Delegate(delegate::Args),
    /// Verifies the whole chain against a request.
    Verify(verify::Args),
}

/// Why the command did not succeed.
enum Failure {
    /// Refused by the rules of the spec (exit code 1).
    Denied(String),
    /// Usage or read error, or unreadable token (exit code 2).
    Invalid(String),
}

fn main() -> ExitCode {
    let outcome = match Cli::parse().command {
        Command::Keygen(args) => keygen::run(args),
        Command::Inspect(args) => inspect::run(args),
        Command::Delegate(args) => delegate::run(args),
        Command::Verify(args) => verify::run(args),
    };

    match outcome {
        Ok(code) => code,
        Err(Failure::Denied(message)) => fail(&message, 1),
        Err(Failure::Invalid(message)) => fail(&message, 2),
    }
}

fn fail(message: &str, code: u8) -> ExitCode {
    eprintln!("error: {message}");
    ExitCode::from(code)
}
