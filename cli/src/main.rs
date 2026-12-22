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

#[derive(Parser)]
#[command(
    name = "attenuate",
    version,
    about = "Tokens de capacidade atenuáveis: chaves, delegação e verificação offline",
    long_about = "Tokens de capacidade atenuáveis: chaves, delegação e verificação offline.\n\n\
                  Códigos de saída: 0 sucesso ou aceito; 1 negado; 2 erro de uso, de leitura ou \
                  token ilegível."
)]
struct Cli {
    #[command(subcommand)]
    command: Command,
}

#[derive(Subcommand)]
enum Command {
    #[command(about = "Gera uma chave Ed25519 e imprime o did:key dela")]
    Keygen(keygen::Args),
    #[command(about = "Mostra os elos de um token, sem verificar assinaturas")]
    Inspect(inspect::Args),
    #[command(about = "Cria um token derivado, com permissões iguais ou menores que as do pai")]
    Delegate(delegate::Args),
    #[command(about = "Verifica a cadeia inteira contra um pedido")]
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
    eprintln!("erro: {message}");
    ExitCode::from(code)
}
