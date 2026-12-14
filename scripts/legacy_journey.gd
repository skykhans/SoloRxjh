extends RefCounted

const CANONICAL := preload("res://scripts/canonical_json.gd")
const CREATION := preload("res://scripts/character_creation_command.gd")


static func integer(value: Variant, minimum: int = 0) -> bool:
	return (value is int or value is float) and value >= minimum and value <= 9007199254740991 and value == floor(value)


# Format 15 hashes the character without the event log, including the rest of local_journey.
static func snapshot_digest(character: Dictionary) -> Dictionary:
	var snapshot := character.duplicate()
	snapshot["local_journey"] = character["local_journey"].duplicate()
	snapshot["local_journey"].erase("events")
	return CANONICAL.snapshot_sha256(snapshot)


static func inspect(character: Dictionary) -> String:
	var events: Array = character["local_journey"]["events"]
	if not integer(character.get("revision")) or character["revision"] != events.size() + 1:
		return "旧档角色修订与历程条数不一致。"
	var seen := {}
	for index: int in events.size():
		var event: Variant = events[index]
		if not event is Dictionary or not event.get("command") is Dictionary:
			return "第 %d 条历程缺少指令。" % (index + 1)
		var command: Dictionary = event["command"]
		if (
			not CREATION._is_lower_hex(event.get("after_digest"), 64)
			or not CREATION._is_lower_hex(command.get("command_id"), 32) or seen.has(command["command_id"])
			or not integer(command.get("expected_revision")) or command["expected_revision"] != index + 1
			or not command.get("action") is String or not command.get("args") is Dictionary
		):
			return "第 %d 条历程的指令、修订或摘要格式无效。" % (index + 1)
		seen[command["command_id"]] = true
	if not events.is_empty():
		var result := snapshot_digest(character)
		if not result["ok"] or result["digest"] != events[-1]["after_digest"]:
			return "角色快照与末次历程摘要不一致。"
	return ""


# Compare the purchase-only inventory path with the recorded opening flows.
# Current prices are a cross-check, not proof of the historical game rules.
static func purchases(character: Dictionary, creation: Dictionary, items: Dictionary) -> Dictionary:
	var commands := []
	for event: Dictionary in character["local_journey"]["events"]:
		var command: Dictionary = event["command"]
		match command["action"]:
			"town_buy":
				commands.append(command)
			"field_accept", "map_travel", "field_enemy_strike", "respawn":
				continue
			_:
				return {"error": "含未支持的操作，无法核对购买收支。"}
	if commands.is_empty():
		return {"count": 0}
	var id: String = character["identity"]["character_id"]
	var receipt: String = creation["identity"]["settlement_id"]
	var silver: Variant = creation.get("silver_flow")
	var flows: Variant = creation.get("stack_flows")
	if (
		not silver is Dictionary or not is_same(silver.get("receipt_id"), receipt)
		or not silver.get("accounts") is Array or not integer(creation.get("inventory_revision_after"))
		or not flows is Array or flows.size() != 1 or not flows[0] is Dictionary
		or not is_same(flows[0].get("receipt_id"), receipt) or not flows[0].get("outputs") is Array
	):
		return {"error": "创建收据不完整，无法核对购买收支。"}
	var opening := -1
	for account: Variant in silver["accounts"]:
		if not account is Dictionary or not is_same(account.get("character_id"), id):
			return {"error": "创建收据的银两归属无效。"}
		if is_same(account.get("account"), "carried_silver"):
			if opening != -1 or not integer(account.get("after_balance")):
				return {"error": "创建收据的随身银两无效。"}
			opening = int(account["after_balance"])
	if opening == -1:
		return {"error": "创建收据缺少随身银两。"}
	var stacks := {}
	var by_item := {}
	for output: Variant in flows[0]["outputs"]:
		if not output is Dictionary or not is_same(output.get("character_id"), id) or not output.get("stack") is Dictionary:
			return {"error": "创建收据的物品归属无效。"}
		var stack: Dictionary = output["stack"]
		if (
			not stack.get("item_id") is String or not stack.get("stack_id") is String
			or by_item.has(stack["item_id"]) or stacks.has(stack["stack_id"])
			or not is_same(stack.get("origin_receipt_id"), receipt)
			or not integer(stack.get("quantity"), 1) or not integer(stack.get("revision"))
		):
			return {"error": "创建收据的物品堆记录无效。"}
		stacks[stack["stack_id"]] = stack.duplicate()
		by_item[stack["item_id"]] = stacks[stack["stack_id"]]
	var balance := opening
	var balances := {}
	for command: Dictionary in commands:
		var args: Dictionary = command["args"]
		var item: Variant = args.get("item_id")
		if (
			not item is String or not by_item.has(item) or not items.has(item)
			or not integer(items[item].get("buy_price"), 1)
			or not is_same(args.get("npc_id"), "npc_pingshizhi") or not is_same(args.get("map_id"), "hyunbo_town")
		):
			return {"error": "第 %d 条历程的商品或商店不支持对账。" % command["expected_revision"]}
		balance -= int(items[item]["buy_price"])
		if balance < 0:
			return {"error": "第 %d 条历程的购买余额不足。" % command["expected_revision"]}
		var stack: Dictionary = by_item[item]
		stack["quantity"] = int(stack["quantity"]) + 1
		stack["revision"] = int(stack["revision"]) + 1
		var origin := CANONICAL.snapshot_sha256([id, command["command_id"]])
		stack["origin_receipt_id"] = "journey:" + origin["digest"]
		balances[command["command_id"]] = balance
	if (
		not integer(character.get("silver")) or character["silver"] != balance
		or not integer(character.get("inventory_revision"))
		or character["inventory_revision"] != int(creation["inventory_revision_after"]) + commands.size()
		or not character.get("item_stacks") is Dictionary
	):
		return {"error": "按当前价格核算的余额或背包修订与旧档不一致。"}
	# The old writer mixed integer and floating-point tokens for whole counts.
	var saved := CANONICAL.snapshot_sha256(character["item_stacks"])
	var replayed := CANONICAL.snapshot_sha256(stacks)
	if not saved["ok"] or not replayed["ok"] or saved["digest"] != replayed["digest"]:
		return {"error": "购买后的物品堆与旧档不一致。"}
	return {"count": commands.size(), "opening": opening, "balance": balance, "balances": balances}
