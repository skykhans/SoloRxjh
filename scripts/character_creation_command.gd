extends RefCounted

const CANONICAL_JSON: Script = preload("res://scripts/canonical_json.gd")
const IDENTITY_VALIDATOR: Script = preload("res://scripts/character_identity_validator.gd")
const RANDOM_STREAM: Script = preload("res://scripts/gameplay/random_stream.gd")
const MAX_PROFILE_REVISION: int = 9007199254740991
const MAX_ALLOCATION_INDEX: int = 9007199254740990


static func allocation_candidate(
	command: Variant, authority_profile_id: String, index: Variant
) -> Dictionary:
	var command_result: Dictionary = identify(command, authority_profile_id)
	if not command_result["ok"]:
		return command_result
	if not _is_safe_integer(index, 0, MAX_ALLOCATION_INDEX):
		return _failure("Settlement counter is invalid or exhausted.")
	var digest: Dictionary = CANONICAL_JSON.sha256([authority_profile_id, index])
	if not digest["ok"]:
		return digest
	return {"ok": true, "identity": {
		"settlement_id": "settlement:" + digest["digest"],
		"authority_profile_id": authority_profile_id,
		"allocation_index": index,
		"request_id": command_result["request_id"],
		"request_digest": command_result["request_digest"],
	}}


static func resolve_allocation(
	command: Variant, authority_profile_id: String, settlement_identity: Variant
) -> Dictionary:
	if not settlement_identity is Dictionary:
		return _failure("Allocated settlement identity must be an object.")
	var candidate := allocation_candidate(command, authority_profile_id, settlement_identity.get("allocation_index"))
	if not candidate["ok"]:
		return candidate
	if settlement_identity != candidate["identity"]:
		return _failure("Allocated settlement identity does not belong to this command.")
	var character_digest: Dictionary = CANONICAL_JSON.sha256([
		"new_character", settlement_identity["settlement_id"],
	])
	if not character_digest["ok"]:
		return character_digest
	return {"ok": true, "character_id": "character:" + character_digest["digest"]}


static func initial_identity(
	command: Variant,
	authority_profile_id: String,
	settlement_identity: Variant,
	created_at_utc: Variant,
	random_state: Variant
) -> Dictionary:
	var allocation := resolve_allocation(command, authority_profile_id, settlement_identity)
	if not allocation["ok"]:
		return allocation
	if (
		not RANDOM_STREAM.validate_state(random_state).is_empty()
		or typeof(random_state["next_block"]) != TYPE_INT
		or random_state["next_block"] != 0
	):
		return _failure("Character creation requires a fresh random stream.")
	return IDENTITY_VALIDATOR.validate({
		"character_id": allocation["character_id"],
		"name": command["name"],
		"class_id": command["class_id"],
		"appearance": command["appearance"],
		"created_at_utc": created_at_utc,
	})


static func build_character_identity(
	command: Variant,
	authority_profile_id: String,
	settlement_identity: Variant,
	plan: Variant
) -> Dictionary:
	if not _has_exact_keys(plan, [
		"character_id",
		"created_at_utc",
		"random_state",
		"rules_hash",
		"reservation_profile_revision",
		"initial_character_digest",
	]):
		return _failure("Character creation plan must match its strict six-key root.")
	var validation := initial_identity(
		command, authority_profile_id, settlement_identity, plan["created_at_utc"], plan["random_state"]
	)
	if not validation["ok"]:
		return validation
	if (
		not is_same(plan["character_id"], validation["identity"]["character_id"])
		or not _is_lower_hex(plan["rules_hash"], 64)
		or not _is_lower_hex(plan["initial_character_digest"], 64)
		or not _is_safe_integer(
			plan["reservation_profile_revision"],
			1,
			9007199254740990
		)
		or plan["reservation_profile_revision"]
			!= command["expected_profile_revision"] + 1
	):
		return _failure("Character creation plan is invalid or belongs to another reservation.")
	return {
		"ok": true,
		"identity": validation["identity"],
	}


static func build_reserved_event(
	command: Variant,
	authority_profile_id: String,
	settlement_identity: Variant,
	plan: Variant
) -> Dictionary:
	var identity_result: Dictionary = build_character_identity(
		command,
		authority_profile_id,
		settlement_identity,
		plan
	)
	if not identity_result.get("ok", false):
		return identity_result
	return {
		"ok": true,
		"event": {
			"phase": "reserved",
			"identity": settlement_identity.duplicate(true),
			"command": command.duplicate(true),
			"plan": plan.duplicate(true),
		},
	}


static func _reserved_identity(
	reserved_event: Variant,
	authority_profile_id: String
) -> Dictionary:
	if (
		not _has_exact_keys(reserved_event, ["phase", "identity", "command", "plan"])
		or reserved_event["phase"] != "reserved"
	):
		return _failure("Expected a reserved character creation event.")
	return build_character_identity(
		reserved_event["command"],
		authority_profile_id,
		reserved_event["identity"],
		reserved_event["plan"]
	)


