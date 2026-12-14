extends RefCounted

const CATALOG: Script = preload("res://scripts/character_template_catalog.gd")
const TEMPLATE_QUEST_IDS := [
	"ref_QREF-63790-018", "ref_QREF-63789-018", "adv_04", "adv_05", "adv_05_rumor",
	"adv_06", "adv_07", "adv_08", "adv_09", "adv_10", "adv_11", "adv_12",
]
const EMPTY_CHARACTER_FIELDS := {
	"martial_merit": 0, "network_receipts": {}, "pending_player_trade": null,
	"portable_travel_channel_or_null": null, "poetry_practice_boost": null,
	"cave_anger_experience_boost": null, "zixia_effect_or_null": null,
	"faction_merit_trial": {"active_challenge_ref_or_null": null, "attempt_receipts": []},
	"adv10_proof_trial": {"active_challenge_ref_or_null": null, "attempt_receipts": []},
	"hero_weapon_progression": {"receipts": [], "reward_stages": []},
	"dongling_qigong90": {
		"state": "not_accepted", "attempt_id_or_null": null, "branch_id_or_null": null,
		"stage_index_or_null": null, "stage_receipts": [], "cancelled_attempt_receipts": [],
		"final_receipt_or_null": null,
	},
}
const SOURCES := {
	"life": ["死亡与复活保存.v1.json", "/persistent_state/initial"],
	"rage_meter": ["怒气出血与血雨恶魔.v1.json", "/rage/persistent_state/initial"],
	"stamina_regeneration": ["战斗命中与减伤.v1.json", "/stamina_regeneration/persistent_state/initial"],
	"effects": ["角色效果根.v1.json", "/initial_value"],
	"ascended_martial": ["升天武功与秘籍.v1.json", "/persistent_learning_state/initial"],
	"legacy_sword": ["旧剑技兼容.v1.json", "/persistent_learning_state/new_character_initial"],
	"firewood_task": ["寻找木柴任务与采集.v1.json", "/persistent_state/initial"],
	"ref_QREF-63791-001": ["五级寻找料理材料.v1.json", "/persistent_state/initial"],
	"cycle": ["职业特殊资源.v1.json", "/musician/chord/default_cycle"],
	"multiplier": ["职业特殊资源.v1.json", "/mei_liuzhen/barrier/maximum_multiplier"],
}


static func load_rules(catalog: Dictionary, validator: RefCounted) -> Dictionary:
	if not catalog["ok"]:
		return catalog
	var components: Dictionary = CATALOG.resolve_initial_components()
	if not components["ok"]:
		return components
	var sources := {}
	for key: String in SOURCES:
		var path: Array = SOURCES[key]
		var source: Dictionary = CATALOG._resolve_contract_pointer(path[0], path[1])
		if not source["ok"]:
			return _failure("%s: %s" % [key, source["error"]])
		sources[key] = _contract_numbers(source["value"])
	var state: Dictionary = catalog["state"]
	var timers: Variant = catalog["timers"]
	var cultivation: Variant = _contract_numbers(state.get("cultivation"))
	if (
		not CATALOG._is_exact_integer(state.get("total_xp"), 0)
		or not CATALOG._is_exact_integer(state.get("completed_rank"), 0)
		or state.get("route") != "unselected"
		or sources["life"] != {"life_state": "active", "pending_death": null}
		or sources["rage_meter"] != 0
		or sources["stamina_regeneration"] != {"waiting_steps": 0, "fraction_remainder": 0}
		or sources["multiplier"] != 2 or not sources["cycle"] is Array
		or sources["ascended_martial"] != {}
		or cultivation != {"practice": 0, "ascension_progress": 0, "unclaimed_heavenly_stones": 0}
		or not timers is Dictionary or timers.get("target_field") != "character.timers"
		or _contract_numbers(timers.get("value")) != {
			"shared_cooldowns": {}, "ability_cooldowns": {}, "internal_cooldowns": {},
			"intrinsic_cooldowns": {}, "loadout_switch_remaining_ms": 0,
		}
	):
		return _failure("Invalid new character progression, resource or timer baseline.")
	var advancement := _advancement_quests(
		state.get("advancement_quest_initialization"), components["quest_refs"]
	)
	if not advancement["ok"]:
		return advancement
	var story := initial_story(validator)
	if not story["ok"]:
		return story
	var fields := {"quests": advancement["quests"], "cultivation": cultivation}
	fields["quests"]["retained_story_adventure"] = story["value"]
	for key: String in EMPTY_CHARACTER_FIELDS:
		var initial: Variant = _contract_numbers(state.get(key))
		if not state.has(key) or initial != EMPTY_CHARACTER_FIELDS[key]:
			return _failure("Invalid initial character field: %s" % key)
		fields[key] = initial
	for key: String in components["components"]:
		var value: Variant = _contract_numbers(components["components"][key])
		if key.begins_with("quests."):
			fields["quests"][key.trim_prefix("quests.")] = value
		else:
			fields[key] = value
	for key: String in ["firewood_task", "ref_QREF-63791-001"]:
		fields["quests"][key] = sources[key]
	fields["effects"] = sources["effects"]
	fields["location"] = catalog["location"]
	fields["timers"] = _contract_numbers(timers["value"])
	fields.merge(sources["life"])
	fields["rage_meter"] = sources["rage_meter"]
	fields["stamina_regeneration"] = sources["stamina_regeneration"]
	fields["skills"] = {
		"ordinary_active": {}, "ascended_martial": sources["ascended_martial"],
		"legacy_sword": sources["legacy_sword"],
	}
	var checks := {
		"network-receipts:v1": fields["network_receipts"],
		"portable-travel-channel:v1": fields["portable_travel_channel_or_null"],
		"poetry-practice-boost:v1": fields["poetry_practice_boost"],
		"cave-anger-experience-boost:v1": fields["cave_anger_experience_boost"],
		"cultivation-state:v1": cultivation,
		"character-location:v1": fields["location"],
		"firewood-quest-state:v1": fields["quests"]["firewood_task"],
		"cooking-material-quest-state:v1": fields["quests"]["ref_QREF-63791-001"],
		"character-effects:v1#/$defs/cleared": fields["effects"],
		"character-effects-life-projection:v1": {
			"life_state": fields["life_state"], "effects": fields["effects"], "timers": fields["timers"],
		},
	}
	var validation := _validate(checks, validator)
	if not validation["ok"]:
		return validation
	return {"ok": true, "fields": fields, "cycle": sources["cycle"], "multiplier": sources["multiplier"]}


