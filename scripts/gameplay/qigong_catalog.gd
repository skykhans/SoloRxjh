extends RefCounted

const LOADER := preload("res://scripts/config_loader.gd")
const IDENTITY := preload("res://scripts/character_identity_validator.gd")
const EFFECTS := {
	"max_hp": "每级生命上限 +5",
	"max_mana": "每级内力上限 +5",
	"defense": "每级防御 +1",
	"accuracy": "每级命中评分 +2",
	"evasion": "每级回避评分 +2",
	"defense_and_hp": "每级防御 +1、生命上限 +5",
	"attack_min": "每级攻击下限 +1，最多提升至攻击上限",
	"attack_max": "每级攻击上限 +1",
	"paired_attack": "每级攻击 +5，血气方刚每级使此加成降低 1%",
	"paired_gangqi": "每级罡气 +5，精金百炼每级使此加成降低 1%",
	"music_gangqi_extra": "每级罡气 +3",
	"martial_lethal_critical": "每级攻击武功暴击率 +1%",
	"mei_martial_critical": "每级攻击武功暴击率 +1%、暴击倍率 +0.5%",
	"hp_potion_gain": "每级生命药恢复量 +1%",
	"mana_potion_gain": "每级内力药恢复量 +1%",
	"healing_martial_gain": "每级治疗武功恢复量 +1.5%",
	"martial_mana_reduction": "每级武功内力消耗降低 1%",
	"flat_attack_skill_power": "每级攻击武功威力 +2",
	"sword_monster_skill_power": "每级对怪武功威力 +0.6%",
	"music_skill_power": "每级攻击武功威力 +1%",
	"mei_skill_power": "每级玄武弓武功威力 +2.5%",
	"group_attack_skill_power": "每级群攻武功威力 +1%",
	"spear_secondary_multiplier": "每级群攻副目标伤害比例 +1.5%，上限 80%",
	"bow_effective_range": "每级弓普攻与攻击武功射程 +0.1 米",
	"mei_range_and_base_attack": "每级玄武弓射程 +0.1 米、攻击 +1",
}

static var entries := {}
static var by_class := {}
static var manuals := {}
static var spreads := {}
static var ratings := {}
static var rank_soul := []


static func validate(data: Dictionary) -> String:
	if not data.get("entries") is Dictionary or data.entries.size() != 308 or not data.get("weapon_spreads") is Dictionary or data.weapon_spreads.size() != 14:
		return "气功目录不完整。"
	if not data.get("rank_soul") is Array or data.rank_soul.size() != 13 or not data.get("ratings") is Dictionary:
		return "命中回避成长表不完整。"
	for bonus: Variant in data.rank_soul:
		if not bonus is int or bonus < 0:
			return "转职身法加成无效。"
	for cid: String in IDENTITY.CLASS_IDS:
		var rating: Variant = data.ratings.get(cid)
		for field in ["accuracy", "evasion", "accuracy_per_level", "evasion_per_level"]:
			if not rating is Dictionary or not rating.get(field) is int or rating[field] < 0:
				return "命中回避成长无效：" + cid
	var books := 0
	for id: String in data.entries:
		var row: Variant = data.entries[id]
		if not row is Dictionary or not IDENTITY.CLASS_IDS.has(row.get("owner")) or not row.get("name") is String or row.name.is_empty():
			return "气功身份无效：" + id
		if not row.get("level") is int or row.level < 1 or row.level > 180 or not row.get("rank") is int or row.rank < 0 or row.rank > 12 or row.get("cap") != 20 or row.get("effective_cap") != 40:
			return "气功条件或上限无效：" + id
		if row.has("effect") and (not EFFECTS.has(row.effect) or row.has("task")):
			return "气功效果无效：" + id
		if row.has("book") != (row.rank >= 6):
			return "气功秘籍门槛无效：" + id
		if row.has("book"):
			if row.book != "manual_" + id or not row.get("title") is String or not row.get("buy_level") is int or row.buy_level < row.level or not row.get("price") is int or row.price <= 0:
				return "气功秘籍无效：" + id
			books += 1
	return "" if books == 140 else "气功秘籍数量不符。"


static func prepare() -> Dictionary:
	if not entries.is_empty():
		return {"ok": true}
	var result := LOADER.read_object("res://assets/config/qigong.json", validate)
	if not result.ok:
		return result
	entries = result.data.entries
	spreads = result.data.weapon_spreads
	ratings = result.data.ratings
	rank_soul = result.data.rank_soul
	for cid: String in IDENTITY.CLASS_IDS:
		by_class[cid] = []
	for id: String in entries:
		var row: Dictionary = entries[id]
		row.id = id
		by_class[row.owner].append(row)
		if row.has("book"):
			manuals[row.book] = {"category": "manual", "name": row.title, "stack": 99, "grams": 1, "description": "角色绑定，在气功页研读。"}
	return {"ok": true}
