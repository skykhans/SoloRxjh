extends RefCounted

const COMMAND: Script = preload("res://scripts/character_creation_command.gd")
const CATALOG: Script = preload("res://scripts/character_template_catalog.gd")
const INITIAL_STATE: Script = preload("res://scripts/character_initial_state.gd")
const VALIDATOR: Script = preload("res://scripts/json_schema_validator.gd")
const EVENT_SCHEMA := "urn:solorxjh:character-creation-event:v1"
const INVENTORY_SCHEMA := "urn:solorxjh:item-locations:v1#/$defs/owned_inventory_state"

var _catalog: Dictionary = CATALOG.grant_catalog()
var _validator: RefCounted = VALIDATOR.new()
var _rules: Dictionary = INITIAL_STATE.load_rules(_catalog, _validator)


# In-memory only. Until other settlement owners are supported, every index must
# be accounted for by a creation event. Never advance the input profile here.
func prepare_reservation(command: Variant, profile: Dictionary, rules_hash: String) -> Dictionary:
	var journal: Variant = profile.get("character_creation_events")
	var counter: Variant = profile.get("settlement_next_id")
	var revision: Variant = profile.get("revision")
	if (
		not profile.get("profile_id") is String or not profile.get("characters") is Array
		or not journal is Array or not counter is int or counter != journal.size()
		or not COMMAND._is_safe_integer(revision, 1, COMMAND.MAX_PROFILE_REVISION)
	):
		return _failure("Invalid profile revision, characters or settlement coverage.")
	var profile_id: String = profile["profile_id"]
	var history := lookup(command, profile_id, journal, rules_hash)
	if not history["ok"]:
		return history
	for index: int in range(journal.size()):
		var event: Dictionary = journal[index]
		if event["identity"]["allocation_index"] != index:
			return _failure("Creation journal does not cover the settlement counter.")
		if event["phase"] == "reserved":
			if event["plan"]["reservation_profile_revision"] != revision:
				return _failure("Pending creation is not at the current revision.")
		elif event["decision_profile_revision"] > revision:
			return _failure("Creation decision exceeds the profile revision.")
	if history["event"] != null:
		return {"ok": true, "event": history["event"], "replayed": true}
	if revision != command["expected_profile_revision"] or profile["characters"].size() >= 6:
		return _failure("Stale profile or character capacity reached.")
	var allocation: Dictionary = COMMAND.allocation_candidate(command, profile_id, counter)
	if not allocation["ok"]:
		return allocation
	var name_key: String = COMMAND.IDENTITY_VALIDATOR.UNICODE_NORMALIZER.normalize_character_name(command["name"])["comparison_key"]
	var ids := {}
	var names := {}
	for character: Variant in profile["characters"]:
		if not character is Dictionary:
			return _failure("Invalid character record.")
		var existing: Dictionary = COMMAND.IDENTITY_VALIDATOR.validate(character.get("identity"))
		if not existing["ok"]:
			return existing
		var key: String = existing["name_comparison_key"]
		var id: String = existing["identity"]["character_id"]
		if names.has(key) or key == name_key or ids.has(id):
			return _failure("Duplicate character name or identity.")
		names[key] = true
		ids[id] = true
	var created := Time.get_datetime_string_from_system(true) + "Z"
	var random_state := {
		"algorithm": COMMAND.RANDOM_STREAM.ALGORITHM,
		"seed_hex": Crypto.new().generate_random_bytes(32).hex_encode(), "next_block": 0,
	}
	var initial := initial_snapshot(command, profile_id, allocation["identity"], created, random_state)
	if not initial["ok"]:
		return initial
	var character_id: String = initial["snapshot"]["identity"]["character_id"]
	if ids.has(character_id):
		return _failure("Allocated character ID already exists.")
	var plan := {
		"character_id": character_id, "created_at_utc": created, "random_state": random_state,
		"rules_hash": rules_hash, "reservation_profile_revision": revision + 1,
		"initial_character_digest": initial["digest"],
	}
	var reserved: Dictionary = COMMAND.build_reserved_event(command, profile_id, allocation["identity"], plan)
	if not reserved["ok"]:
		return reserved
	return {"ok": true, "event": reserved["event"], "replayed": false, "settlement_next_id": counter + 1}


# Build the in-memory candidate before freezing the creation plan.
func initial_snapshot(
	command: Variant, profile_id: String, allocation: Variant,
	created_at_utc: Variant, random_state: Variant
) -> Dictionary:
	var candidate := _candidate(command, profile_id, allocation, created_at_utc, random_state)
	if not candidate["ok"]:
		return candidate
	var digest: Dictionary = COMMAND.CANONICAL_JSON.snapshot_sha256(candidate["fields"])
	if not digest["ok"]:
		return digest
	return {"ok": true, "snapshot": candidate["fields"], "digest": digest["digest"]}


