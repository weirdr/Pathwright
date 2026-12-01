//! Characters' profiles the addon saves in its SavedVariables (`PathwrightDB.profiles`, see
//! the addon's Profile.lua): level, quests done and in the log, position, flight paths... for
//! the app to plan a guide from where a character stands. Never part of a contribution.

use crate::lua::{self, Val};
use anyhow::Result;
use std::collections::BTreeSet;
use std::path::PathBuf;

/// The profiles of SavedVariables files (see `collector::find_saved_variables`), as JSON objects
/// (the planner's `StartState`), most recent first; those received from other players carry
/// `"shared": true`. Flight paths also come from the flight maps
/// the collector recorded before the addon kept them in the profile.
pub fn read(files: &[PathBuf]) -> Result<Vec<serde_json::Value>> {
    let mut out = Vec::new();
    for file in files {
        // The renamed addon's file has no profiles.
        if file.ends_with("BrouzQuest.lua") {
            continue;
        }
        let lua = lua::new_lua();
        let Some(db) = lua::load_globals(&lua, file, &["PathwrightDB"])?.pop() else {
            continue;
        };
        for (key, p) in db.field("profiles").str_entries() {
            if p.field("level").int().is_none() {
                continue;
            }
            let mut json = p.to_json();
            let mut flights = BTreeSet::new();
            // Earlier addons also stored nodes with missing state. Until the first verified
            // scan, only the individual observations can establish which nodes were usable.
            if !p.field("flightNames").is_nil() {
                flights.extend(
                    p.field("flights")
                        .entries()
                        .into_iter()
                        .filter(|(_, v)| matches!(v, Val::Bool(true)))
                        .map(|(id, _)| id),
                );
            } else if matches!(p.field("edition").str(), Some("classic" | "tbc")) {
                // On Forever, old collector rows can contain the same false positives as the profile.
                flights = recorded_flights(db.field("characters").field(key));
            }
            json["flights"] = flights.into_iter().collect();
            if json["name"].as_str().is_none_or(str::is_empty) {
                json["name"] = key.into();
            }
            out.push(json);
        }
        // Other players' profiles received in a party (`/pw share`, the addon's Share.lua), for
        // group guides: marked `shared`, under the name of who sent them.
        for (key, p) in db.field("shared").str_entries() {
            if p.field("level").int().is_none() {
                continue;
            }
            let mut json = p.to_json();
            json["name"] = key.into();
            json["shared"] = true.into();
            out.push(json);
        }
    }
    out.sort_by_key(|p| std::cmp::Reverse(p["time"].as_i64().unwrap_or(0)));
    Ok(out)
}

/// Flight paths shown known on the flight maps the collector recorded (`taxi` events).
fn recorded_flights(character: &Val) -> BTreeSet<i64> {
    let mut flights = BTreeSet::new();
    for row in character.field("events").list() {
        if let Some(text) = row.str() {
            if text.split('|').nth(2) != Some("taxi") {
                continue;
            }
            let event = crate::collector::parse_row(text);
            if let Some(nodes) = event.data.as_ref().and_then(|d| d["nodes"].as_array()) {
                for n in nodes {
                    if let (Some(id), Some(0 | 1)) = (n[0].as_i64(), n[1].as_i64()) {
                        flights.insert(id);
                    }
                }
            }
        } else if row.get(3).str() == Some("taxi") {
            for n in row.get(11).field("nodes").list() {
                let id = n.field("id").int().or_else(|| n.get(1).int());
                let state = n.field("state").int().or_else(|| n.get(2).int());
                if let (Some(id), Some(0 | 1)) = (id, state) {
                    flights.insert(id);
                }
            }
        }
    }
    flights
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn profiles_with_flights_from_the_profile_and_the_flight_maps() {
        let dir = std::env::temp_dir().join(format!("fg-profile-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let file = dir.join("Pathwright_Profile.lua");
        std::fs::write(
            &file,
            r#"PathwrightDB = {
                ["characters"] = { ["Brouz-Realm"] = { ["seq"] = 2, ["events"] = {
                    { 1, 100, "taxi", false, false, false, 1411, 50, 50, 12,
                      { ["map"] = 1411, ["nodes"] = { { ["id"] = 25, ["state"] = 0 }, { ["id"] = 22, ["state"] = 2 } } } },
                    { 2, 101, "accept", 788 },
                    "3|102|taxi||||1411||||map=1411;nodes=66:1,77:2,88:3",
                    { 4, 103, "taxi", false, false, false, 1411, 50, 50, 12, { nodes = { { 99, 1 } } } },
                } } },
                ["profiles"] = {
                    ["Brouz-Realm"] = { ["edition"] = "classic", ["level"] = 12, ["xp"] = 3400, ["time"] = 200,
                        ["completed"] = { 4641, 788 }, ["log"] = {}, ["flights"] = { [23] = true } },
                    ["Old-Realm"] = { ["level"] = 5, ["time"] = 300, ["flights"] = { [33] = true, [55] = false }, ["flightNames"] = {} },
                    ["Empty-Realm"] = {},
                },
                ["shared"] = {
                    ["Pata-Realm"] = { ["level"] = 13, ["name"] = "Someone-Else", ["time"] = 100 },
                },
            }"#,
        )
        .unwrap();
        let profiles = read(&[file]).unwrap();
        std::fs::remove_dir_all(&dir).unwrap();
        let names: Vec<&str> = profiles.iter().map(|p| p["name"].as_str().unwrap()).collect();
        assert_eq!(names, ["Old-Realm", "Brouz-Realm", "Pata-Realm"], "most recent first");
        assert_eq!(
            profiles[2]["shared"], true,
            "received from another player, named by its sender"
        );
        assert!(profiles[1].get("shared").is_none());
        assert_eq!(profiles[0]["flights"], serde_json::json!([33]));
        let brouz = &profiles[1];
        assert_eq!(brouz["flights"], serde_json::json!([25, 66, 99]));
        assert_eq!(brouz["completed"], serde_json::json!([4641, 788]));
        assert_eq!(brouz["log"], serde_json::json!([]));
    }
}
