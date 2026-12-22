//! Grammar and coverage of `with` and `can` (section 5).

/// Characters of RFC 3986, without "#". Spaces, controls and "\" are not there.
const URI_PUNCTUATION: &str = "-._~:/?[]@!$&'()*+,;=";

/// Absolute URI that no prefix comparison can be tricked by (section 5.1).
pub fn valid_resource(resource: &str) -> bool {
    let Some((scheme, rest)) = resource.split_once(':') else {
        return false;
    };
    let lowercase = resource.to_ascii_lowercase();

    valid_scheme(scheme)
        && valid_uri_characters(rest)
        && !lowercase.contains("%2e")
        && !lowercase.contains("%2f")
        && !has_dot_segment(rest)
}

/// `*`, or segments separated by `/` with an optional trailing `/*`.
pub fn valid_action(action: &str) -> bool {
    if action == "*" {
        return true;
    }
    let body = action.strip_suffix("/*").unwrap_or(action);
    body.split('/').all(|segment| {
        !segment.is_empty()
            && segment
                .chars()
                .all(|c| c.is_ascii_alphanumeric() || "._-".contains(c))
    })
}

/// Prefix coverage by path segment.
pub fn covers_resource(parent: &str, child: &str) -> bool {
    child == parent
        || child
            .strip_prefix(parent)
            .is_some_and(|rest| parent.ends_with('/') || rest.starts_with('/'))
}

/// Wildcard coverage of actions.
pub fn covers_action(parent: &str, child: &str) -> bool {
    parent == "*"
        || parent == child
        || parent
            .strip_suffix('*')
            .is_some_and(|prefix| prefix.ends_with('/') && child.starts_with(prefix))
}

fn valid_scheme(scheme: &str) -> bool {
    scheme.starts_with(|c: char| c.is_ascii_alphabetic())
        && scheme
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || "+.-".contains(c))
}

fn valid_uri_characters(text: &str) -> bool {
    let mut characters = text.chars();
    while let Some(c) = characters.next() {
        let valid = match c {
            '%' => {
                characters.next().is_some_and(|c| c.is_ascii_hexdigit())
                    && characters.next().is_some_and(|c| c.is_ascii_hexdigit())
            }
            c => c.is_ascii_alphanumeric() || URI_PUNCTUATION.contains(c),
        };
        if !valid {
            return false;
        }
    }
    true
}

fn has_dot_segment(after_scheme: &str) -> bool {
    let path = after_scheme.split('?').next().unwrap_or_default();
    path.split('/')
        .any(|segment| segment == "." || segment == "..")
}