static func verify_snapshot_binding(
	reserved_event: Variant,
	authority_profile_id: String,
	rules_hash: String,
	snapshot: Dictionary
) -> Dictionary:
	var identity_result := _reserved_identity(reserved_event, authority_profile_id)
	if not identity_result["ok"]:
		return identity_result
	var plan: Dictionary = reserved_event["plan"]
	if (
		rules_hash != plan["rules_hash"]
		or snapshot.get("identity") != identity_result["identity"]
		or snapshot.get("random_state") != plan["random_state"]
	):
		return _failure("Initial snapshot identity, rules or random state differ from the reservation.")
	var digest: Dictionary = CANONICAL_JSON.snapshot_sha256(snapshot)
	if not digest["ok"] or digest["digest"] != plan["initial_character_digest"]:
		return _failure("Initial snapshot digest differs from the reservation.")
	return {"ok": true}


static func build_aborted_event(
	reserved_event: Variant,
	authority_profile_id: String
) -> Dictionary:
	var identity_result := _reserved_identity(reserved_event, authority_profile_id)
	if not identity_result.get("ok", false):
		return identity_result
	var reservation_revision: int = reserved_event["plan"]["reservation_profile_revision"]
	return {
		"ok": true,
		"event": {
			"phase": "aborted",
			"identity": reserved_event["identity"].duplicate(true),
			"command": reserved_event["command"].duplicate(true),
			"plan": reserved_event["plan"].duplicate(true),
			"decision_profile_revision": reservation_revision + 1,
			"reason": "user_cancelled",
		},
	}


static func identify(command: Variant, authority_profile_id: String) -> Dictionary:
	if not _has_exact_keys(command, [
		"command_id",
		"expected_profile_revision",
		"name",
		"class_id",
		"appearance",
	]):
		return _failure("Character creation command must match its strict five-key root.")
	if not _is_valid_profile_id(authority_profile_id):
		return _failure("Authority profile ID is invalid.")
	if (
		typeof(command["command_id"]) != TYPE_STRING
		or not _is_lower_hex(command["command_id"], 32)
	):
		return _failure("Command ID must be sixteen CSPRNG bytes encoded as lowercase hex.")
	if (
		typeof(command["expected_profile_revision"]) != TYPE_INT
		or command["expected_profile_revision"] < 0
		or command["expected_profile_revision"] > MAX_PROFILE_REVISION - 2
	):
		return _failure("Expected profile revision cannot safely reserve and decide a creation.")
	if typeof(command["name"]) != TYPE_STRING:
		return _failure("Character name must be a string.")
	var name_result: Dictionary = IDENTITY_VALIDATOR.UNICODE_NORMALIZER.normalize_character_name(
		command["name"]
	)
	if (
		not name_result.get("ok", false)
		or name_result["character_name"] != command["name"]
	):
		return _failure("Character name must be trimmed, NFC, and valid.")
	var identity_result: Dictionary = IDENTITY_VALIDATOR.validate_appearance(
		command["class_id"], command["appearance"]
	)
	if not identity_result.get("ok", false):
		return _failure("Character command identity is invalid: %s" % identity_result.get("error", "unknown"))

	var command_copy: Dictionary = command.duplicate(true)
	var request_id_result: Dictionary = CANONICAL_JSON.encode([
		"new_character",
		authority_profile_id,
		command["command_id"],
	])
	if not request_id_result.get("ok", false):
		return _failure(request_id_result.get("error", "Request ID encoding failed."))
	var digest_result: Dictionary = CANONICAL_JSON.sha256(command_copy)
	if not digest_result.get("ok", false):
		return _failure(digest_result.get("error", "Command digest failed."))
	return {
		"ok": true,
		"request_id": request_id_result["text"],
		"request_digest": digest_result["digest"],
		"command": command_copy,
	}


static func _has_exact_keys(value: Variant, expected_keys: Array) -> bool:
	if not value is Dictionary or value.size() != expected_keys.size():
		return false
	for key: String in expected_keys:
		if not value.has(key):
			return false
	return true


static func _is_valid_profile_id(value: String) -> bool:
	if value.length() != 40 or not value.begins_with("profile_"):
		return false
	for index: int in range(8, value.length()):
		var codepoint: int = value.unicode_at(index)
		if not (codepoint in range(48, 58) or codepoint in range(97, 103)):
			return false
	return true


static func _is_lower_hex(value: Variant, expected_length: int) -> bool:
	if not value is String or value.length() != expected_length:
		return false
	for index: int in range(value.length()):
		var codepoint: int = value.unicode_at(index)
		if not (codepoint in range(48, 58) or codepoint in range(97, 103)):
			return false
	return true


static func _is_safe_integer(value: Variant, minimum: int, maximum: int) -> bool:
	return (
		typeof(value) == TYPE_INT
		and value >= minimum
		and value <= maximum
	)


static func _failure(message: String) -> Dictionary:
	return {
		"ok": false,
		"error": message,
	}
