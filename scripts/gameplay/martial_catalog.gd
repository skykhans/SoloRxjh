extends RefCounted

const PATH := "res://assets/config/martial_catalog.json"
const ORDINARY_PATH := "res://assets/config/ordinary_martial.json"
const ASCENDED_PATH := "res://assets/config/ascended_martial.json"
const LOADER := preload("res://scripts/config_loader.gd")
const AWARDS := preload("res://scripts/gameplay/level_award_history.gd")
static var by_class := {}
static var ordinary := {}
static var ascended := {}
static var rooms := {}
static var manuals := {}
static var practice_by_level := []
static var level_awards := []
const IDENTITY := preload("res://scripts/character_identity_validator.gd")
const ROUTES := {"any": "通用", "lawful": "正派", "evil": "邪派"}
const ASCENDED_HANDLERS := {
	"attack": ["melee_cone", "projectile"],
	"mei_barrier_recovery": ["instant_self_barrier_recovery"],
	"assassin_normal_enhancer": ["toggle_normal_flat_power"],
	"archer_normal_pair": ["toggle_second_normal_projectile"],
	"assassin_bleed_fracture": ["apply_assassin_negative_area"],
	"lu_monster_guard": ["self_monster_direct_guard"],
}
const EFFECT_FIELDS := {
	"toggle_normal_flat_power": ["normal_flat_power", "normal_extra_mana", "duration_steps"],
	"toggle_second_normal_projectile": ["secondary_attack_multiplier_bp", "normal_extra_mana", "duration_steps"],
	"apply_assassin_negative_area": ["bleed_per_tick", "bleed_tick_interval_steps", "bleed_tick_count", "fracture_duration_steps"],
	"self_monster_direct_guard": ["block_chance_bp", "duration_steps"],
}


static func validate(data: Dictionary) -> String:
	var ids := {}
	if data.size() != IDENTITY.CLASS_IDS.size():
		return "武功目录职业数量不符。"
	for cid: String in IDENTITY.CLASS_IDS:
		if not data.get(cid) is Array or data[cid].is_empty():
			return "缺少职业武功：" + cid
		for row: Variant in data[cid]:
			if not row is Dictionary or not row.get("id") is String or row.id.is_empty() or ids.has(row.id):
				return "武功标识缺失或重复：" + cid
			ids[row.id] = true
			if not row.get("name") is String or row.name.is_empty() or not ROUTES.has(row.get("route")):
				return "武功名称或派别无效：" + row.id
			if not row.get("level") is int or row.level < 1 or row.level > 180 or not row.get("rank") is int or row.rank < 0 or row.rank > 12 or row.get("phases") not in [1, 9, 10]:
				return "武功学习条件无效：" + row.id
			if row.rank >= 6 and (not row.get("manual") is String or row.manual.is_empty() or not row.get("price") is int or row.price <= 0):
				return "升天秘籍缺失：" + row.id
	return ""


static func requirements(row: Dictionary, level: int, rank: int, route: String) -> String:
	var missing := PackedStringArray()
	if level < row.level:
		missing.append("等级")
	if rank < row.rank:
		missing.append("转数")
	if row.route != "any" and row.route != route:
		missing.append("派别")
	return "基础条件已满足" if missing.is_empty() else "尚缺" + "、".join(missing)


static func prepare() -> Dictionary:
	if not by_class.is_empty():
		return {"ok": true}
	var catalog := LOADER.read_object(PATH, validate)
	if not catalog.ok:
		return catalog
	var config := LOADER.read_object(ORDINARY_PATH, validate_ordinary)
	if not config.ok:
		return config
	var asc := LOADER.read_object(ASCENDED_PATH, validate_ascended)
	if not asc.ok:
		return asc
	var index := {}
	var higher := {}
	var books := {}
	for cid: String in catalog.data:
		for row: Dictionary in catalog.data[cid]:
			if row.has("manual"):
				var ability: Dictionary = asc.data.abilities.get(row.id, {})
				if ability.is_empty() or ability.stages.size() != row.phases or ability.stages[0].level != row.level:
					return {"ok": false, "error": "升天武功与图鉴不一致：" + row.id}
				ability.owner = cid
				ability.row = row
				ability.action = asc.data.profiles[ability.profile]
				ability.book = "manual_" + row.id
				for i in ability.stages.size():
					ability.stages[i].practice = 10 * row.level * row.level if i == 0 else 0
					ability.stages[i].silver = 100 * row.level if i == 0 else 0
				books[ability.book] = {"category": "manual", "name": row.manual, "stack": 99, "grams": 1, "description": "角色绑定，在武学录中研读。"}
				higher[row.id] = ability
				continue
			var definition: Dictionary = config.data.abilities.get(row.id, {})
			if definition.is_empty() or definition.stages.size() != row.phases or definition.stages[0].level != row.level:
				return {"ok": false, "error": "普通武功与图鉴不一致：" + row.id}
			index[row.id] = {"owner": cid, "row": row, "stages": definition.stages, "action": config.data.profiles[definition.profile]}
	ordinary = index
	ascended = higher
	manuals = books
	rooms = asc.data.rooms
	by_class = catalog.data
	practice_by_level = config.data.practice_by_level
	level_awards = config.data.level_awards
	return {"ok": true}


