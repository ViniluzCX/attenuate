//! The central property: no accepted attenuation widens permissions.
//!
//! The domains are tiny on purpose, so that random children are often accepted
//! and random requests often hit the boundaries of the caveats.

#![allow(clippy::unwrap_used, clippy::panic, clippy::indexing_slicing)]

mod support;

use attenuate_core::coverage::{covers_action, covers_resource};
use attenuate_core::{
    Capability, Caveat, Condition, Context, ContextValue, Decision, IssueError, Scalar,
    check_capabilities, delegate, issue_root, verify,
};
use proptest::collection::{btree_map, vec};
use proptest::prelude::*;
use proptest::sample::select;
use proptest::strategy::ValueTree;
use proptest::test_runner::TestRunner;
use support::*;

const RESOURCES: &[&str] = &[
    "res://a",
    "res://a/",
    "res://a/b",
    "res://a/b/",
    "res://a/b/c",
    "res://a/bb",
    "res://z",
];
const ACTIONS: &[&str] = &["*", "x", "x/*", "x/r", "x/y/*", "x/y/z"];
const REQUEST_ACTIONS: &[&str] = &["x", "x/r", "x/y", "x/y/z", "q"];
const FIELDS: &[&str] = &["f", "g"];
const TEXTS: &[&str] = &["", "a", "ab", "abc", "b"];

fn scalar() -> impl Strategy<Value = Scalar> {
    prop_oneof![
        4 => (-1i64..=6).prop_map(Scalar::Integer),
        3 => select(TEXTS).prop_map(|s| Scalar::String(s.to_owned())),
        1 => any::<bool>().prop_map(Scalar::Boolean),
    ]
}

fn scalar_set() -> impl Strategy<Value = Vec<Scalar>> {
    prop_oneof![
        vec((0i64..=5).prop_map(Scalar::Integer), 1..4),
        vec(
            select(TEXTS).prop_map(|s| Scalar::String(s.to_owned())),
            1..4
        ),
    ]
}

fn condition() -> impl Strategy<Value = Condition> {
    let n = 0i64..=5;
    prop_oneof![
        n.clone().prop_map(Condition::Lte),
        n.clone().prop_map(Condition::Lt),
        n.clone().prop_map(Condition::Gte),
        n.clone().prop_map(Condition::Gt),
        n.clone().prop_map(Condition::Before),
        n.prop_map(Condition::After),
        scalar().prop_map(Condition::Eq),
        scalar_set().prop_map(Condition::In),
        select(TEXTS).prop_map(|s| Condition::Prefix(s.to_owned())),
    ]
}

fn caveat() -> impl Strategy<Value = Caveat> {
    (select(FIELDS), condition()).prop_map(|(field, condition)| Caveat {
        field: field.to_owned(),
        condition,
    })
}

fn capability() -> impl Strategy<Value = Capability> {
    (select(RESOURCES), select(ACTIONS), vec(caveat(), 0..3)).prop_map(|(with, can, caveats)| {
        Capability {
            with: with.to_owned(),
            can: can.to_owned(),
            caveats,
        }
    })
}

/// A child built from a parent capability: mostly narrowing, sometimes widening.
fn derived(parent: Capability) -> impl Strategy<Value = Capability> {
    let inherited: Vec<_> = parent
        .caveats
        .iter()
        .map(|c| {
            let field = c.field.clone();
            prop_oneof![
                6 => Just(Some(c.clone())),
                3 => condition().prop_map(move |condition| Some(Caveat {
                    field: field.clone(),
                    condition,
                })),
                1 => Just(None),
            ]
        })
        .collect();

    let resources: Vec<_> = RESOURCES
        .iter()
        .filter(|r| covers_resource(&parent.with, r))
        .collect();
    let actions: Vec<_> = ACTIONS
        .iter()
        .filter(|a| covers_action(&parent.can, a))
        .collect();

    (
        prop_oneof![8 => select(resources).prop_map(|r| *r), 1 => select(RESOURCES)],
        prop_oneof![8 => select(actions).prop_map(|a| *a), 1 => select(ACTIONS)],
        inherited,
        vec(caveat(), 0..2),
    )
        .prop_map(|(with, can, inherited, extra)| Capability {
            with: with.to_owned(),
            can: can.to_owned(),
            caveats: inherited.into_iter().flatten().chain(extra).collect(),
        })
}

fn parent_and_child() -> impl Strategy<Value = (Vec<Capability>, Vec<Capability>)> {
    vec(capability(), 1..3).prop_flat_map(|parent| {
        let narrowed = select(parent.clone()).prop_flat_map(derived);
        let child = vec(prop_oneof![9 => narrowed, 1 => capability()], 1..3);
        (Just(parent), child)
    })
}

fn context() -> impl Strategy<Value = Context> {
    let value = prop_oneof![
        19 => scalar().prop_map(ContextValue::Scalar),
        1 => Just(ContextValue::Unsupported),
    ];
    btree_map(select(FIELDS).prop_map(str::to_owned), value, 0..=2)
}

