extends RefCounted

const STRICT_JSON := preload("res://scripts/strict_json.gd")
const CANONICAL := preload("res://scripts/canonical_json.gd")
const HEADER := {
	"manifest_version": 1, "protocol_version": 1,
	"content_version": "jianghu-godot-1", "engine_version": "4.7.2",
}
const ARTIFACTS := ["gd", "tscn", "scn", "tres", "res", "gdshader", "gdshaderinc"]
const CONFIG_ROOT := "res://assets/config/"
const PATH_PATTERN := "^res://(?:[a-z0-9_](?:[a-z0-9_.-]*[a-z0-9_-])?/)*[a-z0-9_](?:[a-z0-9_.-]*[a-z0-9_-])?(?![\\s\\S])"


# Source-project inventory only. Exported script remaps need their own inventory.
static func editor_inventory() -> Dictionary:
	if not OS.has_feature("editor"):
		return _failure("导出包不能使用开发版规则清单。")
	var paths: Array[String] = ["res://project.godot"]
	var root := DirAccess.open("res://")
	for folder: String in ["assets", "scenes", "scripts"]:
		if root.is_link(folder):
			return _failure("规则目录不能使用链接：" + folder)
		var error := _collect("res://" + folder, paths)
		if not error.is_empty():
			return _failure(error)
	paths.sort()
	var files := []
	var pattern := RegEx.create_from_string(PATH_PATTERN)
	for path: String in paths:
		if pattern.search(path) == null or root.is_link(path):
			return _failure("无效的规则文件路径：" + path)
		var digest := FileAccess.get_sha256(path)
		if digest.is_empty():
			return _failure("无法读取规则文件：" + path)
		files.append({"path": path, "kind": _kind(path), "sha256": digest})
	var payload := HEADER.duplicate()
	payload["files"] = files
	return {"ok": true, "payload": payload}


static func _collect(folder: String, paths: Array[String]) -> String:
	var directory := DirAccess.open(folder)
	if directory == null:
		return "无法打开规则目录：" + folder
	directory.include_hidden = true
	for name: String in directory.get_files():
		var path := folder.path_join(name)
		var extension := name.get_extension().to_lower()
		if extension in ARTIFACTS or (path.begins_with(CONFIG_ROOT) and extension == "json"):
			paths.append(path)
	for child: String in directory.get_directories():
		var path := folder.path_join(child)
		if directory.is_link(child):
			return "规则目录不能使用链接：" + path
		var error := _collect(path, paths)
		if not error.is_empty():
			return error
	return ""


static func _kind(path: String) -> String:
	return "config" if path.begins_with(CONFIG_ROOT) and path.ends_with(".json") else "rules_artifact"


static func decode(source: String) -> Dictionary:
	var parsed := STRICT_JSON.parse(source)
	if not parsed["ok"]:
		return parsed
	var payload: Variant = parsed["data"]
	if not payload is Dictionary or payload.size() != HEADER.size() + 1:
		return _failure("规则清单字段无效。")
	for key: String in HEADER:
		if typeof(payload.get(key)) != typeof(HEADER[key]) or payload[key] != HEADER[key]:
			return _failure("规则清单版本不匹配：" + key)
	if not payload.get("files") is Array or payload["files"].is_empty():
		return _failure("规则清单缺少文件。")
	var pattern := RegEx.create_from_string(PATH_PATTERN)
	var hex := RegEx.create_from_string("^[0-9a-f]{64}(?![\\s\\S])")
	var previous := ""
	for item: Variant in payload["files"]:
		if not item is Dictionary or item.size() != 3 or not item.get("path") is String:
			return _failure("规则文件条目无效。")
		var path: String = item["path"]
		if (
			pattern.search(path) == null or path == "res://rules_manifest.json"
			or path <= previous or item.get("kind") != _kind(path)
			or not item.get("sha256") is String or hex.search(item["sha256"]) == null
		):
			return _failure("规则文件路径、顺序、类型或摘要无效：" + path)
		previous = path
	var encoded := CANONICAL.sha256(payload)
	if not encoded["ok"]:
		return encoded
	return {"ok": true, "payload": payload, "rules_hash": encoded["digest"]}


static func check_editor_files(payload: Dictionary) -> String:
	var actual := editor_inventory()
	if not actual["ok"]:
		return actual["error"]
	var current: Array = actual["payload"]["files"]
	var expected: Array = payload["files"]
	for index: int in range(mini(current.size(), expected.size())):
		if current[index] != expected[index]:
			var path: String = expected[index]["path"]
			if current[index]["path"] < path:
				path = current[index]["path"]
			return "规则文件已变化，请重新启动：" + path
	if current.size() != expected.size():
		var longer := current if current.size() > expected.size() else expected
		return "规则文件集合已变化，请重新启动：" + longer[mini(current.size(), expected.size())]["path"]
	return ""


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
