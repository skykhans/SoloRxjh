extends SceneTree

const CREATION_COMMAND: Script = preload("res://scripts/character_creation_command.gd")
const GRANTS: Script = preload("res://scripts/character_creation_grants.gd")
const STRICT_JSON: Script = preload("res://scripts/strict_json.gd")
const PROFILE_ID: String = "profile_0123456789abcdef0123456789abcdef"
const OTHER_PROFILE_ID: String = "profile_fedcba9876543210fedcba9876543210"


func _initialize() -> void:
	var command: Dictionary = _valid_command()
	var result: Dictionary = CREATION_COMMAND.identify(command, PROFILE_ID)
	if not _require(result.get("ok", false), "A valid creation command was rejected."):
		return
	var expected_digest: Dictionary = CREATION_COMMAND.CANONICAL_JSON.sha256(command)
	if not _require(
		result["request_id"]
			== "[\"new_character\",\"%s\",\"0123456789abcdef0123456789abcdef\"]" % PROFILE_ID
			and result["request_digest"] == expected_digest["digest"],
		"Creation request identity or digest does not match the canonical command."
	):
		return
	var allocated: Dictionary = _allocated_identity(command, PROFILE_ID, 5)
	var plan: Dictionary = _plan(command, allocated)
	var built_identity: Dictionary = CREATION_COMMAND.build_character_identity(
		command,
		PROFILE_ID,
		allocated,
		plan
	)
	if not _require(
		built_identity.get("ok", false)
			and built_identity["identity"]["character_id"] == plan["character_id"]
			and built_identity["identity"]["name"] == command["name"]
			and built_identity["identity"]["class_id"] == command["class_id"],
		"A valid frozen creation plan did not build its character identity."
	):
		return
	var reserved_result: Dictionary = CREATION_COMMAND.build_reserved_event(
		command,
		PROFILE_ID,
		allocated,
		plan
	)
	if not _require(
		reserved_result.get("ok", false)
			and reserved_result["event"].keys().size() == 4
			and reserved_result["event"]["phase"] == "reserved"
			and reserved_result["event"]["command"] == command,
		"A valid creation request did not produce its strict reserved event."
	):
		return
	var snapshot := {
		"identity": built_identity["identity"],
		"random_state": plan["random_state"],
		"location": {"position": [1.5, 0, -2.75], "yaw": 0.25},
	}
	var reservation: Dictionary = reserved_result["event"].duplicate(true)
	reservation["plan"]["initial_character_digest"] = CREATION_COMMAND.CANONICAL_JSON.snapshot_sha256(snapshot)["digest"]
	var changed: Dictionary = snapshot.duplicate(true)
	changed["location"]["yaw"] = 0.5
	if not _require(
		CREATION_COMMAND.verify_snapshot_binding(reservation, PROFILE_ID, plan["rules_hash"], snapshot)["ok"]
			and not CREATION_COMMAND.verify_snapshot_binding(reservation, PROFILE_ID, plan["rules_hash"], changed)["ok"]
			and not CREATION_COMMAND.verify_snapshot_binding(reservation, PROFILE_ID, "d".repeat(64), snapshot)["ok"],
		"Snapshot replay failed to bind the original rules and position."
	):
		return
	var aborted_result: Dictionary = CREATION_COMMAND.build_aborted_event(
		reserved_result["event"],
		PROFILE_ID
	)
	if not _require(
		aborted_result.get("ok", false)
			and aborted_result["event"]["phase"] == "aborted"
			and aborted_result["event"]["reason"] == "user_cancelled"
			and aborted_result["event"]["decision_profile_revision"] == 6
			and aborted_result["event"]["identity"] == allocated
			and aborted_result["event"]["plan"] == plan,
		"A reserved event did not produce its exact user-cancelled decision."
	):
		return
	var already_aborted: Dictionary = CREATION_COMMAND.build_aborted_event(
		aborted_result["event"],
		PROFILE_ID
	)
	if not _require(
		not already_aborted.get("ok", false),
		"A terminal character creation event was aborted again."
	):
		return
	var invalid_reserved: Dictionary = reserved_result["event"].duplicate(true)
	invalid_reserved["identity"]["allocation_index"] = 5.0
	if not _require(
		not CREATION_COMMAND.build_aborted_event(invalid_reserved, PROFILE_ID).get("ok", false),
		"An invalid reserved event was finalized as aborted."
	):
		return
	reserved_result["event"]["command"]["appearance"]["body_type"] = "female"
	if not _require(
		command["appearance"]["body_type"] == "male",
		"A reserved event shares mutable command state with its caller."
	):
		return
	var wrong_authority: Dictionary = allocated.duplicate(true)
	wrong_authority["authority_profile_id"] = OTHER_PROFILE_ID
	var wrong_allocation_index: Dictionary = allocated.duplicate(true)
	wrong_allocation_index["allocation_index"] = 5.0
	var float_random_counter: Dictionary = plan.duplicate(true)
	float_random_counter["random_state"]["next_block"] = 0.0
	var wrong_character_id: Dictionary = plan.duplicate(true)
	wrong_character_id["character_id"] = "character:" + "0".repeat(64)
	var wrong_reservation_revision: Dictionary = plan.duplicate(true)
	wrong_reservation_revision["reservation_profile_revision"] += 1
	for invalid_result: Dictionary in [
		CREATION_COMMAND.build_character_identity(command, PROFILE_ID, wrong_authority, plan),
		CREATION_COMMAND.build_character_identity(command, PROFILE_ID, wrong_allocation_index, plan),
		CREATION_COMMAND.build_character_identity(command, PROFILE_ID, allocated, float_random_counter),
		CREATION_COMMAND.build_character_identity(command, PROFILE_ID, allocated, wrong_character_id),
		CREATION_COMMAND.build_character_identity(command, PROFILE_ID, allocated, wrong_reservation_revision),
	]:
		if not _require(
			not invalid_result.get("ok", false),
			"An identity plan with a mismatched authority, allocation or reservation was accepted."
		):
			return
	if not _require(
		CREATION_COMMAND.identify(command, OTHER_PROFILE_ID)["request_id"]
			!= result["request_id"],
		"Request ID did not include its authority profile."
	):
		return

	var invalid_commands: Array[Dictionary] = []
	var extra_key: Dictionary = command.duplicate(true)
	extra_key["client_revision"] = 2
	invalid_commands.append(extra_key)
	var uppercase_id: Dictionary = command.duplicate(true)
	uppercase_id["command_id"] = "0123456789ABCDEF0123456789ABCDEF"
	invalid_commands.append(uppercase_id)
	var float_revision: Dictionary = command.duplicate(true)
	float_revision["expected_profile_revision"] = 4.0
	invalid_commands.append(float_revision)
	var exhausted_revision: Dictionary = command.duplicate(true)
	exhausted_revision["expected_profile_revision"] = CREATION_COMMAND.MAX_PROFILE_REVISION - 2
	if not _require(
		CREATION_COMMAND.identify(exhausted_revision, PROFILE_ID)["ok"],
		"The last revision with space for both decisions must be accepted."
	):
		return
	exhausted_revision["expected_profile_revision"] = (
		CREATION_COMMAND.MAX_PROFILE_REVISION - 1
	)
	invalid_commands.append(exhausted_revision)
	var decomposed_name: Dictionary = command.duplicate(true)
	decomposed_name["name"] = "e\u0301乙"
	invalid_commands.append(decomposed_name)
	var invalid_appearance: Dictionary = command.duplicate(true)
	invalid_appearance["appearance"]["body_type"] = "female"
	invalid_appearance["class_id"] = "lu_fenglang"
	invalid_commands.append(invalid_appearance)
	for invalid: Dictionary in invalid_commands:
		if not _require(
			not CREATION_COMMAND.identify(invalid, PROFILE_ID).get("ok", false),
			"An invalid creation command was accepted."
		):
			return
	if not _require(
		not CREATION_COMMAND.identify(command, "档案").get("ok", false),
		"An invalid authority profile ID was accepted."
	):
		return
	for invalid_profile_id: String in [
		"profile_0123456789abcdef",
		"profile_0123456789abcdef0123456789abcdeF",
		"other_0123456789abcdef0123456789abcdef",
	]:
		if not _require(
			not CREATION_COMMAND.identify(command, invalid_profile_id).get("ok", false),
			"A profile ID outside the persisted profile identity format was accepted."
		):
			return

	if not _check_grants():
		return
	print("Character creation command, inventory, sources and journal checks passed.")
	quit(0)