type Asked = (&'static str, &'static str, Context);

fn random_request() -> impl Strategy<Value = Asked> {
    (select(RESOURCES), select(REQUEST_ACTIONS), context())
}

/// Values on and around the boundaries of the caveats on `field`.
fn boundary_values(capabilities: &[Capability], field: &str) -> Vec<Scalar> {
    use Condition::*;

    let mut values = vec![Scalar::Integer(0)];
    for caveat in capabilities.iter().flat_map(|c| &c.caveats) {
        if caveat.field != field {
            continue;
        }
        match &caveat.condition {
            Lte(v) | Lt(v) | Gte(v) | Gt(v) | Before(v) | After(v) => {
                values.extend([v - 1, *v, v + 1].map(Scalar::Integer));
            }
            Eq(v) => values.push(v.clone()),
            In(set) => values.extend(set.clone()),
            Prefix(p) => values.extend([p.clone(), format!("{p}x")].map(Scalar::String)),
        }
    }
    values
}

/// A request aimed at one child capability, with boundary values of both sides.
fn targeted_request(
    parent: &[Capability],
    child: &[Capability],
) -> impl Strategy<Value = Asked> + use<> {
    let both = [parent, child].concat();
    let [f, g] = ["f", "g"].map(|field| boundary_values(&both, field));

    select(child.to_vec()).prop_flat_map(move |target| {
        let mut resources: Vec<_> = RESOURCES
            .iter()
            .filter(|r| covers_resource(&target.with, r))
            .collect();
        if resources.is_empty() {
            resources = RESOURCES.iter().collect();
        }
        let mut actions: Vec<_> = REQUEST_ACTIONS
            .iter()
            .filter(|a| covers_action(&target.can, a))
            .collect();
        if actions.is_empty() {
            actions = REQUEST_ACTIONS.iter().collect();
        }
        (
            select(resources).prop_map(|r| *r),
            select(actions).prop_map(|a| *a),
            select(f.clone()),
            select(g.clone()),
        )
            .prop_map(|(with, can, f, g)| {
                let context = [("f", f), ("g", g)]
                    .map(|(field, value)| (field.to_owned(), ContextValue::Scalar(value)));
                (with, can, Context::from(context))
            })
    })
}

/// A parent, a child and requests to try against both.
fn scenario() -> impl Strategy<Value = (Vec<Capability>, Vec<Capability>, Vec<Asked>)> {
    parent_and_child().prop_flat_map(|(parent, child)| {
        let requests = vec(
            prop_oneof![1 => random_request(), 4 => targeted_request(&parent, &child)],
            200,
        );
        (Just(parent), Just(child), requests)
    })
}

fn allows(capabilities: &[Capability], with: &str, can: &str, context: &Context) -> bool {
    capabilities.iter().any(|c| c.grants(with, can, context))
}

proptest! {
    #![proptest_config(ProptestConfig::with_cases(2000))]

    #[test]
    fn an_accepted_attenuation_never_widens(
        (parent, child, requests) in scenario(),
    ) {
        if check_capabilities(&parent, &child).is_ok() {
            for (with, can, context) in &requests {
                if allows(&child, with, can, context) {
                    prop_assert!(
                        allows(&parent, with, can, context),
                        "widened for {with} {can} {context:?}"
                    );
                }
            }
        }
    }

    #[test]
    fn coverage_is_transitive(
        a in select(RESOURCES), b in select(RESOURCES), c in select(RESOURCES),
        x in select(ACTIONS), y in select(ACTIONS), z in select(ACTIONS),
    ) {
        if covers_resource(a, b) && covers_resource(b, c) {
            prop_assert!(covers_resource(a, c));
        }
        if covers_action(x, y) && covers_action(y, z) {
            prop_assert!(covers_action(x, z));
        }
    }
}

proptest! {
    #![proptest_config(ProptestConfig::with_cases(500))]

    /// The same property through real tokens.
    #[test]
    fn a_delegated_token_never_allows_more_than_its_parent(
        (parent, child, requests) in scenario(),
    ) {
        let root = issue_root(&key(1), grant(2, parent.clone())).unwrap();

        match delegate(&root, &key(2), grant(3, child.clone())) {
            Ok(token) => {
                for (with, can, context) in requests.iter().take(40) {
                    let request = attenuate_core::Request {
                        with: (*with).to_owned(),
                        can: (*can).to_owned(),
                        context: context.clone(),
                    };
                    let decide = |t: &str| verify(t, &request, &trusted(1), &[], NOW);
                    if matches!(decide(&token), Decision::Accepted(_)) {
                        let parent_accepts = matches!(decide(&root), Decision::Accepted(_));
                        prop_assert!(parent_accepts, "parent denied what the child accepts");
                    }
                }
            }
            Err(IssueError::Denied(denial_reason)) => {
                prop_assert_eq!(check_capabilities(&parent, &child), Err(denial_reason));
            }
            Err(other) => prop_assert!(false, "{other:?}"),
        }
    }

    #[test]
    fn a_tampered_token_is_never_accepted(
        position in any::<prop::sample::Index>(),
        replacement in select(
            "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_."
                .chars()
                .collect::<Vec<_>>(),
        ),
    ) {
        let open = Capability { with: "res://a/".to_owned(), can: "*".to_owned(), caveats: vec![] };
        let root = issue_root(&key(1), grant(2, vec![open.clone()])).unwrap();
        let token = delegate(&root, &key(2), grant(3, vec![open])).unwrap();

        let mut tampered: Vec<char> = token.chars().collect();
        let at = position.index(tampered.len());
        prop_assume!(tampered[at] != replacement);
        tampered[at] = replacement;
        let tampered: String = tampered.into_iter().collect();

        let decision = verify(&tampered, &request("res://a/b", "x", &[]), &trusted(1), &[], NOW);
        let denied = matches!(decision, Decision::Denied { .. });
        prop_assert!(denied, "a tampered token was accepted");
    }
}