static func initial_story(validator: RefCounted) -> Dictionary:
	var source: Dictionary = CATALOG.CONFIG_LOADER.read_object(CATALOG.STORY_PATH, CATALOG.validate_story)
	if not source["ok"]:
		return source
	var story: Dictionary = source["data"]["new_character_initial"]
	# At report the normal history schema fixes the entire journey and sect to their defaults.
	var check := _validate({"retained-story-adventure:v1#/$defs/normal_history": story}, validator)
	if not check["ok"]:
		return check
	if story["story_stage"] != "report" or story["adventure"] != {
		"boars_defeated": 0, "wolves_defeated": 0, "bamboo_harvested": 0,
		"commissions_claimed": [false, false, false],
	}:
		return _failure("A new character cannot have prior story or adventure progress.")
	return {"ok": true, "value": story}


static func _advancement_quests(registry: Variant, refs: Dictionary) -> Dictionary:
	if (
		not registry is Dictionary or not registry.get("owners") is Array
		or registry.get("owner_specific_initial_refs") != refs
		or not registry.get("owner_specific_initial_values") is Dictionary
	):
		return _failure("Advancement quest sources differ from the creation bindings.")
	var values: Dictionary = registry["owner_specific_initial_values"]
	if values.size() != TEMPLATE_QUEST_IDS.size() or not values.has_all(TEMPLATE_QUEST_IDS):
		return _failure("Missing or unknown template quest.")
	var owners := {}
	for id: String in refs:
		var file: String = refs[id]["file"]
		if values.has(id) or owners.has(file):
			return _failure("Duplicate advancement quest binding: %s" % id)
		owners[file] = false
	var quests := {}
	for file: Variant in registry["owners"]:
		if not file is String or owners.get(file) == true:
			return _failure("Invalid or duplicate advancement quest source.")
		if owners.has(file):
			owners[file] = true
			continue
		owners[file] = true
		var source: Dictionary = CATALOG._resolve_contract_pointer(file, "")
		if not source["ok"] or not source["value"] is Dictionary:
			return _failure("Cannot read advancement quest source: %s" % file)
		var owner: Dictionary = source["value"]
		var definitions: Variant = owner.get("quests", [owner.get("quest")])
		if not definitions is Array or definitions.is_empty():
			return _failure("Missing advancement quest definitions in %s." % file)
		if owner.has("rumor_quest"):
			definitions.append(owner["rumor_quest"])
		for quest: Variant in definitions:
			if not quest is Dictionary or not values.has(quest.get("quest_id")):
				return _failure("Unexpected advancement quest definition in %s." % file)
			var id: String = quest["quest_id"]
			var initial: Variant = _contract_numbers(values[id])
			if quests.has(id) or not _valid_quest_initial(quest, initial):
				return _failure("Invalid or duplicate initial quest: %s" % id)
			quests[id] = initial
	if owners.values().has(false) or quests.size() != values.size():
		return _failure("Advancement quest source coverage is incomplete.")
	return {"ok": true, "quests": quests}


static func _valid_quest_initial(quest: Dictionary, initial: Variant) -> bool:
	var keys: Variant = quest.get("state_fields")
	var first_state := "not_started" if quest["quest_id"] == "adv_08" else "not_accepted"
	if (
		not keys is Array or not initial is Dictionary or initial.size() != keys.size()
		or not quest.get("states") is Array
		or not quest["states"].has(first_state) or initial.get("state") != first_state
	):
		return false
	for key: String in initial:
		if not keys.has(key):
			return false
		match key:
			"state":
				continue
			"book_stages", "alliance_purchase_receipts":
				if initial[key] != {}:
					return false
			"stage_receipts", "part_completion_receipts", "completed_subtask_receipts", "cancelled_attempt_receipts":
				if initial[key] != []:
					return false
			"completed_part_count":
				if initial[key] != 0:
					return false
			_:
				if not key.ends_with("_or_null") or initial[key] != null:
					return false
	return true