func _check_grants() -> bool:
	var grants: RefCounted = GRANTS.new()
	if not _check_reservation(grants):
		return false
	var contract: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		"res://docs/contracts/角色创建.v1.json"
	))
	var vectors := {}
	for vector: Dictionary in contract["resource_construction"]["initial_resource_vectors"]["cases"]:
		vectors[vector["class_id"]] = vector
	for class_id: String in CREATION_COMMAND.IDENTITY_VALIDATOR.CLASS_IDS:
		var command := _valid_command()
		command["class_id"] = class_id
		if class_id == "dongling_shennv":
			command["appearance"]["body_type"] = "female"
		var allocation := _allocated_identity(command, PROFILE_ID, 5)
		var plan := _plan(command, allocation)
		var rules: String = plan["rules_hash"]
		var initial: Dictionary = grants.initial_snapshot(
			command, PROFILE_ID, allocation, plan["created_at_utc"], plan["random_state"]
		)
		if not _require(initial["ok"], "%s inventory: %s" % [class_id, initial.get("error", "")]):
			return false
		var snapshot: Dictionary = initial["snapshot"]
		if not _check_initial_state(snapshot, vectors[class_id], allocation["settlement_id"]):
			return false
		plan["initial_character_digest"] = initial["digest"]
		var reserved: Dictionary = CREATION_COMMAND.build_reserved_event(command, PROFILE_ID, allocation, plan)["event"]
		var committed: Dictionary = grants.prepare_commit(command, PROFILE_ID, [reserved], rules, snapshot)
		if not _require(committed["ok"] and not committed["replayed"], "%s decision: %s" % [class_id, committed.get("error", "")]):
			return false
		var event: Dictionary = committed["event"]
		var receipt: String = allocation["settlement_id"]
		for ordinal: int in range(2):
			var suffix := ('["%s","%s",%d]' % [receipt, plan["character_id"], ordinal]).sha256_text()
			var stack: Dictionary = event["stack_flows"][0]["outputs"][ordinal]["stack"]
			var instance: Dictionary = event["instance_flow"]["outputs"][ordinal]["instance"]
			var slot: String = ["weapon", "body"][ordinal]
			if not _require(
				stack["stack_id"] == "stack:" + suffix and stack["quantity"] == 5
				and snapshot["inventory"]["slots"][ordinal]["target_id"] == stack["stack_id"]
				and snapshot["item_stacks"][stack["stack_id"]] == stack
				and instance["instance_id"] == "instance:" + suffix
				and instance["lineage_id"] == "lineage:" + suffix
				and snapshot["loadouts"]["primary"][slot] == instance["instance_id"]
				and snapshot["equipment_instances"][instance["instance_id"]] == instance
				and snapshot["loadouts"]["secondary"][slot] == null
				and snapshot["silver"] == 2000 and snapshot["warehouse_silver"] == 0,
				"Incorrect initial inventory or grant identity for %s." % class_id
			):
				return false
		if class_id != "han_feiguan":
			continue
		var aborted: Dictionary = CREATION_COMMAND.build_aborted_event(reserved, PROFILE_ID)["event"]
		for original: Dictionary in [reserved, event, aborted]:
			var serialized := JSON.stringify([original], "", true, true)
			var decoded: Dictionary = STRICT_JSON.parse(serialized)
			if not _require(decoded["ok"], "Could not read the creation journal."):
				return false
			var found: Dictionary = grants.lookup(command, PROFILE_ID, decoded["data"], rules)
			if not _require(
				found["ok"] and found["event"] == original,
				"Original decision was not recovered: %s" % found.get("error", "")
			):
				return false
			found["event"]["plan"].clear()
			if not _require(original["plan"] == plan, "Lookup exposed mutable journal data."):
				return false
			var forged_plan := original.duplicate(true)
			forged_plan["plan"]["random_state"]["seed_hex"] = "f".repeat(64)
			var floating: Dictionary = STRICT_JSON.parse(serialized.replace('"next_block":0', '"next_block":0e0'))
			if not _require(
				not grants.lookup(command, PROFILE_ID, [forged_plan], rules)["ok"]
				and floating["ok"] and not grants.lookup(command, PROFILE_ID, floating["data"], rules)["ok"],
				"Creation history accepted a modified seed or exponent token."
			):
				return false
		var conflict := command.duplicate(true)
		conflict["name"] = "青松"
		for terminal: Dictionary in [event, aborted]:
			var replay: Dictionary = grants.prepare_commit(command, PROFILE_ID, [terminal], rules, {})
			if not _require(
				replay["ok"] and replay["replayed"] and replay["event"] == terminal,
				"Retry did not return the original terminal decision."
			):
				return false
		var next := command.duplicate(true)
		next["command_id"] = "d".repeat(32)
		next["expected_profile_revision"] = event["decision_profile_revision"]
		var next_allocation := _allocated_identity(next, PROFILE_ID, 6)
		var next_plan := _plan(next, next_allocation)
		next_plan["initial_character_digest"] = grants.initial_snapshot(
			next, PROFILE_ID, next_allocation, next_plan["created_at_utc"], next_plan["random_state"]
		)["digest"]
		var pending: Dictionary = CREATION_COMMAND.build_reserved_event(
			next, PROFILE_ID, next_allocation, next_plan
		)["event"]
		if not _require(
			grants.lookup(command, PROFILE_ID, [], rules) == {"ok": true, "event": null}
			and grants.lookup(command, PROFILE_ID, [event, pending], rules).get("event") == event
			and not grants.lookup(next, PROFILE_ID, [reserved], rules)["ok"]
			and not grants.lookup(next, PROFILE_ID, [pending, event], rules)["ok"]
			and not grants.lookup(conflict, PROFILE_ID, [event], rules)["ok"]
			and not grants.lookup(command, PROFILE_ID, [event, aborted], rules)["ok"]
			and not grants.lookup(command, PROFILE_ID, [event], "a".repeat(64))["ok"]
			and not grants.prepare_commit(command, PROFILE_ID, [], rules, snapshot)["ok"]
			and not grants.prepare_commit(command, PROFILE_ID, [reserved], "a".repeat(64), snapshot)["ok"]
			and not grants.initial_snapshot(
				command, OTHER_PROFILE_ID, allocation, plan["created_at_utc"], plan["random_state"]
			)["ok"],
			"Replay admitted conflicting requests, authorities, rules or terminal decisions."
		):
			return false
		for key: String in ["owner_character_id", "lineage_id", "state_origin_receipt_id", "creation_receipt_id"]:
			var changed := event.duplicate(true)
			changed["instance_flow"]["outputs"][0]["instance"][key] = "foreign"
			if not _require(not grants.lookup(command, PROFILE_ID, [changed], rules)["ok"], "Accepted forged " + key):
				return false
		var wrong_mint := event.duplicate(true)
		wrong_mint["stack_flows"][0]["mint_authorization"]["authority_receipt_id"] = "foreign"
		var wrong_amount := event.duplicate(true)
		wrong_amount["silver_flow"]["movements"][0]["amount"] += 1
		var wrong_revision := event.duplicate(true)
		wrong_revision["decision_profile_revision"] += 1
		var wrong_seed := event.duplicate(true)
		wrong_seed["plan"]["random_state"]["seed_hex"] = "f".repeat(64)
		var wrong_digest := event.duplicate(true)
		wrong_digest["plan"]["initial_character_digest"] = "e".repeat(64)
		for changed: Dictionary in [wrong_mint, wrong_amount, wrong_revision, wrong_seed, wrong_digest]:
			if not _require(not grants.lookup(command, PROFILE_ID, [changed], rules)["ok"], "Accepted forged flow or revision."):
				return false
		var moved := snapshot.duplicate(true)
		moved["inventory"]["slots"].reverse()
		var extra := snapshot.duplicate(true)
		extra["item_stacks"].values()[0]["quantity"] += 1
		var empty_slot := snapshot.duplicate(true)
		empty_slot["loadouts"]["primary"]["body"] = null
		var float_balance := snapshot.duplicate(true)
		float_balance["silver"] = 2000.0
		var wrong_skill := snapshot.duplicate(true)
		wrong_skill["skills"]["ordinary_active"].values()[0]["acquisition_ref"]["receipt_id"] = "foreign"
		var wrong_spawn := snapshot.duplicate(true)
		wrong_spawn["location"]["position"][0] += 1.0
		var wrong_quest := snapshot.duplicate(true)
		wrong_quest["quests"]["firewood_task"]["phase"] = "active"
		var wrong_hp := snapshot.duplicate(true)
		wrong_hp["progress"]["hp"] -= 1
		var wrong_resource := snapshot.duplicate(true)
		wrong_resource["special_resources"]["blood_stacks"] = 1
		var missing_guard := snapshot.duplicate(true)
		missing_guard.erase("pending_player_trade")
		var extra_field := snapshot.duplicate(true)
		extra_field["level"] = 1
		var fake_trial := snapshot.duplicate(true)
		fake_trial["quests"]["adv_04"]["completed_part_count"] = 1
		var missing_quest := snapshot.duplicate(true)
		missing_quest["quests"].erase("adv_12")
		var skipped_story := snapshot.duplicate(true)
		skipped_story["quests"]["retained_story_adventure"]["story_stage"] = "take_sword"
		var early_kill := snapshot.duplicate(true)
		early_kill["quests"]["retained_story_adventure"]["journey"]["kills"][0] = 1
		var claimed := snapshot.duplicate(true)
		claimed["quests"]["retained_story_adventure"]["adventure"]["commissions_claimed"][1] = true
		var contributed := snapshot.duplicate(true)
		contributed["quests"]["retained_story_adventure"]["sect"]["earned"] = 3
		var duplicate_story := snapshot.duplicate(true)
		duplicate_story["quests"]["Q001"] = {"state": "active"}
		for changed: Dictionary in [
			moved, extra, empty_slot, float_balance, wrong_skill, wrong_spawn,
			wrong_quest, wrong_hp, wrong_resource, missing_guard, extra_field, fake_trial, missing_quest,
			skipped_story, early_kill, claimed, contributed, duplicate_story,
		]:
			var forged := reserved.duplicate(true)
			forged["plan"]["initial_character_digest"] = CREATION_COMMAND.CANONICAL_JSON.snapshot_sha256(changed)["digest"]
			if not _require(
				not grants.prepare_commit(command, PROFILE_ID, [reserved], rules, changed)["ok"]
				and not grants.prepare_commit(command, PROFILE_ID, [forged], rules, changed)["ok"],
				"Rehashing a forged initial state bypassed source checks."
			):
				return false
	return true