/// Guards the properties above against passing because nothing was accepted.
#[test]
fn the_generator_produces_accepted_children_that_grant_something() {
    let mut runner = TestRunner::deterministic();
    let strategy = scenario();
    let (mut accepted, mut granting, mut narrower) = (0, 0, 0);

    for _ in 0..2000 {
        let (parent, child, requests) = strategy.new_tree(&mut runner).unwrap().current();
        if check_capabilities(&parent, &child).is_ok() {
            accepted += 1;
            granting += usize::from(requests.iter().any(|(w, c, x)| allows(&child, w, c, x)));
            narrower += usize::from(child != parent);
        }
    }

    println!("accepted {accepted}, granting {granting}, different from parent {narrower}");
    assert!(accepted >= 400 && granting >= 250 && narrower >= 300);
}

/// Every condition the generators can build, over the same tiny domains.
fn all_conditions() -> Vec<Condition> {
    use Condition::*;

    let integers: Vec<Scalar> = (0..=5).map(Scalar::Integer).collect();
    let texts: Vec<Scalar> = TEXTS
        .iter()
        .map(|s| Scalar::String((*s).to_owned()))
        .collect();
    let booleans = [Scalar::Boolean(false), Scalar::Boolean(true)];

    let mut conditions = Vec::new();
    for v in 0..=5 {
        conditions.extend([Lte(v), Lt(v), Gte(v), Gt(v), Before(v), After(v)]);
    }
    for x in integers.iter().chain(&texts).chain(&booleans) {
        conditions.push(Eq(x.clone()));
    }
    for domain in [&integers, &texts] {
        for first in domain {
            for second in domain {
                conditions.push(In(vec![first.clone(), second.clone()]));
            }
        }
    }
    conditions.extend(TEXTS.iter().map(|s| Prefix((*s).to_owned())));
    conditions
}

/// Exhaustive, so that an off-by-one in any operator cannot slip through.
#[test]
fn implication_is_sound_for_every_pair_of_conditions() {
    let conditions = all_conditions();
    let values: Vec<Scalar> = (-2..=7)
        .map(Scalar::Integer)
        .chain(
            TEXTS
                .iter()
                .chain(&["aa", "abcd", "ba", "x"])
                .map(|s| Scalar::String((*s).to_owned())),
        )
        .chain([Scalar::Boolean(false), Scalar::Boolean(true)])
        .collect();
    let caveat = |condition: &Condition| Caveat {
        field: "f".to_owned(),
        condition: condition.clone(),
    };
    let mut implications = 0;

    for child in &conditions {
        for parent in &conditions {
            if !caveat(child).implies(&caveat(parent)) {
                continue;
            }
            implications += 1;
            for value in values.iter().filter(|v| child.satisfied_by(v)) {
                assert!(
                    parent.satisfied_by(value),
                    "{child:?} implies {parent:?}, but only the child accepts {value:?}"
                );
            }
        }
    }

    assert!(implications > 500, "only {implications} implications");
}

/// Coverage defined independently, over path segments. The central property
/// cannot catch a wrong coverage rule, because it evaluates parent and child
/// with that same rule.
fn segments(path: &str) -> Vec<&str> {
    path.strip_suffix('/').unwrap_or(path).split('/').collect()
}

fn below(parent: &[&str], child: &[&str]) -> bool {
    child.len() > parent.len() && child.starts_with(parent)
}

#[test]
fn coverage_matches_a_segment_model() {
    for parent in RESOURCES {
        for child in RESOURCES {
            let expected =
                parent == child || below(&segments(parent), &child.split('/').collect::<Vec<_>>());
            assert_eq!(covers_resource(parent, child), expected, "{parent} {child}");
        }
    }
    for parent in ACTIONS {
        for child in ACTIONS.iter().chain(REQUEST_ACTIONS) {
            let expected = *parent == "*"
                || parent == child
                || parent.strip_suffix("/*").is_some_and(|prefix| {
                    below(&segments(prefix), &child.split('/').collect::<Vec<_>>())
                });
            assert_eq!(covers_action(parent, child), expected, "{parent} {child}");
        }
    }
}
