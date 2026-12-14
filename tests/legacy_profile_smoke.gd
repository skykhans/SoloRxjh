extends SceneTree

const REPOSITORY := preload("res://scripts/archive_repository.gd")
const CREATION := preload("res://scripts/character_creation_command.gd")
const VIEW := preload("res://scripts/legacy_character_view.gd")
const MAIN := preload("res://scenes/main.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not _require(args.size() == 2 and args[0] == "--save-dir", "Expected isolated --save-dir."):
		return
	var directory := args[1].path_join("profiles")
	var repository := REPOSITORY.new(directory)
	var created := repository.create_profile("旧版档案")
	if not _require(created["ok"], "Could not create test profile."):
		return
	var file_name: String = created["profile"]["file_name"]
	var path := directory.path_join(file_name)
	var profile: Dictionary = created["profile"]["data"]
	var id: String = profile["profile_id"]
	var identity := _add_character(profile)
	if not _check_invalid(repository, profile, file_name) or not _check_panels(
		profile["characters"][0], profile["character_creation_events"][0]
	):
		return
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(profile, "\t", true, true))
	file.close()
	var digest := FileAccess.get_sha256(path)
	var catalog := repository.list_profiles()
	if not _require(
		catalog["can_create"] and catalog["profiles"][0]["read_only"]
		and catalog["profiles"][0]["selection"]["character"]["identity"] == identity,
		"Legacy profile blocked creation or lost the selected character."
	):
		return
	var settings: Dictionary = profile["settings"].duplicate(true)
	settings["master_volume"] = 0.25
	if not _require(
		not repository.rename_profile(id, "旧版档案", profile["revision"], "改名测试")["ok"]
		and not repository.save_profile_settings(id, profile["revision"], settings)["ok"]
		and not repository.delete_profile(id, "旧版档案", profile["revision"], "旧版档案")["ok"]
		and not repository.create_profile("旧版档案")["ok"],
		"Legacy profile was writable or its name could be reused."
	):
		return

	var app := MAIN.instantiate()
	root.add_child(app)
	await process_frame
	var menu: Control = app.get("_archive_menu")
	var button := menu.find_child("LoadProfileButton", true, false) as Button
	if not _require(
		button != null and button.text == "预览" and not button.disabled
		and not menu.get("_create_button").disabled, "Legacy menu actions unavailable."
	):
		return
	for child: Node in button.get_parent().get_children():
		if child is Button and child != button and not _require(child.disabled, "Writable legacy row."):
			return
	button.pressed.emit()
	await process_frame
	var city: Node = app.get("_active_scene")
	if not _require(
		city != null and city.get("_character_status").text.contains("只读") and city.get("_preview") == null
		and city.get("_overlay_body").text.contains("青竹") and not city.get("_overlay_body").bbcode_enabled,
		"City did not show the saved character in read-only mode."
	):
		return
	root.size = Vector2i(1280, 720)
	var checks := {
		"inventory": ["1780", "竹弓", "人参    × 16"],
		"skills": ["校弦一矢    2 阶"],
		"quests": ["Q005", "霜狼 3"],
		"history": ["末次角色快照与记录一致", "支出 220 两", "25    复活", "02    购买 · 人参    余 1980 两", "12    购买 · 人参    余 1780 两"],
		"character": ["弓手", "半束长发", "竹青", "气血 78", "柳正关", "25 条"],
	}
	for action: String in checks:
		if action == "history":
			for node: Node in city.find_children("*", "Button", true, false):
				if node.text == "历程":
					node.pressed.emit()
					break
		else:
			var input := InputEventAction.new()
			input.action = "open_" + action
			input.pressed = true
			root.push_input(input)
		await process_frame
		await process_frame
		var body: RichTextLabel = city.get("_overlay_body")
		for expected: String in checks[action]:
			if not _require(body.text.contains(expected), "Wrong saved %s: %s" % [action, body.text]):
				return
		if not _require(
			root.get_visible_rect().encloses(city.get("_overlay").get_global_rect())
			and (action != "history" or body.get_v_scroll_bar().visible),
			"Legacy panel clipped or history cannot scroll."
		):
			return
	city.exit_requested.emit()
	await process_frame
	menu.get("_name_input").text = "新建测试"
	menu.get("_create_button").pressed.emit()
	catalog = repository.list_profiles()
	if not _require(
		catalog["all_valid"] and catalog["profiles"].size() == 2 and FileAccess.get_sha256(path) == digest,
		"Creating a new profile failed or modified legacy bytes."
	):
		return

	var migrate_btn := menu.find_child("MigrateLegacyButton", true, false) as Button
	if not _require(migrate_btn != null and migrate_btn.visible and not migrate_btn.disabled, "MigrateLegacyButton missing or disabled."):
		return
	migrate_btn.pressed.emit()
	await process_frame
	catalog = repository.list_profiles()
	if not _require(
		catalog["all_valid"] and catalog["profiles"].size() == 3 and FileAccess.get_sha256(path) == digest,
		"Migrating legacy profile failed or modified legacy bytes."
	):
		return
	var migrated: Dictionary = {}
	for p: Dictionary in catalog["profiles"]:
		if p["profile_name"].contains("新档"):
			migrated = p
			break
	if not _require(
		not migrated.is_empty()
			and not migrated["read_only"]
			and migrated["selection"]["playable"]
			and migrated["selection"]["character"]["identity"]["name"] == "青竹"
			and migrated["selection"]["character"]["identity"]["class_id"] == "archer"
			and int(migrated["selection"]["character"]["playable_state"]["level"]) >= 2,
		"Migrated character state mismatch."
	):
		return
	print("Legacy profile preview and write protection passed.")
	quit(0)