static func build(
	catalog: Dictionary, rules: Dictionary, inventory: Dictionary, class_id: String,
	receipt_id: String, validator: RefCounted
) -> Dictionary:
	if not rules["ok"]:
		return rules
	var entry: Dictionary = catalog["classes"][class_id]
	var template: Dictionary = entry["template"]
	var fields: Dictionary = rules["fields"].duplicate(true)
	var learned: Dictionary = fields["skills"]["ordinary_active"]
	for ability: Dictionary in template["learned_active_phases"]:
		learned[ability["ability_id"]] = {
			"phase": int(ability["phase"]),
			"acquisition_ref": {"kind": "creation_grant", "receipt_id": receipt_id},
			"phase_change_receipt_ids": [],
		}
	fields["skill_bar"] = template["skill_bar"].duplicate()
	fields["item_bar"] = template["item_bar"].duplicate()
	fields["innate_profiles"] = {
		"format_version": 1, "selected_profile_ids": template["declared_innate_profiles"].duplicate(),
	}
	# At level one the two active items have no HP or mana modifiers.
	var active: Dictionary = inventory["loadouts"][inventory["active_loadout_id"]]
	var items: Dictionary = catalog["items"]
	var instances: Dictionary = inventory["equipment_instances"]
	var weapon: Variant = items[instances[active["weapon"]]["item_id"]].get("stats")
	var shirt: Variant = items[instances[active["body"]]["item_id"]].get("stats")
	if (
		not weapon is Dictionary or not CATALOG._has_exact_keys(weapon, ["weapon_attack_min", "weapon_attack_max"])
		or not shirt is Dictionary or not CATALOG._has_exact_keys(shirt, ["defense", "barrier_capacity_flat"])
		or not CATALOG._is_exact_integer(shirt["barrier_capacity_flat"], 0)
		or not CATALOG._is_exact_integer(shirt["defense"], 2)
	):
		return _failure("Unsupported initial equipment modifiers.")
	var progress := {
		"total_xp": 0, "completed_rank": 0, "route": "unselected",
		"hp": int(entry["base"]["max_hp"]), "mana": int(entry["base"]["max_mana"]),
		"stamina": catalog["stamina"],
	}
	fields["progress"] = progress
	var special := {}
	match class_id:
		"mei_liuzhen":
			special = {
				"barrier_current": progress["mana"] * rules["multiplier"] + int(shirt["barrier_capacity_flat"]),
				"barrier_regen_fraction": 0, "fury_points": 0,
			}
		"musician":
			special = {
				"chord": "none", "chord_remaining_steps": 0, "chord_source_event_id": null,
				"cycle_order": rules["cycle"].duplicate(), "cycle_next_index": 0,
			}
		"zhen_fengbai":
			special = {"state": "charging", "charge": 0, "shield_remaining_steps": 0, "shield_source_event_id": null}
		"assassin":
			special = {"combo_points": 0}
		"han_feiguan":
			special = {"blood_stacks": 0, "blood_remaining_steps": 0, "blood_source_event_id": null}
	fields["special_resources"] = special
	var resources := {"class_id": class_id}
	for key: String in ["progress", "life_state", "pending_death", "special_resources", "rage_meter", "stamina_regeneration", "timers"]:
		resources[key] = fields[key]
	var validation := _validate({
		"skill-learning-root:v1": fields["skills"],
		"quickbar:v1#/$defs/skill_bar": fields["skill_bar"],
		"quickbar:v1#/$defs/item_bar": fields["item_bar"],
		"innate-profile-selection:v1#/$defs/class_projection": {
			"class_id": class_id, "innate_profiles": fields["innate_profiles"],
		},
		"character-resource-projection:v1": resources,
		"retained-story-adventure:v1#/$defs/normal_character_projection": {
			"progress": progress, "retained_story_adventure": fields["quests"]["retained_story_adventure"],
		},
		"character-effects-class-projection:v1": {"class_id": class_id, "effects": fields["effects"]},
	}, validator)
	if not validation["ok"]:
		return validation
	return {"ok": true, "fields": fields}


static func _validate(checks: Dictionary, validator: RefCounted) -> Dictionary:
	for schema: String in checks:
		var result: Dictionary = validator.validate(checks[schema], {"$ref": "urn:solorxjh:" + schema})
		if not result["ok"]:
			return _failure("%s: %s" % [schema, result["error"]])
	return {"ok": true}


# Godot parses JSON numbers as floats. Only integer-valued contract fields use this conversion.
static func _contract_numbers(value: Variant) -> Variant:
	if value is float and is_finite(value) and absf(value) <= 9007199254740991 and value == floorf(value):
		return int(value)
	if value is Dictionary:
		var result := {}
		for key: String in value:
			result[key] = _contract_numbers(value[key])
		return result
	if value is Array:
		return value.map(_contract_numbers)
	return value


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
