//! A capability: resource (`with`), action (`can`) and caveats (section 5).

use std::collections::BTreeMap;

use crate::coverage::{covers_action, covers_resource, valid_action, valid_resource};
use crate::strict_json::Json;
use crate::token::{check_fields, text};
use crate::{Caveat, Context, DenialReason};

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Capability {
    pub with: String,
    pub can: String,
    pub caveats: Vec<Caveat>,
}

impl Capability {
    /// Strict parsing of one capability (sections 5 and 6): exactly the fields of
    /// the spec, a valid `with` and `can`, and known, well-typed caveats.
    pub fn from_json(value: &Json) -> Result<Self, DenialReason> {
        let members = check_fields(value, &["with", "can", "caveats"])?;
        let with = text(members, "with")?;
        let can = text(members, "can")?;
        if !valid_resource(with) || !valid_action(can) {
            return Err(DenialReason::MalformedToken);
        }

        let caveats = members
            .get("caveats")
            .and_then(Json::as_array)
            .ok_or(DenialReason::MalformedToken)?
            .iter()
            .map(parse_caveat)
            .collect::<Result<Vec<_>, _>>()?;

        Ok(Capability {
            with: with.to_owned(),
            can: can.to_owned(),
            caveats,
        })
    }

    pub fn covers(&self, child: &Capability) -> bool {
        covers_resource(&self.with, &child.with) && covers_action(&self.can, &child.can)
    }

    /// Whether this covers a request for a concrete resource and action.
    pub fn applies_to(&self, resource: &str, action: &str) -> bool {
        valid_resource(resource)
            && valid_action(action)
            && !action.contains('*')
            && covers_resource(&self.with, resource)
            && covers_action(&self.can, action)
    }

    /// The failure of the first caveat that does not hold, if any.
    pub fn evaluate_caveats(&self, context: &Context) -> Result<(), DenialReason> {
        self.caveats.iter().try_for_each(|c| c.evaluate(context))
    }

    /// Whether this capability alone authorizes the request.
    pub fn grants(&self, resource: &str, action: &str, context: &Context) -> bool {
        self.applies_to(resource, action) && self.evaluate_caveats(context).is_ok()
    }

    pub fn to_json(&self) -> Json {
        Json::Object(BTreeMap::from([
            ("with".to_owned(), Json::String(self.with.clone())),
            ("can".to_owned(), Json::String(self.can.clone())),
            (
                "caveats".to_owned(),
                Json::Array(self.caveats.iter().map(Caveat::to_json).collect()),
            ),
        ]))
    }
}

fn parse_caveat(value: &Json) -> Result<Caveat, DenialReason> {
    let members = check_fields(value, &["field", "op", "value"])?;
    match (
        members.get("field"),
        members.get("op"),
        members.get("value"),
    ) {
        (Some(field), Some(op), Some(value)) => Caveat::from_json(field, op, value),
        _ => Err(DenialReason::MalformedToken),
    }
}
