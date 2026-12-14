extends RefCounted


static func has_duplicate_object_keys(source: String) -> bool:
	var cursor: Dictionary = {"index": 0}
	return _scan_value(source, cursor)


# Godot parses JSON numbers as floats. Restore only integer tokens, at any depth.
static func parse(source: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(source) != OK:
		return {"ok": false, "error": "JSON错误：%s" % json.get_error_message()}
	var cursor := {"index": 0, "value": json.data}
	if _scan_value(source, cursor):
		return {"ok": false, "error": cursor.get("error", "JSON格式无效")}
	_skip_whitespace(source, cursor)
	if cursor["index"] != source.length():
		return {"ok": false, "error": "JSON末尾包含额外内容"}
	return {"ok": true, "data": cursor["value"]}


static func _scan_value(source: String, cursor: Dictionary) -> bool:
	_skip_whitespace(source, cursor)
	if cursor["index"] >= source.length():
		return false
	var codepoint: int = source.unicode_at(cursor["index"])
	if codepoint == 0x7B:
		if cursor.has("value") and not cursor["value"] is Dictionary:
			return true
		return _scan_object(source, cursor)
	if codepoint == 0x5B:
		if cursor.has("value") and not cursor["value"] is Array:
			return true
		return _scan_array(source, cursor)
	if codepoint == 0x22:
		return not _skip_string(source, cursor)
	return _scan_primitive(source, cursor)


static func _scan_object(source: String, cursor: Dictionary) -> bool:
	var decoding := cursor.has("value")
	var object: Dictionary = cursor["value"] if decoding else {}
	cursor["index"] += 1
	_skip_whitespace(source, cursor)
	if _consume_if(source, cursor, 0x7D):
		return false
	var seen_keys: Dictionary = {}
	while cursor["index"] < source.length():
		_skip_whitespace(source, cursor)
		if cursor["index"] >= source.length() or source.unicode_at(cursor["index"]) != 0x22:
			return false
		var key_result: Dictionary = _read_string(source, cursor)
		if key_result.is_empty():
			return true
		var key: String = key_result["value"]
		if seen_keys.has(key):
			cursor["error"] = "JSON包含重复对象键"
			return true
		seen_keys[key] = true
		_skip_whitespace(source, cursor)
		if not _consume_if(source, cursor, 0x3A):
			return false
		if decoding:
			if not object.has(key):
				return true
			cursor["value"] = object[key]
		if _scan_value(source, cursor):
			return true
		if decoding:
			object[key] = cursor["value"]
			cursor["value"] = object
		_skip_whitespace(source, cursor)
		if _consume_if(source, cursor, 0x7D):
			return false
		if not _consume_if(source, cursor, 0x2C):
			return false
		_skip_whitespace(source, cursor)
		if decoding and _consume_if(source, cursor, 0x7D):
			return true
	return false


static func _scan_array(source: String, cursor: Dictionary) -> bool:
	var decoding := cursor.has("value")
	var items: Array = cursor["value"] if decoding else []
	var index := 0
	cursor["index"] += 1
	_skip_whitespace(source, cursor)
	if _consume_if(source, cursor, 0x5D):
		return false
	while cursor["index"] < source.length():
		if decoding:
			if index >= items.size():
				return true
			cursor["value"] = items[index]
		if _scan_value(source, cursor):
			return true
		if decoding:
			items[index] = cursor["value"]
			index += 1
			cursor["value"] = items
		_skip_whitespace(source, cursor)
		if _consume_if(source, cursor, 0x5D):
			return false
		if not _consume_if(source, cursor, 0x2C):
			return false
	return false


static func _scan_primitive(source: String, cursor: Dictionary) -> bool:
	var start: int = cursor["index"]
	while cursor["index"] < source.length():
		var codepoint: int = source.unicode_at(cursor["index"])
		if (
			codepoint == 0x20
			or codepoint == 0x09
			or codepoint == 0x0A
			or codepoint == 0x0D
			or codepoint in [0x2C, 0x5D, 0x7D]
		):
			break
		cursor["index"] += 1
	if cursor.get("value") is float:
		var token := source.substr(start, cursor["index"] - start)
		if _is_integer_token(token):
			if token.trim_prefix("-").length() > 16 or absi(token.to_int()) > 9007199254740991:
				cursor["error"] = "JSON整数超出安全范围"
				return true
			cursor["value"] = token.to_int()
		elif not token.contains(".") and not token.contains("e") and not token.contains("E"):
			return true
		elif not is_finite(cursor["value"]):
			return true
	return false


static func _read_string(source: String, cursor: Dictionary) -> Dictionary:
	cursor["index"] += 1
	var segments: PackedStringArray = []
	while cursor["index"] < source.length():
		var codepoint: int = source.unicode_at(cursor["index"])
		cursor["index"] += 1
		if codepoint == 0x22:
			return {
				"ok": true,
				"value": "".join(segments),
			}
		if codepoint < 0x20:
			return {}
		if codepoint != 0x5C:
			segments.push_back(String.chr(codepoint))
			continue
		if cursor["index"] >= source.length():
			return {}
		var escape: int = source.unicode_at(cursor["index"])
		cursor["index"] += 1
		match escape:
			0x22:
				segments.push_back("\"")
			0x5C:
				segments.push_back("\\")
			0x2F:
				segments.push_back("/")
			0x62:
				segments.push_back("\b")
			0x66:
				segments.push_back("\f")
			0x6E:
				segments.push_back("\n")
			0x72:
				segments.push_back("\r")
			0x74:
				segments.push_back("\t")
			0x75:
				var decoded: Dictionary = _read_unicode_escape(source, cursor)
				if decoded.is_empty():
					return {}
				segments.push_back(String.chr(decoded["codepoint"]))
			_:
				return {}
	return {}


static func _skip_string(source: String, cursor: Dictionary) -> bool:
	cursor["index"] += 1
	while cursor["index"] < source.length():
		var codepoint: int = source.unicode_at(cursor["index"])
		cursor["index"] += 1
		if codepoint == 0x22:
			return true
		if codepoint == 0x5C:
			if cursor["index"] >= source.length():
				return false
			cursor["index"] += 1
	return false


static func _read_unicode_escape(source: String, cursor: Dictionary) -> Dictionary:
	if cursor["index"] + 4 > source.length():
		return {}
	var codepoint: int = 0
	for offset: int in range(4):
		var digit: int = _hex_value(source.unicode_at(cursor["index"] + offset))
		if digit < 0:
			return {}
		codepoint = codepoint * 16 + digit
	cursor["index"] += 4
	if codepoint >= 0xD800 and codepoint <= 0xDBFF:
		if (
			cursor["index"] + 6 > source.length()
			or source.unicode_at(cursor["index"]) != 0x5C
			or source.unicode_at(cursor["index"] + 1) != 0x75
		):
			return {}
		cursor["index"] += 2
		var low: int = 0
		for offset: int in range(4):
			var digit: int = _hex_value(source.unicode_at(cursor["index"] + offset))
			if digit < 0:
				return {}
			low = low * 16 + digit
		if low < 0xDC00 or low > 0xDFFF:
			return {}
		cursor["index"] += 4
		codepoint = 0x10000 + ((codepoint - 0xD800) << 10) + low - 0xDC00
	elif codepoint >= 0xDC00 and codepoint <= 0xDFFF:
		return {}
	return {
		"codepoint": codepoint,
	}


static func _hex_value(codepoint: int) -> int:
	if codepoint in range(48, 58):
		return codepoint - 48
	if codepoint in range(65, 71):
		return codepoint - 55
	if codepoint in range(97, 103):
		return codepoint - 87
	return -1


static func _is_integer_token(token: String) -> bool:
	if token.is_empty():
		return false
	var index: int = 0
	if token.unicode_at(index) == 0x2D:
		index += 1
		if index >= token.length():
			return false
	if token.unicode_at(index) == 0x30:
		return index == token.length() - 1
	if token.unicode_at(index) not in range(49, 58):
		return false
	index += 1
	while index < token.length():
		if token.unicode_at(index) not in range(48, 58):
			return false
		index += 1
	return true


static func _skip_whitespace(source: String, cursor: Dictionary) -> void:
	while cursor["index"] < source.length():
		var codepoint: int = source.unicode_at(cursor["index"])
		if codepoint not in [0x20, 0x09, 0x0A, 0x0D]:
			return
		cursor["index"] += 1


static func _consume_if(source: String, cursor: Dictionary, expected: int) -> bool:
	if (
		cursor["index"] >= source.length()
		or source.unicode_at(cursor["index"]) != expected
	):
		return false
	cursor["index"] += 1
	return true
