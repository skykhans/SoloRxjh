extends SceneTree

const STRICT_JSON: Script = preload("res://scripts/strict_json.gd")


func _initialize() -> void:
	var duplicate_documents: Array[String] = [
		"{\"a\":1,\"a\":2}",
		"{\"outer\":{\"x\":1,\"x\":2}}",
		"{\"a\":1,\"\\u0061\":2}",
		"[{\"x\":1,\"x\":2}]",
	]
	for document: String in duplicate_documents:
		if not _require(
			STRICT_JSON.has_duplicate_object_keys(document),
			"A duplicate object key was not detected."
		):
			return
	var unique_documents: Array[String] = [
		"{\"a\":1,\"b\":{\"x\":2,\"y\":3}}",
		"{\"text\":\"commas, braces { } and escaped quote \\\" stay inside a string\"}",
		"{\"a\":1,\"\\u0062\":2}",
		"[1,true,null,{\"slash\":\"\\/\"}]",
	]
	for document: String in unique_documents:
		if not _require(
			not STRICT_JSON.has_duplicate_object_keys(document),
			"A unique-key JSON document was rejected."
		):
			return
	var parsed: Dictionary = STRICT_JSON.parse(
		'{"revision":-12,"nested":{"revision":1.0,"text":"42","values":[1,2e0,true,null,9007199254740991]}}'
	)
	if not _require(parsed["ok"], "Mixed JSON numbers could not be decoded."):
		return
	var nested: Dictionary = parsed["data"]["nested"]
	var values: Array = nested["values"]
	if not _require(
		parsed["data"]["revision"] is int and parsed["data"]["revision"] == -12
		and nested["revision"] is float and nested["text"] == "42"
		and values[0] is int and values[1] is float and values[2] is bool and values[3] == null
		and values[4] is int and values[4] == 9007199254740991,
		"Integer tokens, exponents or nested values lost their original types."
	):
		return
	for invalid: String in duplicate_documents + [
		'{"a":[],"a":1}', '[9007199254740992]', '[-9007199254740992]',
		'[1,]', '{"k":0,}', '[01]', '[1e999]', '{"a":1} []',
	]:
		if not _require(not STRICT_JSON.parse(invalid)["ok"], "Invalid JSON accepted: " + invalid):
			return
	print("Strict JSON duplicate-key checks passed.")
	quit(0)


func _require(condition: bool, message: String) -> bool:
	if condition:
		return true
	push_error(message)
	quit(1)
	return false