func _add_character(profile: Dictionary) -> Dictionary:
	var id: String = profile["profile_id"]
	var command := {
		"command_id": "1".repeat(32), "expected_profile_revision": 1,
		"name": "青竹", "class_id": "archer",
		"appearance": {
			"body_type": "female", "skin_tone_id": "warm",
			"hairstyle_id": "half_tied", "outfit_palette_id": "jade",
		},
	}
	var allocation: Dictionary = CREATION.allocation_candidate(command, id, 0)["identity"]
	var random := {"algorithm": "sha256_counter_53_v1", "seed_hex": "a".repeat(64), "next_block": 0}
	var identity: Dictionary = CREATION.initial_identity(
		command, id, allocation, "2026-11-16T12:34:56Z", random
	)["identity"]
	var event := {
		"phase": "committed", "identity": allocation, "command": command, "decision_profile_revision": 3,
		"plan": {
			"character_id": identity["character_id"], "created_at_utc": identity["created_at_utc"],
			"random_state": random, "reservation_profile_revision": 2,
			"rules_hash": "b".repeat(64), "initial_character_digest": "c".repeat(64),
		},
	}
	var receipt: String = allocation["settlement_id"]
	var character_id: String = identity["character_id"]
	var herb := {
		"stack_id": "herb", "item_id": "consumable_mana_ginseng",
		"quantity": 5, "revision": 0, "origin_receipt_id": receipt,
	}
	event["inventory_revision_after"] = 1
	event["silver_flow"] = {"receipt_id": receipt, "accounts": [{
		"character_id": character_id, "account": "carried_silver", "after_balance": 2000,
	}]}
	event["stack_flows"] = [{"receipt_id": receipt, "outputs": [{"character_id": character_id, "stack": herb}]}]
	var events := []
	for index: int in 25:
		var command_entry := {"action": "respawn", "args": {}, "command_id": "%032x" % index, "expected_revision": index + 1}
		if index == 0:
			command_entry["action"] = "field_accept"
		elif index <= 11:
			command_entry["action"] = "town_buy"
			command_entry["args"] = {
				"item_id": "consumable_mana_ginseng", "npc_id": "npc_pingshizhi", "map_id": "hyunbo_town",
			}
		elif index == 12:
			command_entry["action"] = "map_travel"
			command_entry["args"] = {"map_id": "liuzheng_pass"}
		events.append({"command": command_entry, "after_digest": "%064x" % index})
	profile["revision"] = 3 + events.size()
	profile["selected_character_id"] = identity["character_id"]
	profile["settlement_next_id"] = 1.0
	# Legacy Godot JSON round trips converted integer event fields to floats.
	profile["character_creation_events"] = [JSON.parse_string(JSON.stringify(event))]
	herb["quantity"] = 16.0
	herb["revision"] = 11.0
	herb["origin_receipt_id"] = "journey:" + CREATION.CANONICAL_JSON.snapshot_sha256(
		[character_id, events[11]["command"]["command_id"]]
	)["digest"]
	profile["characters"] = [{
		"identity": identity, "revision": 1 + events.size(),
		"local_journey": {"format_version": 15.0, "rules_hash": "d".repeat(64), "events": events},
		"location": {"map_id": "liuzheng_pass"},
		"progress": {"hp": 78, "mana": 62, "stamina": 91, "total_xp": 900.0, "completed_rank": 0},
		"silver": 1780.0, "active_loadout_id": "primary", "loadouts": {"primary": {"weapon": "bow"}},
		"equipment_instances": {"bow": {
			"instance_id": "bow", "owner_character_id": identity["character_id"], "item_id": "weapon_bow_bamboo",
		}},
		"inventory": {"slots": [{"kind": "stack", "target_id": "herb"}]},
		"item_stacks": {"herb": herb}, "inventory_revision": 12.0,
		"skills": {"ordinary_active": {"teaching_archer_first": {"phase": 2.0}}},
		"quests": {"retained_story_adventure": {
			"story_stage": "completed", "journey": {"stage": "north_hunt", "kills": [10.0, 3.0]},
		}},
	}]
	var snapshot: Dictionary = profile["characters"][0].duplicate(true)
	snapshot["local_journey"].erase("events")
	events[-1]["after_digest"] = CREATION.CANONICAL_JSON.snapshot_sha256(snapshot)["digest"]
	return identity