func _check_reservation(grants: RefCounted) -> bool:
	var profile: Dictionary = preload("res://scripts/archive_repository.gd").new()._build_empty_profile(
		PROFILE_ID, "测试档案"
	)["data"]
	var original := profile.duplicate(true)
	var command := _valid_command()
	command["expected_profile_revision"] = profile["revision"]
	var rules := "b".repeat(64)
	var candidate: Dictionary = grants.prepare_reservation(command, profile, rules)
	if not _require(
		candidate["ok"] and not candidate["replayed"] and candidate["settlement_next_id"] == 1
			and candidate["event"]["identity"] == _allocated_identity(command, PROFILE_ID, 0)
			and profile == original,
		"Reservation candidate mutated the profile or used the wrong identity: %s" % candidate
	):
		return false
	var reserved: Dictionary = candidate["event"]
	var plan: Dictionary = reserved["plan"]
	var initial: Dictionary = grants.initial_snapshot(
		command, PROFILE_ID, reserved["identity"], plan["created_at_utc"], plan["random_state"]
	)
	if not _require(initial["digest"] == plan["initial_character_digest"], "Frozen plan digest mismatch."):
		return false
	var invalid := profile.duplicate(true)
	invalid["settlement_next_id"] = 0.0
	var full := profile.duplicate(true)
	full["characters"].resize(6)
	var same_name := profile.duplicate(true)
	same_name["characters"].append(initial["snapshot"].duplicate(true))
	same_name["characters"][0]["identity"]["name"] = "ß甲"
	var equivalent := command.duplicate(true)
	equivalent["name"] = "SS甲"
	if not _require(
		not grants.prepare_reservation(command, invalid, rules)["ok"]
			and not grants.prepare_reservation(command, full, rules)["ok"]
			and not grants.prepare_reservation(equivalent, same_name, rules)["ok"]
			and CREATION_COMMAND.allocation_candidate(command, PROFILE_ID, 9007199254740990)["ok"]
			and not CREATION_COMMAND.allocation_candidate(command, PROFILE_ID, 9007199254740991)["ok"],
		"Invalid counter, capacity or Unicode-equivalent name was accepted."
	):
		return false
	profile["revision"] = plan["reservation_profile_revision"]
	profile["settlement_next_id"] = candidate["settlement_next_id"]
	if not _require(not grants.prepare_reservation(command, profile, rules)["ok"], "Missing journal accepted."):
		return false
	profile["character_creation_events"].append(reserved)
	var retry: Dictionary = grants.prepare_reservation(command, profile, rules)
	if not _require(
		retry["ok"] and retry["replayed"] and retry["event"] == reserved
			and not grants.prepare_reservation(command, profile, "a".repeat(64))["ok"],
		"Reservation retry changed the frozen plan or accepted a different rules hash."
	):
		return false
	var aborted: Dictionary = CREATION_COMMAND.build_aborted_event(reserved, PROFILE_ID)["event"]
	profile["character_creation_events"][0] = aborted
	profile["revision"] = aborted["decision_profile_revision"]
	var next := command.duplicate(true)
	next["command_id"] = "e".repeat(32)
	if not _require(
		grants.prepare_reservation(command, profile, rules).get("event") == aborted
			and not grants.prepare_reservation(next, profile, rules)["ok"],
		"Cancelled request lost its decision or stale revision was accepted."
	):
		return false
	next["expected_profile_revision"] = profile["revision"]
	var second: Dictionary = grants.prepare_reservation(next, profile, rules)
	return _require(
		second["ok"] and second["event"]["identity"] == _allocated_identity(next, PROFILE_ID, 1)
			and second["settlement_next_id"] == 2,
		"Cancelled reservation index was reused."
	)