func _candidate(
	command: Variant, profile_id: String, allocation: Variant,
	created_at_utc: Variant, random_state: Variant
) -> Dictionary:
	var identity: Dictionary = COMMAND.initial_identity(
		command, profile_id, allocation, created_at_utc, random_state
	)
	if not identity["ok"]:
		return identity
	var grants := _assemble(
		command["class_id"], allocation["settlement_id"], identity["identity"]["character_id"]
	)
	if not grants["ok"]:
		return grants
	grants["fields"]["identity"] = identity["identity"]
	grants["fields"]["random_state"] = random_state.duplicate(true)
	return grants


func prepare_commit(
	command: Variant, profile_id: String, journal: Variant, rules_hash: String, snapshot: Dictionary
) -> Dictionary:
	var history := _inspect(command, profile_id, journal, rules_hash)
	if not history["ok"]:
		return history
	if history["event"] == null:
		return _failure("Creation request has no reservation.")
	var reservation: Dictionary = history["event"]
	if reservation["phase"] != "reserved":
		return {"ok": true, "event": reservation, "replayed": true}
	var grants: Dictionary = history["pending"]
	if snapshot != grants["fields"]:
		return _failure("Initial snapshot differs from the reconstructed character.")
	var actual := snapshot.duplicate()
	actual.erase("location")
	if not COMMAND.CANONICAL_JSON.encode(actual)["ok"]:
		return _failure("Initial state numbers outside the birth location must be integers.")
	var event := _decision(reservation, grants)
	var validation: Dictionary = _validator.validate(event, {"$ref": EVENT_SCHEMA})
	if not validation["ok"]:
		return validation
	return {"ok": true, "event": event, "replayed": false}


# Inspect the original creation journal, independent of the character's current possessions.
func lookup(command: Variant, profile_id: String, journal: Variant, rules_hash: String) -> Dictionary:
	var history := _inspect(command, profile_id, journal, rules_hash)
	history.erase("pending")
	return history


func _inspect(command: Variant, profile_id: String, journal: Variant, rules_hash: String) -> Dictionary:
	var request: Dictionary = COMMAND.identify(command, profile_id)
	if not request["ok"]:
		return request
	var validation: Dictionary = _validator.validate(journal, {"$ref": EVENT_SCHEMA + "#/$defs/journal"})
	if not validation["ok"]:
		return validation
	var seen := {}
	var previous_index := -1
	var previous_revision := 0
	var match_event: Variant = null
	var pending: Dictionary = {}
	for event: Dictionary in journal:
		var allocation: Dictionary = event["identity"]
		var plan: Dictionary = event["plan"]
		var reserved: Dictionary = COMMAND.build_reserved_event(event["command"], profile_id, allocation, plan)
		if not reserved["ok"]:
			return reserved
		var request_id: String = allocation["request_id"]
		if (
			seen.has(request_id) or allocation["allocation_index"] <= previous_index
			or plan["reservation_profile_revision"] <= previous_revision
			or not COMMAND.CANONICAL_JSON.encode(event)["ok"]
		):
			return _failure("Creation journal has invalid ordering, duplicate requests or non-integer values.")
		seen[request_id] = true
		previous_index = allocation["allocation_index"]
		var grants := _reconstruct(reserved["event"], profile_id, rules_hash)
		if not grants["ok"]:
			return grants
		if event["phase"] == "reserved":
			if event != journal.back():
				return _failure("A pending creation must be the last creation in the journal.")
			if request_id != request["request_id"] and match_event == null:
				return _failure("Another creation is pending.")
			if request_id == request["request_id"]:
				pending = grants
		else:
			previous_revision = plan["reservation_profile_revision"] + 1
			if event["decision_profile_revision"] != previous_revision:
				return _failure("Creation decision revision does not follow its reservation.")
			if event["phase"] == "committed" and event != _decision(reserved["event"], grants):
				return _failure("Creation grant does not match its original settlement.")
		if request_id == request["request_id"]:
			if allocation["request_digest"] != request["request_digest"]:
				return _failure("Creation request ID was reused for a different command.")
			match_event = event.duplicate(true)
	return {"ok": true, "event": match_event, "pending": pending}


