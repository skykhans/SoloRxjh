"""Generate playable ascension stages and training room levels from the adopted tables."""
import sys

from build_ordinary_martial import ROOT, compact, contract

OUTPUT = ROOT / "assets/config/ascended_martial.json"
EFFECTS = {
    "assassin_normal_enhancer": ("normal_flat_power", "normal_extra_mana", "duration_steps"),
    "archer_normal_pair": ("secondary_attack_multiplier_bp", "normal_extra_mana", "duration_steps"),
    "assassin_bleed_fracture": ("bleed_per_tick", "bleed_tick_interval_steps", "bleed_tick_count", "fracture_duration_steps"),
    "lu_monster_guard": ("block_chance_bp", "duration_steps"),
}


def build():
    source = contract("升天武功与秘籍")
    monsters = contract("修炼怪物与刷点")["monsters"]
    rooms = {}
    for monster in monsters:
        assert rooms.setdefault(monster["map_id"], monster["level"]) == monster["level"]
    books = {book["ability_id"]: book for book in source["manuals"]}
    profiles, abilities = {}, {}
    for ability in source["abilities"]:
        aid = ability["ability_id"]
        book = books[aid]
        assert book["item_id"] == "manual_" + aid
        assert book["minimum_level"] == ability["source_learning_level"]
        assert all(book[k] == ability[k] for k in ("minimum_rank", "required_route"))
        role = ability["role"]
        profile = ability["action_profile_id"]
        action = source["action_profiles"][profile]
        if profile not in profiles:
            fields = ("handler", "windup_steps", "recovery_steps", "hit_offsets_in_active_steps",
                      "cooldown_steps", "shared_cooldown_group", "range_mm", "attack_multiplier_per_hit_bp",
                      "base_secondary_damage_bp", "hp_cost_profile", "arc_degrees", "projectile_speed_mm_per_second",
                      "projectile_radius_mm", "area_impact_radius_mm")
            profiles[profile] = {k: action[k] for k in fields if k in action}
            if role != "attack":
                assert action["active_steps"] == 1
                profiles[profile].update(range_mm=action.get("range_mm", 0), hit_offsets_in_active_steps=[0])
        stages = []
        entry = {"role": role, "profile": profile, "stages": stages}
        for index, stage in enumerate(ability["phases"]):
            assert stage["minimum_rank"] == ability["minimum_rank"]
            assert stage["phase"] == index + 1 and stage["prerequisite_phase"] == (index or None)
            assert stage["ascension_point_cost"] == index
            row = {"level": stage["minimum_level"], "points": stage["ascension_point_cost"],
                   "mp": stage["mana_cost"], "targets": stage["maximum_targets"]}
            if role in EFFECTS:
                row.update({k: stage[k] for k in EFFECTS[role]})
            else:
                row["power"] = stage["flat_power_per_hit" if role == "attack" else "barrier_recovery_amount"]
            if role == "assassin_bleed_fracture":
                dep = stage["fracture_first_skill_dependency_id"]
                assert entry.setdefault("dependency", dep) == dep
            stages.append(row)
        abilities[aid] = entry
    lines = ["{", '  "rooms": ' + compact(rooms) + ","]
    for key, rows in [("profiles", profiles), ("abilities", abilities)]:
        lines += [f'  "{key}": {{', ",\n".join("    " + compact(k) + ": " + compact(v) for k, v in rows.items()),
                  "  }," if key == "profiles" else "  }"]
    return "\n".join(lines + ["}", ""])


if __name__ == "__main__":
    content = build()
    if "--check" in sys.argv:
        if OUTPUT.read_text(encoding="utf8") != content:
            sys.exit("Ascension data differs from contracts")
    else:
        OUTPUT.write_text(content, encoding="utf8")