func _check_panels(character: Dictionary, creation: Dictionary) -> bool:
	var altered := character.duplicate(true)
	altered["silver"] += 1
	var panels := VIEW.panels(altered, creation)
	if not _require(
		panels["history"].contains("末次历程摘要不一致") and panels["character"].contains("末次历程摘要不一致"),
		"An edited character matched the last recorded snapshot."
	):
		return false
	var items: Dictionary = VIEW.CATALOG.preview_catalog()["items"]
	var changed_source := creation.duplicate(true)
	changed_source["stack_flows"][0]["outputs"][0]["character_id"] = "other"
	var changed_receipt := character.duplicate(true)
	changed_receipt["local_journey"]["events"][11]["command"]["command_id"] = "a".repeat(32)
	var before := JSON.stringify([character, creation])
	if not _require(
		VIEW.LOG.purchases(altered, creation, items).has("error")
		and VIEW.LOG.purchases(character, changed_source, items).has("error")
		and VIEW.LOG.purchases(changed_receipt, creation, items).has("error")
		and VIEW.LOG.purchases(character, creation, items).get("balance") == 1780
		and JSON.stringify([character, creation]) == before,
		"Purchases ignored mismatched receipts or mutated the input."
	):
		return false
	altered = character.duplicate(true)
	altered["progress"]["hp"] = false
	altered["item_stacks"]["herb"]["quantity"] = 1.5
	altered["skills"]["ordinary_active"]["teaching_archer_first"]["phase"] = 0
	altered["quests"]["retained_story_adventure"]["journey"]["kills"] = [1]
	var events: Array = altered["local_journey"]["events"]
	events[1]["command"]["command_id"] = events[0]["command"]["command_id"]
	panels = VIEW.panels(altered, creation)
	for action: String in VIEW.TITLES:
		if not _require(panels[action].contains("无效") or panels[action].contains("无法识别"), "Invalid %s displayed." % action):
			return false
	altered = character.duplicate(true)
	altered["equipment_instances"]["bow"]["owner_character_id"] = "other"
	altered["local_journey"]["events"][2]["command"]["expected_revision"] = 1
	panels = VIEW.panels(altered, creation)
	return _require(
		panels["inventory"].contains("归属") and panels["history"].contains("第 3 条")
		and panels["quests"].contains("Q005"), "Invalid equipment or history leaked into another panel."
	)


func _check_invalid(repository: REPOSITORY, profile: Dictionary, file_name: String) -> bool:
	var missing := profile.duplicate(true)
	missing["character_creation_events"].clear()
	var wrong_id := profile.duplicate(true)
	wrong_id["selected_character_id"] = "character:" + "0".repeat(64)
	var forged := profile.duplicate(true)
	forged["characters"][0]["identity"]["name"] = "冒名"
	var unsupported := profile.duplicate(true)
	unsupported["characters"][0]["local_journey"]["format_version"] = 16
	var invalid_hash := profile.duplicate(true)
	invalid_hash["character_creation_events"][0]["plan"]["rules_hash"] = false
	var reserved := profile.duplicate(true)
	reserved["character_creation_events"][0]["phase"] = "reserved"
	var fractional := profile.duplicate(true)
	fractional["character_creation_events"][0]["identity"]["allocation_index"] = 0.5
	for invalid: Dictionary in [missing, wrong_id, forged, unsupported, invalid_hash, reserved, fractional]:
		if not _require(not repository._validate_profile(invalid, file_name)["ok"], "Invalid legacy index accepted."):
			return false
	return true


func _require(condition: bool, message: String) -> bool:
	if not condition:
		push_error(message)
		quit(1)
	return condition