func _reconstruct(reservation: Dictionary, profile_id: String, rules_hash: String) -> Dictionary:
	var plan: Dictionary = reservation["plan"]
	if plan["rules_hash"] != rules_hash:
		return _failure("Original creation rules required: %s" % plan["rules_hash"])
	var candidate := _candidate(
		reservation["command"], profile_id, reservation["identity"],
		plan["created_at_utc"], plan["random_state"]
	)
	if not candidate["ok"]:
		return candidate
	var binding: Dictionary = COMMAND.verify_snapshot_binding(
		reservation, profile_id, rules_hash, candidate["fields"]
	)
	if not binding["ok"]:
		return binding
	return candidate


func _decision(reservation: Dictionary, grants: Dictionary) -> Dictionary:
	var event := reservation.duplicate(true)
	event["phase"] = "committed"
	event["decision_profile_revision"] = reservation["plan"]["reservation_profile_revision"] + 1
	event["character_revision_after"] = grants["fields"]["revision"]
	event["inventory_revision_after"] = grants["fields"]["inventory_revision"]
	event.merge(grants["flows"])
	return event


func _assemble(class_id: String, receipt_id: String, character_id: String) -> Dictionary:
	if not _catalog["ok"]:
		return _catalog
	var template: Dictionary = _catalog["classes"][class_id]["template"]
	var fields: Dictionary = _catalog["inventory"].duplicate(true)
	fields["inventory_revision"] += 1
	var authorization := {"kind": "new_character_grant", "authority_receipt_id": receipt_id}
	var stacks := []
	var instances := []
	for ordinal: int in range(2):
		var digest: Dictionary = COMMAND.CANONICAL_JSON.sha256([receipt_id, character_id, ordinal])
		if not digest["ok"]:
			return digest
		var suffix: String = digest["digest"]
		var grant: Dictionary = template["bag_grants"][ordinal]
		var stack := {
			"stack_id": "stack:" + suffix, "item_id": grant["item_id"],
			"binding": "character", "quest_scope": null, "quantity": int(grant["quantity"]),
			"revision": 0, "origin_receipt_id": receipt_id,
		}
		fields["item_stacks"][stack["stack_id"]] = stack
		fields["inventory"]["slots"].append({
			"slot_index": ordinal, "kind": "stack", "target_id": stack["stack_id"],
		})
		stacks.append({
			"character_id": character_id, "stack": stack, "contributions": [], "custody": {"kind": "held"},
		})
		var equipped: Dictionary = template["equipped_grants"][ordinal]
		var profile: String = _catalog["items"][equipped["item_id"]]["initial_instance_profile"]
		var instance: Dictionary = _catalog["profiles"][profile].duplicate(true)
		instance.merge({
			"instance_id": "instance:" + suffix, "lineage_id": "lineage:" + suffix,
			"item_id": equipped["item_id"], "owner_character_id": character_id,
			"binding": "character", "revision": 0, "creation_receipt_id": receipt_id,
		})
		if profile == "hero_sealed_equipment":
			instance["state_origin_receipt_id"] = receipt_id
		fields["equipment_instances"][instance["instance_id"]] = instance
		fields["loadouts"][equipped["loadout_id"]][equipped["slot"]] = instance["instance_id"]
		instances.append({
			"operation": "create", "source_input_indices": [], "custody": {"kind": "held"},
			"instance": instance, "creation_authorization": authorization.duplicate(),
		})
	var validation: Dictionary = _validator.validate(fields, {"$ref": INVENTORY_SCHEMA})
	if not validation["ok"]:
		return validation
	var initial: Dictionary = INITIAL_STATE.build(_catalog, _rules, fields, class_id, receipt_id, _validator)
	if not initial["ok"]:
		return initial
	fields.merge(initial["fields"])
	fields["revision"] = 1
	fields["silver"] = int(template["silver"])
	fields["warehouse_silver"] = 0
	var accounts := []
	for account: String in ["carried_silver", "warehouse_silver"]:
		accounts.append({
			"character_id": character_id, "account": account, "before_balance": 0,
			"after_balance": fields["silver"] if account == "carried_silver" else fields["warehouse_silver"],
			"previous_output": null, "opening_authorization": authorization.duplicate(),
		})
	return {
		"ok": true, "fields": fields,
		"flows": {
			"silver_flow": {
				"receipt_id": receipt_id, "accounts": accounts,
				"movements": [{
					"from_account_index": null, "to_account_index": 0,
					"amount": fields["silver"], "authorization": authorization.duplicate(),
				}],
			},
			"stack_flows": [{
				"receipt_id": receipt_id, "inputs": [], "outputs": stacks,
				"consumptions": [], "mint_authorization": authorization,
			}],
			"instance_flow": {
				"receipt_id": receipt_id, "inputs": [], "outputs": instances, "retirements": [],
			},
		},
	}


func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}