static func validate_ascended(data: Dictionary) -> String:
	if not data.get("rooms") is Dictionary or data.rooms.size() != 36 or not data.get("profiles") is Dictionary or not data.get("abilities") is Dictionary or data.abilities.size() != 302:
		return "升天武功或修炼场等级表不完整。"
	for level: Variant in data.rooms.values():
		if not level is int or level < 1 or level > 180:
			return "修炼场等级无效。"
	for profile: Variant in data.profiles.values():
		if not profile is Dictionary or not _valid_action(profile) or (profile.handler == "projectile" and profile.get("area_impact_radius_mm") != 3000):
			return "升天动作参数无效。"
	for id: String in data.abilities:
		var entry: Variant = data.abilities[id]
		if not entry is Dictionary or not entry.get("stages") is Array or entry.stages.is_empty() or not entry.get("profile") is String:
			return "缺少升天阶段：" + id
		if not data.profiles.has(entry.profile) or (entry.get("role") == "assassin_bleed_fracture" and not data.abilities.has(entry.get("dependency"))):
			return "升天动作或前置无效：" + id
		var handler: String = data.profiles[entry.profile].handler
		if handler not in ASCENDED_HANDLERS.get(entry.get("role"), []):
			return "升天效果类型不符：" + id
		var fields := ["mp", "targets"]
		fields.append_array(EFFECT_FIELDS.get(handler, ["power"]))
		for i in entry.stages.size():
			var stage: Variant = entry.stages[i]
			if not stage is Dictionary or not stage.get("level") is int or stage.level < 1 or stage.level > 180 or not stage.get("points") is int or stage.points != i:
				return "升天阶段条件无效：" + id
			for field: String in fields:
				if not stage.get(field) is int or stage[field] <= 0:
					return "升天施展参数无效：" + id
	return ""


static func definition_for(id: String) -> Dictionary:
	return ascended[id] if ascended.has(id) else ordinary.get(id, {})


static func validate_ordinary(data: Dictionary) -> String:
	if not data.get("level_awards") is Array or not AWARDS.validate_level_records(data.level_awards).ok:
		return "升级发点表无效。"
	if not data.get("practice_by_level") is Array or data.practice_by_level.size() != 180 or not data.get("profiles") is Dictionary or not data.get("abilities") is Dictionary or data.abilities.size() != 414:
		return "普通武功或历练表不完整。"
	for reward: Variant in data.practice_by_level:
		if not reward is int or reward <= 0:
			return "历练奖励无效。"
	for key: String in data.profiles:
		if not data.profiles[key] is Dictionary or not _valid_action(data.profiles[key]):
			return "普通武功动作无效：" + key
	for id: String in data.abilities:
		var entry: Variant = data.abilities[id]
		if not entry is Dictionary or not data.profiles.has(entry.get("profile")) or not entry.get("stages") is Array or entry.stages.is_empty():
			return "缺少武功动作或阶段：" + id
		for stage: Variant in entry.stages:
			if not stage is Dictionary:
				return "普通武功阶段无效：" + id
			for key: String in ["level", "mp", "power", "targets", "practice", "silver"]:
				if not stage.get(key) is int or stage[key] < (0 if key in ["mp", "practice", "silver"] else 1):
					return "普通武功阶段参数无效：" + id
	return ""


static func _valid_action(action: Dictionary) -> bool:
	if action.get("hp_cost_profile") not in ["explicit_zero", "blood_attack_300bp"]:
		return false
	var positive := ["windup_steps", "recovery_steps", "cooldown_steps"]
	match action.get("handler"):
		"melee_line", "melee_combo":
			positive.append("width_mm")
		"melee_cone":
			positive.append("arc_degrees")
		"projectile":
			positive.append_array(["projectile_speed_mm_per_second", "projectile_radius_mm"])
		"instant_self_barrier_recovery", "toggle_normal_flat_power", "toggle_second_normal_projectile", "self_monster_direct_guard":
			if action.get("range_mm") != 0:
				return false
		"apply_assassin_negative_area":
			if action.get("range_mm") != 3000:
				return false
		_:
			return false
	if action.handler != "instant_self_barrier_recovery" and not EFFECT_FIELDS.has(action.handler):
		positive.append_array(["range_mm", "attack_multiplier_per_hit_bp", "base_secondary_damage_bp"])
	for key: String in positive:
		if not action.get(key) is int or action[key] <= 0:
			return false
	var offsets: Variant = action.get("hit_offsets_in_active_steps")
	if not offsets is Array or offsets.is_empty() or offsets[0] != 0:
		return false
	var previous := -1
	for step: Variant in offsets:
		if not step is int or step <= previous:
			return false
		previous = step
	return (offsets.size() > 1) == (action.handler == "melee_combo")


static func skill(definition: Dictionary, phase: int) -> Dictionary:
	var row: Dictionary = definition.row
	var stage: Dictionary = definition.stages[phase - 1]
	var action: Dictionary = definition.action
	var recovery: bool = action.handler == "instant_self_barrier_recovery"
	var result := {
		"id": row.id, "name": row.name + ("·%d阶" % phase if row.phases > 1 else ""),
		"required_rank": row.rank, "phase": phase, "mp_cost": stage.mp,
		"range": action.range_mm / 1000.0, "cooldown": action.cooldown_steps / 60.0,
		"cooldown_key": action.get("shared_cooldown_group", "barrier_recovery") if recovery else row.id,
		"targets": stage.targets, "recovery": recovery,
	}
	if EFFECT_FIELDS.has(action.handler):
		result.effect = stage
	else:
		result.power = stage.power
		if not recovery:
			result.damage_multiplier = action.attack_multiplier_per_hit_bp / 10000.0
	return result
