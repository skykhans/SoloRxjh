extends SceneTree

const LEVEL_AWARD_HISTORY: Script = preload("res://scripts/gameplay/level_award_history.gd")


func _initialize() -> void:
	var table: Dictionary = _load_contract("res://docs/contracts/升级发点.v1.json")
	if table.is_empty():
		return
	var records: Array = table["records"]
	if not _assert(records.size() == 180, "Level award contract does not have 180 rows."):
		return

	var initial: Dictionary = {
		"covered_level": 34,
		"level_award_spans": [{
			"first_level": 2,
			"last_level": 34,
			"kind": "legacy_import_skip",
			"award_rule_version": 1,
			"qigong_points_awarded": 0,
			"ascension_points_awarded": 0,
		}],
	}
	var before_ascension: Dictionary = LEVEL_AWARD_HISTORY.append_experience_awards(
		initial,
		34,
		38,
		5,
		records
	)
	if not _assert(
		before_ascension.get("ok") == true,
		"Pre-ascension award calculation failed: %s" % before_ascension
	):
		return
	if not _assert(
		before_ascension["awards"] == {"qigong_points": 7, "ascension_points": 0},
		"Pre-ascension crossing did not sum newly reached levels 35 through 38."
	):
		return
	var first_span: Dictionary = before_ascension["history_after"]["level_award_spans"][1]
	if not _assert(
		first_span["first_level"] == 35
			and first_span["last_level"] == 38
			and first_span["kind"] == "before_first_ascension",
		"Pre-ascension history span is incorrect."
	):
		return

	var after_ascension: Dictionary = LEVEL_AWARD_HISTORY.append_experience_awards(
		before_ascension["history_after"],
		38,
		40,
		6,
		records
	)
	if not _assert(after_ascension.get("ok") == true, "Post-ascension award calculation failed."):
		return
	if not _assert(
		after_ascension["awards"] == {"qigong_points": 6, "ascension_points": 2},
		"Post-ascension crossing did not use the pre-transaction rank."
	):
		return

	var replay: Dictionary = LEVEL_AWARD_HISTORY.append_experience_awards(
		after_ascension["history_after"],
		38,
		40,
		6,
		records
	)
	if not _assert(
		replay.get("ok") == true
			and replay["awards"] == {"qigong_points": 0, "ascension_points": 0}
			and replay["history_after"] == after_ascension["history_after"],
		"Already covered levels were awarded again."
	):
		return

	var bad_history: Dictionary = after_ascension["history_after"].duplicate(true)
	bad_history["level_award_spans"][0]["last_level"] = 37
	var rejected: Dictionary = LEVEL_AWARD_HISTORY.append_experience_awards(
		bad_history,
		38,
		40,
		6,
		records
	)
	if not _assert(rejected.get("ok") == false, "Malformed span coverage was accepted."):
		return

	if not _check_playable_awards():
		return
	print("Level award history tests passed.")
	quit(0)


func _check_playable_awards() -> bool:
	var created := PlayableCharacter.create_new({
		"character_id": "award_test", "name": "修行弟子", "class_id": "sword",
		"appearance": {"body_type": "male", "skin_tone_id": "ivory", "hairstyle_id": "high_knot", "outfit_palette_id": "indigo"},
		"created_at_utc": "2026-12-14T00:00:00Z",
	})
	if not _assert(created.ok, str(created.get("error", ""))):
		return false
	var pc: PlayableCharacter = created.character
	pc.grant_xp(655500)
	if not _assert(pc.level == 115 and pc.qigong_points == 194 and pc.ascension_points == 0, "Before ascension awards"):
		return false
	pc.apply_customization_draft({"rank": 6, "route": "lawful"})
	var gained := pc.grant_xp(1000000)
	if not _assert(pc.level == 180 and pc.qigong_points == 389 and pc.ascension_points == 65 and gained.credited == 955500, "Crossing the cap after ascension"):
		return false
	if not _assert(pc.grant_xp(100).credited == 0 and pc.xp == 0 and pc.grant_practice(10).credited == 10, "Cap should only stop XP"):
		return false
	var saved := pc.to_profile_record()
	var restored: PlayableCharacter = PlayableCharacter.from_profile_record(saved).character
	restored.apply_customization_draft({"level": 179})
	var replay := restored.grant_xp(17900)
	if not _assert(restored.level == 180 and replay.ascension_points == 0 and restored.ascension_points == 65 and restored.qigong_points == 389, "Repeated level credited twice"):
		return false
	saved.playable_state.level_award_history.level_award_spans[1].ascension_points_awarded = 66
	if not _assert(not PlayableCharacter.from_profile_record(saved).ok, "Invalid award history accepted"):
		return false
	saved.playable_state.erase("level_award_history")
	saved.playable_state.erase("ascension_points")
	var legacy: PlayableCharacter = PlayableCharacter.from_profile_record(saved).character
	return _assert(legacy.level_award_history.covered_level == 180 and legacy.ascension_points == 0 and legacy.qigong_points == 389, "Legacy points were reissued")


func _load_contract(path: String) -> Dictionary:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		_fail("Level award contract is missing.")
		return {}
	var json: JSON = JSON.new()
	if json.parse(file.get_as_text()) != OK or not json.data is Dictionary:
		_fail("Level award contract is invalid JSON.")
		return {}
	return json.data


func _assert(condition: bool, message: String) -> bool:
	if condition:
		return true
	_fail(message)
	return false


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