func _check_initial_state(snapshot: Dictionary, expected: Dictionary, receipt: String) -> bool:
	var class_id: String = expected["class_id"]
	var progress: Dictionary = snapshot["progress"]
	var special: Dictionary = snapshot["special_resources"]
	var learned: Dictionary = snapshot["skills"]["ordinary_active"]
	var story: Dictionary = snapshot["quests"]["retained_story_adventure"]
	if not _require(
		progress["hp"] == expected["hp"] and progress["mana"] == expected["mana"]
		and progress["stamina"] == expected["stamina"]
		and special.get("barrier_current") == expected.get("barrier_current")
		and progress["total_xp"] == 0 and progress["route"] == "unselected"
		and not snapshot.has("class_id") and not snapshot.has("resources")
		and snapshot["effects"].size() == 23 and snapshot["timers"].size() == 5
		and snapshot["location"]["map_id"] == "story_valley_world"
		and snapshot["location"]["position"] == [0.0, 0.0, 24.0]
		and snapshot["activities"] == {"story_boss": null}
		and snapshot["network_receipts"] == {} and snapshot["martial_merit"] == 0
		and snapshot["hero_weapon_progression"] == {"receipts": [], "reward_stages": []}
		and snapshot["quests"].size() == 20
		and story["story_stage"] == "report"
		and story["journey"] == {"stage": "valley_hunt", "kills": [0, 0], "repeat_claimed": [0, 0]}
		and story["adventure"]["commissions_claimed"] == [false, false, false]
		and story["sect"]["rank"] == 0 and story["sect"]["earned"] == 0
		and story["sect"]["commissions_claimed"] == [0, 0, 0]
		and snapshot["quests"].has_all([
			"adv_01", "adv_02", "adv_03", "adv_03_upper",
			"ref_QREF-63791-016", "ref_QREF-63791-001", "firewood_task",
			"ref_QREF-63790-018", "ref_QREF-63789-018", "adv_04", "adv_05", "adv_05_rumor",
			"adv_06", "adv_07", "adv_08", "adv_09", "adv_10", "adv_11", "adv_12",
		])
		and snapshot["quests"]["adv_04"]["part_completion_receipts"] == []
		and snapshot["quests"]["adv_05"]["book_stages"] == {}
		and snapshot["quests"]["adv_08"]["state"] == "not_started"
		and snapshot["quests"]["adv_12"]["alliance_purchase_receipts"] == {}
		and snapshot["quests"]["firewood_task"]["phase"] == "not_accepted"
		and learned.size() == (2 if class_id == "physician" else 1)
		and snapshot["skills"]["ascended_martial"].is_empty()
		and snapshot["skills"]["legacy_sword"]["origin_ref"] == null,
		"Unexpected initial resource, location, quest or skill state for %s." % class_id
	):
		return false
	for ability: String in learned:
		if not _require(
			snapshot["skill_bar"].has(ability) and learned[ability] == {
				"phase": 1, "phase_change_receipt_ids": [],
				"acquisition_ref": {"kind": "creation_grant", "receipt_id": receipt},
			},
			"Missing or incorrectly sourced initial skill %s." % ability
		):
			return false
	return true


