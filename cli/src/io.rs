//! Files, stdin, stdout, keys and clock.

use std::fs::{self, OpenOptions};
use std::io::{self, Read, Write};
use std::path::Path;
use std::time::{SystemTime, UNIX_EPOCH};

use attenuate_core::SigningKey;
use attenuate_core::limits::MAX_TOKEN_BYTES;
use serde_json::Value;

use crate::Failure;

/// Reads a token from a file, or from stdin when the source is `-`.
pub fn read_token(source: &str) -> Result<String, Failure> {
    let token = if source == "-" {
        let mut token = String::new();
        // Slack for the line break; the crate refuses a larger token.
        io::stdin()
            .take(MAX_TOKEN_BYTES as u64 + 1024)
            .read_to_string(&mut token)
            .map_err(|e| invalid(format!("não foi possível ler o stdin: {e}")))?;
        token
    } else {
        read_file(Path::new(source))?
    };
    Ok(token.trim().to_owned())
}

pub fn read_file(path: &Path) -> Result<String, Failure> {
    fs::read_to_string(path)
        .map_err(|e| invalid(format!("não foi possível ler {}: {e}", path.display())))
}

pub fn write_file(path: &Path, contents: &str) -> Result<(), Failure> {
    fs::write(path, contents)
        .map_err(|e| invalid(format!("não foi possível gravar {}: {e}", path.display())))
}

/// The key file holds the Ed25519 seed as 64 hexadecimal digits.
pub fn read_key(path: &Path) -> Result<SigningKey, Failure> {
    decode_seed(read_file(path)?.trim())
        .map(|seed| SigningKey::from_bytes(&seed))
        .ok_or_else(|| {
            invalid(format!(
                "{} não é uma chave: esperados 64 dígitos hexadecimais",
                path.display()
            ))
        })
}

/// Never overwrites: losing a key cannot be undone.
pub fn create_key_file(path: &Path, seed: &[u8; 32]) -> Result<(), Failure> {
    let mut options = OpenOptions::new();
    options.write(true).create_new(true);
    #[cfg(unix)]
    std::os::unix::fs::OpenOptionsExt::mode(&mut options, 0o600);

    let hex: String = seed.iter().map(|byte| format!("{byte:02x}")).collect();
    options
        .open(path)
        .and_then(|mut file| writeln!(file, "{hex}"))
        .map_err(|e| invalid(format!("não foi possível criar {}: {e}", path.display())))
}

pub fn print(line: &str) -> Result<(), Failure> {
    writeln!(io::stdout(), "{line}")
        .map_err(|e| invalid(format!("não foi possível escrever a saída: {e}")))
}

pub fn print_json(value: &Value) -> Result<(), Failure> {
    serde_json::to_string_pretty(value)
        .map_err(|e| invalid(format!("não foi possível formatar a saída: {e}")))
        .and_then(|text| print(&text))
}

/// Unix seconds.
pub fn now() -> Result<i64, Failure> {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .ok()
        .and_then(|elapsed| i64::try_from(elapsed.as_secs()).ok())
        .ok_or_else(|| invalid("relógio do sistema inválido".to_owned()))
}

pub fn invalid(message: String) -> Failure {
    Failure::Invalid(message)
}

fn decode_seed(hex: &str) -> Option<[u8; 32]> {
    if hex.len() != 64 || !hex.bytes().all(|b| b.is_ascii_hexdigit()) {
        return None;
    }
    let bytes = (0..64)
        .step_by(2)
        .map(|i| u8::from_str_radix(hex.get(i..i + 2)?, 16).ok())
        .collect::<Option<Vec<_>>>()?;
    bytes.try_into().ok()
}
