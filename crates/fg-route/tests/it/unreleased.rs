//! Quests WoW Forever does not offer yet, marked `removed` in its database overrides.

use crate::common::repo;
use fg_route::fixture::Fixture;
use fg_route::job::{self, Overrides, PlanRequest};
use fg_route::plan::{Kind, Planner, Stop};
use fg_route::xp::Edition;

/// The status `overrides/database/forever/quests.toml` gives a quest: what `fgd build` writes into
/// the Forever database the planner reads.
fn forever_status(id: i64) -> String {
    let path = repo().join("overrides/database/forever/quests.toml");
    let file: toml::Table = std::fs::read_to_string(path).unwrap().parse().unwrap();
    file["quest"]
        .as_array()
        .unwrap()
        .iter()
        .filter(|q| q["id"].as_integer() == Some(id))
        .find_map(|q| q.get("status").and_then(|s| s.as_str()))
        .unwrap_or("available")
        .to_owned()
}

/// Poisoned Water and Stormers and Rumblers are not planned, and neither is Eye of the Emberseer,
/// which asks for both; their giver's other quests still are.
#[test]
fn forever_does_not_plan_duke_hydraxis_first_tasks() {
    let quest = |id: i64, more: &str| {
        format!(
            "[[quest]]\nid = {id}\nlevel = 5\nmin_level = 1\ngiver = 93200\nstatus = \"{}\"\n{more}\n",
            forever_status(id)
        )
    };
    let world = format!(
        "[[npc]]\nid = 93200\nname = \"Duke Hydraxis\"\nnpc_flags = 2\nfriendly_to = \"H\"\n\
         at = [{{ zone = 14, x = 45.0, y = 60.0 }}]\n{}{}{}{}",
        quest(6804, ""),
        quest(6805, ""),
        quest(6821, "pre_all = [6804, 6805]"),
        quest(93201, ""),
    );
    let conn = Fixture::new(Edition::Forever).toml(&world).open();
    let overrides = Overrides::load_edition(&repo().join("overrides"), Edition::Forever).unwrap();
    let request: PlanRequest = serde_json::from_value(serde_json::json!({
        "race": "orc", "class": "warrior", "from_level": 1, "to_level": 6,
        "required_class_quests": [],
    }))
    .unwrap();
    let p = job::prepare(&conn, &overrides, &request, &|_| {}).unwrap();
    let route = Planner::new(&p.model, &p.world, &p.params, &p.profile).greedy();
    let planned: Vec<i64> = p
        .model
        .quests
        .iter()
        .enumerate()
        .filter(|(i, _)| route.contains(&Stop::quest(*i as u32, Kind::Accept)))
        .map(|(_, q)| q.id)
        .collect();
    assert_eq!(planned, [93201]);
}
