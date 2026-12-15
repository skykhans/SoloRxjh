"""Project class-specific learning, limits, manuals and implemented effects."""
import sys

from build_ordinary_martial import ROOT, compact, contract

OUTPUT = ROOT / "assets/config/qigong.json"


def build():
    learning = contract("气功学习与秘籍")
    limits = {r["project_qigong_id"]: r for r in contract("升级发点")["defined_effective_level_limits"]}
    books = {r["grants_qigong_id"]: r for r in learning["manual_items"]}
    tasks = {r["quest_id"]: r["name"] if "name" in r else contract("神女九十级神秘守卫嘱托")["quest"]["name"]
             for r in learning["special_prerequisite_tasks"]}
    effects = {}
    for owner in ("基础属性气功采用", "精金血气与罡气采用", "射程气功采用", "武功威力气功采用",
                  "范围目标气功采用", "恢复与内功消耗气功", "武功致命气功采用"):
        for row in contract(owner)["bindings"]:
            qid = row["qigong_id"]
            assert limits[qid]["class_id"] == row["class_id"]
            if row["profile_id"] not in {"negative_status_cast_range",
                                          "fighter_noncombo_power", "zhen_extra_four"}:
                effects[qid] = row["profile_id"]
    rows = {}
    for gate in learning["conditions"]:
        qid = gate["qigong_id"]
        limit = limits[qid]
        assert limit["class_id"] == gate["class_id"] and qid not in rows
        entry = {"owner": gate["class_id"], "name": limit["passive"], "level": gate["minimum_level"],
                 "rank": gate["minimum_rank"], "cap": limit["allocated_cap"], "effective_cap": limit["effective_cap"]}
        if gate["required_quest_id"]:
            entry["task"] = tasks[gate["required_quest_id"]]
        elif qid in effects:
            entry["effect"] = effects[qid]
        if gate["manual_id"]:
            book = books[qid]
            assert book["item_id"] == gate["manual_id"] == "manual_" + qid
            assert book["allowed_class_id"] == entry["owner"]
            assert book["purchase_minimum_rank"] == entry["rank"]
            entry.update(book=book["item_id"], title=book["name"], price=book["silver_price"],
                         buy_level=book["purchase_minimum_level"])
        rows[qid] = entry
    assert rows.keys() == limits.keys() and len(rows) == 308 and len(books) == 140
    spreads = {r["item_id"]: r["stats"]["weapon_attack_max"] - r["stats"]["weapon_attack_min"]
               for r in contract("角色初始模板")["items"] if r.get("slot") == "weapon"}
    growth = contract("职业基础成长")
    ratings = {r["class_id"]: {stat: r["base"][stat] for stat in ("accuracy", "evasion")} |
               {stat + "_per_level": r["per_level"][stat] for stat in ("accuracy", "evasion")}
               for r in growth["classes"]}
    assert growth["core_delta_contributions"]["soul"] == {"accuracy": 1, "evasion": 1}
    soul = [0]
    for rank in growth["advancement_core_increments"]:
        assert rank["rank"] == len(soul)
        soul.append(soul[-1] + rank["soul"])
    return ('{\n  "weapon_spreads": ' + compact(spreads) + ',\n  "rank_soul": ' + compact(soul) +
            ',\n  "ratings": ' + compact(ratings) + ',\n  "entries": {\n' +
            ",\n".join("    " + compact(k) + ": " + compact(v) for k, v in rows.items()) + "\n  }\n}\n")


if __name__ == "__main__":
    data = build()
    if "--check" in sys.argv:
        if OUTPUT.read_text(encoding="utf8") != data:
            sys.exit("Qigong data differs from contracts")
    else:
        OUTPUT.write_text(data, encoding="utf8")
