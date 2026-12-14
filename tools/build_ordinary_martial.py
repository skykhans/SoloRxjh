"""Project the adopted contracts into the playable ordinary martial skill table."""
import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "assets/config/ordinary_martial.json"


def contract(name):
    return json.loads((ROOT / f"docs/contracts/{name}.v1.json").read_text(encoding="utf8"))


def compact(value):
    return json.dumps(value, ensure_ascii=False, separators=(",", ":"))


def stages(ability, profile, initial):
    level = ability["minimum_level"]
    cost = {"practice": 10 * level ** 2, "silver": 100 * level}
    if "phases" not in ability:
        return [{"level": level, "mp": 4 + math.ceil(level / 5) + profile["mana_cost_offset"],
                 "power": ability.get("flat_power_per_hit", 4 * level),
                 "targets": profile["maximum_targets_per_hit"], **cost}]
    result = []
    for phase in ability["phases"]:
        if "external_phase_ref" in phase:
            phase = initial[ability["ability_id"]]
            cost = {"practice": 0, "silver": 0}
        elif phase["phase"] > 1:
            cost = {"practice": phase["upgrade_practice_cost"], "silver": phase["upgrade_silver_cost"]}
        assert phase["minimum_rank"] == ability["minimum_rank"] and phase["phase"] == len(result) + 1
        power = phase["barrier_recovery_amount"] if ability["kind"] == "barrier_recovery" else phase["flat_power_per_hit"]
        result.append({"level": phase["minimum_level"], "mp": phase["mana_cost"], "power": power,
                       "targets": phase["maximum_targets_per_hit"], **cost})
    assert len(result) == ability["maximum_phase"]
    return result


def build():
    initial = {a["ability_id"]: a["adopted_phases"][0] for a in contract("角色初始模板")["active_ability_definitions"]}
    profiles, skills = {}, {}
    for source in ["六职业普通武功", "乐师格斗普通武功", "英雄普通武功"]:
        data = contract(source)
        for key, profile in data["action_profiles"].items():
            fields = ["handler", "range_mm", "cooldown_steps", "windup_steps", "recovery_steps",
                      "hit_offsets_in_active_steps", "attack_multiplier_per_hit_bp", "base_secondary_damage_bp",
                      "hp_cost_profile", "projectile_speed_mm_per_second", "arc_degrees", "width_mm", "projectile_radius_mm"]
            profiles[key] = {field: profile[field] for field in fields if field in profile}
        for ability in data["abilities"]:
            key = ability["action_profile_id"]
            rows = stages(ability, data["action_profiles"][key], initial)
            skills[ability["ability_id"]] = {"profile": key, "stages": rows}
    rewards = [r["ordinary_monster_base_practice"] for r in contract("等级经验")["records"]]
    lines = ["{", '  "practice_by_level": ' + compact(rewards) + ","]
    lines += ['  "level_awards": [', ",\n".join("    " + compact(row) for row in contract("升级发点")["records"]), "  ],"]
    for name, rows in [("profiles", profiles), ("abilities", skills)]:
        lines += ['  "' + name + '": {', ",\n".join("    " + compact(k) + ": " + compact(v) for k, v in rows.items()),
                  "  }," if name == "profiles" else "  }"]
    return "\n".join(lines + ["}", ""])


if __name__ == "__main__":
    content = build()
    if "--check" in sys.argv:
        if OUTPUT.read_text(encoding="utf8") != content:
            sys.exit("Ordinary martial data differs from contracts")
    else:
        OUTPUT.write_text(content, encoding="utf8")
