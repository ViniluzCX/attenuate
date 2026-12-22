#![allow(clippy::unwrap_used, clippy::panic, clippy::indexing_slicing)]

use attenuate_core::strict_json::{Json, decode};

fn accepted(json: &str) -> bool {
    decode(json.as_bytes()).is_some()
}

#[test]
fn rejects_negative_zero_in_an_object() {
    assert!(!accepted(r#"{"value":-0}"#));
    assert!(!accepted(r#"{"a":1,"b":{"c":-0}}"#));
}

#[test]
fn rejects_negative_zero_in_an_array() {
    assert!(!accepted("[-0]"));
    assert!(!accepted("[1, -0 ,2]"));
}

#[test]
fn keeps_negative_zero_inside_strings() {
    assert!(accepted(r#"{"a":"-0"}"#));
    assert!(accepted(r#"{"-0":"x -0 y"}"#));
    assert!(accepted(r#"{"a":"quote \" then -0"}"#));
    assert!(accepted(r#"{"a":"backslash \\","b":"-0"}"#));
}

#[test]
fn rejects_negative_zero_after_a_string_with_escaped_quotes() {
    assert!(!accepted(r#"{"a":"say \"hi\"","b":-0}"#));
    assert!(!accepted(r#"["ends with backslash \\",-0]"#));
}

#[test]
fn keeps_zero_and_other_negative_integers() {
    assert_eq!(decode(b"0"), Some(Json::Integer(0)));
    assert_eq!(decode(b"-10"), Some(Json::Integer(-10)));
}

#[test]
fn rejects_duplicate_keys_at_any_level() {
    assert!(!accepted(r#"{"a":1,"a":1}"#));
    assert!(!accepted(r#"{"x":[{"a":1,"a":2}]}"#));
    // The same key written with an escape is still the same key.
    assert!(!accepted("{\"a\":1,\"\\u0061\":2}"));
}

#[test]
fn rejects_non_integers_and_unsafe_integers() {
    for number in [
        "1.0",
        "1e3",
        "-0.0",
        "01",
        "9007199254740992",
        "1e400",
        "99999999999999999999",
    ] {
        assert!(!accepted(number), "{number} was accepted");
    }
    assert!(accepted("9007199254740991"));
    assert!(accepted("-9007199254740991"));
}

#[test]
fn rejects_what_is_not_one_strict_json_value() {
    for json in [
        "{} x",
        "{}{}",
        "[1,]",
        "{\"a\":1,}",
        "\u{feff}{}",
        "NaN",
        "\"\\ud800\"",
    ] {
        assert!(!accepted(json), "{json:?} was accepted");
    }
    assert!(decode(&[b'"', 0xFF, b'"']).is_none());
    assert!(!accepted(&format!(
        "{}{}",
        "[".repeat(5000),
        "]".repeat(5000)
    )));
}