func _valid_command() -> Dictionary:
	return {
		"command_id": "0123456789abcdef0123456789abcdef",
		"expected_profile_revision": 4,
		"name": "青竹",
		"class_id": "sword",
		"appearance": {
			"body_type": "male",
			"skin_tone_id": "warm",
			"hairstyle_id": "high_knot",
			"outfit_palette_id": "indigo",
		},
	}


func _allocated_identity(
	command: Dictionary,
	profile_id: String,
	allocation_index: int
) -> Dictionary:
	var command_identity: Dictionary = CREATION_COMMAND.identify(command, profile_id)
	var settlement_digest: Dictionary = CREATION_COMMAND.CANONICAL_JSON.sha256([
		profile_id,
		allocation_index,
	])
	return {
		"settlement_id": "settlement:" + settlement_digest["digest"],
		"authority_profile_id": profile_id,
		"allocation_index": allocation_index,
		"request_id": command_identity["request_id"],
		"request_digest": command_identity["request_digest"],
	}


func _plan(command: Dictionary, allocated: Dictionary) -> Dictionary:
	var character_digest: Dictionary = CREATION_COMMAND.CANONICAL_JSON.sha256([
		"new_character",
		allocated["settlement_id"],
	])
	return {
		"character_id": "character:" + character_digest["digest"],
		"created_at_utc": "2026-11-16T12:34:56Z",
		"random_state": {
			"algorithm": "sha256_counter_53_v1",
			"seed_hex": "a".repeat(64),
			"next_block": 0,
		},
		"rules_hash": "b".repeat(64),
		"reservation_profile_revision": command["expected_profile_revision"] + 1,
		"initial_character_digest": "c".repeat(64),
	}


func _require(condition: bool, message: String) -> bool:
	if condition:
		return true
	push_error(message)
	quit(1)
	return false
