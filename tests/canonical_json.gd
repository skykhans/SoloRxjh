extends SceneTree

const CANONICAL_JSON: Script = preload("res://scripts/canonical_json.gd")


func _initialize() -> void:
	var ordered: Dictionary = {
		"z": 0,
		"é": "slash/line\u2028",
		"a": [true, false, null, -12],
	}
	if not _require(
		_text(ordered) == "{\"a\":[true,false,null,-12],\"z\":0,\"é\":\"slash/line\u2028\"}",
		"Object keys or literal encoding do not follow the canonical form."
	):
		return
	var reversed: Dictionary = {
		"a": [true, false, null, -12],
		"é": "slash/line\u2028",
		"z": 0,
	}
	if not _require(
		_text(ordered) == _text(reversed),
		"Dictionary insertion order changed canonical output."
	):
		return
	if not _require(
		_text("\"\\/\b\f\n\r\t\u0001") == "\"\\\"\\\\/\\u0008\\u000c\\u000a\\u000d\\u0009\\u0001\"",
		"String escaping does not match the required lowercase control escapes."
	):
		return
	var digest: Dictionary = CANONICAL_JSON.sha256({"a": 1})
	if not _require(
		digest.get("digest") == "015abd7f5cc57a2dd94b7590f04ad8084273905ee33ec5cebeae62276a97f862",
		"SHA-256 digest did not use the canonical UTF-8 bytes."
	):
		return
	var invalid_values: Array[Variant] = [
		1.0,
		{"valid": 1, 3: "invalid key"},
		{"nested": [1, 2.0]},
	]
	for invalid: Variant in invalid_values:
		if not _require(
			not CANONICAL_JSON.encode(invalid).get("ok", false),
			"An unsupported canonical JSON value was accepted."
		):
			return

	var contract: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://docs/contracts/快照摘要.v1.json")
	)
	for vector: Dictionary in contract["golden_vectors"]:
		var input := JSON.new()
		if not _require(input.parse(vector["input_json"]) == OK, "Invalid snapshot fixture."):
			return
		var snapshot: Dictionary = CANONICAL_JSON.snapshot_sha256(input.data)
		if not _require(
			snapshot.get("text") == vector["encoded_tree_utf8"]
				and snapshot.get("digest") == vector["sha256"],
			"Snapshot encoding mismatch: %s" % vector["input_json"]
		):
			return
	for invalid: Variant in [INF, NAN, 9007199254740992, -9007199254740992, {1: true}, Vector2.ZERO]:
		if not _require(
			not CANONICAL_JSON.snapshot_sha256({"nested": [invalid]})["ok"],
			"Invalid nested snapshot data was accepted."
		):
			return
	if not _require(
		CANONICAL_JSON.snapshot_sha256(1)["digest"] == CANONICAL_JSON.snapshot_sha256(1.0)["digest"]
			and CANONICAL_JSON.snapshot_sha256({})["digest"] != CANONICAL_JSON.snapshot_sha256([])["digest"],
		"Snapshot type or number normalization failed."
	):
		return
	print("Canonical JSON and snapshot checks passed.")
	quit(0)


func _text(value: Variant) -> String:
	var result: Dictionary = CANONICAL_JSON.encode(value)
	if not result.get("ok", false):
		push_error(str(result.get("error", "Canonical encoding failed.")))
		quit(1)
		return ""
	return result["text"]


func _require(condition: bool, message: String) -> bool:
	if condition:
		return true
	push_error(message)
	quit(1)
	return false
