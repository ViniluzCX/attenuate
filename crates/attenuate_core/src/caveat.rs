//! Caveats: parsing, evaluation (section 6) and implication (section 6.3).

use std::collections::BTreeMap;
use std::mem::discriminant;

use crate::DenialReason;
use crate::limits::is_safe_integer;
use crate::strict_json::Json;

#[derive(Debug, Clone, PartialEq, Eq, Hash)]
pub enum Scalar {
    String(String),
    Integer(i64),
    Boolean(bool),
}

/// Operator and value together, so that a wrong value type cannot be built.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Condition {
    Lte(i64),
    Lt(i64),
    Gte(i64),
    Gt(i64),
    Eq(Scalar),
    In(Vec<Scalar>),
    Prefix(String),
    Before(i64),
    After(i64),
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Caveat {
    pub field: String,
    pub condition: Condition,
}

/// A value of the request context. `Unsupported` satisfies no caveat.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ContextValue {
    Scalar(Scalar),
    Unsupported,
}

/// Flat request context, `{field: value}`.
pub type Context = BTreeMap<String, ContextValue>;

impl Scalar {
    /// `None` for `null`, arrays and objects.
    pub fn from_json(value: &Json) -> Option<Self> {
        match value {
            Json::String(s) => Some(Scalar::String(s.clone())),
            Json::Integer(n) => Some(Scalar::Integer(*n)),
            Json::Bool(b) => Some(Scalar::Boolean(*b)),
            _ => None,
        }
    }
}

impl Condition {
    pub fn operator(&self) -> &'static str {
        match self {
            Condition::Lte(_) => "lte",
            Condition::Lt(_) => "lt",
            Condition::Gte(_) => "gte",
            Condition::Gt(_) => "gt",
            Condition::Eq(_) => "eq",
            Condition::In(_) => "in",
            Condition::Prefix(_) => "prefix",
            Condition::Before(_) => "before",
            Condition::After(_) => "after",
        }
    }

    /// Whether `actual` satisfies the condition. Wrong types never do.
    pub fn satisfied_by(&self, actual: &Scalar) -> bool {
        use Condition::*;

        match (self, actual) {
            (_, Scalar::Integer(x)) if !is_safe_integer(*x) => false,
            (Lte(v), Scalar::Integer(x)) => x <= v,
            (Lt(v) | Before(v), Scalar::Integer(x)) => x < v,
            (Gte(v), Scalar::Integer(x)) => x >= v,
            (Gt(v) | After(v), Scalar::Integer(x)) => x > v,
            (Eq(v), x) => x == v,
            (In(values), x) => values.contains(x),
            (Prefix(prefix), Scalar::String(x)) => x.starts_with(prefix),
            _ => false,
        }
    }
}

impl Caveat {
    pub(crate) fn from_json(field: &Json, op: &Json, value: &Json) -> Result<Self, DenialReason> {
        let build: fn(&Json) -> Option<Condition> = match op.as_str() {
            Some("lte") => |v| v.as_integer().map(Condition::Lte),
            Some("lt") => |v| v.as_integer().map(Condition::Lt),
            Some("gte") => |v| v.as_integer().map(Condition::Gte),
            Some("gt") => |v| v.as_integer().map(Condition::Gt),
            Some("before") => |v| v.as_integer().map(Condition::Before),
            Some("after") => |v| v.as_integer().map(Condition::After),
            Some("eq") => |v| Scalar::from_json(v).map(Condition::Eq),
            Some("in") => |v| scalar_set(v).map(Condition::In),
            Some("prefix") => |v| v.as_str().map(|s| Condition::Prefix(s.to_owned())),
            _ => return Err(DenialReason::UnknownOperator),
        };

        match (field.as_str(), build(value)) {
            (Some(field), Some(condition)) if !field.is_empty() => Ok(Caveat {
                field: field.to_owned(),
                condition,
            }),
            _ => Err(DenialReason::MalformedCaveat),
        }
    }

    pub(crate) fn to_json(&self) -> Json {
        use Condition::*;

        let value = match &self.condition {
            Lte(v) | Lt(v) | Gte(v) | Gt(v) | Before(v) | After(v) => Json::Integer(*v),
            Eq(v) => scalar_json(v),
            In(values) => Json::Array(values.iter().map(scalar_json).collect()),
            Prefix(v) => Json::String(v.clone()),
        };

        Json::Object(BTreeMap::from([
            ("field".to_owned(), Json::String(self.field.clone())),
            (
                "op".to_owned(),
                Json::String(self.condition.operator().to_owned()),
            ),
            ("value".to_owned(), value),
        ]))
    }

    pub fn evaluate(&self, context: &Context) -> Result<(), DenialReason> {
        match context.get(&self.field) {
            None => Err(DenialReason::CaveatFieldMissing),
            Some(ContextValue::Scalar(actual)) if self.condition.satisfied_by(actual) => Ok(()),
            Some(_) => Err(DenialReason::CaveatNotSatisfied),
        }
    }

    /// Whether every request that satisfies `self` also satisfies `parent`, using
    /// only the two rules of section 6.3. It is conservative.
    pub fn implies(&self, parent: &Caveat) -> bool {
        use Condition::*;

        if self.field != parent.field {
            return false;
        }

        let stricter_same_operator = match (&self.condition, &parent.condition) {
            (Lte(w), Lte(v)) | (Lt(w), Lt(v)) | (Before(w), Before(v)) => w <= v,
            (Gte(w), Gte(v)) | (Gt(w), Gt(v)) | (After(w), After(v)) => w >= v,
            (Eq(w), Eq(v)) => w == v,
            (In(w), In(v)) => w.iter().all(|x| v.contains(x)),
            (Prefix(w), Prefix(v)) => w.starts_with(v),
            _ => false,
        };

        let finite_set_within = match &self.condition {
            Eq(x) => parent.condition.satisfied_by(x),
            In(values) => values.iter().all(|x| parent.condition.satisfied_by(x)),
            _ => false,
        };

        stricter_same_operator || finite_set_within
    }
}

/// Non-empty array of scalars of a single type.
fn scalar_set(value: &Json) -> Option<Vec<Scalar>> {
    let values: Vec<Scalar> = value
        .as_array()?
        .iter()
        .map(Scalar::from_json)
        .collect::<Option<_>>()?;
    let first = discriminant(values.first()?);
    values
        .iter()
        .all(|v| discriminant(v) == first)
        .then_some(values)
}

fn scalar_json(value: &Scalar) -> Json {
    match value {
        Scalar::String(s) => Json::String(s.clone()),
        Scalar::Integer(n) => Json::Integer(*n),
        Scalar::Boolean(b) => Json::Bool(*b),
    }
}
