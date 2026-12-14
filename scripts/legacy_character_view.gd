extends RefCounted

const CATALOG := preload("res://scripts/character_template_catalog.gd")
const LOG := preload("res://scripts/legacy_journey.gd")
const TITLES := {
	"character": "角色", "inventory": "背包", "skills": "普通主动武学",
	"quests": "主线任务", "history": "历程记录",
}
const STORY := {
	"report": "Q001 · 向曹斌报到", "take_sword": "Q001 · 到工具架取剑",
	"bind_sword": "Q001 · 前往山涧认主", "gathering": "Q002 · 收集玲珑竹",
	"challenge": "Q003 · 挑战竹兽", "return_to_outpost": "Q003 · 向曹斌复命",
}
const JOURNEY := {
	"valley_hunt": "Q004 · 云溪谷狩猎", "valley_boss": "Q004 · 挑战云溪谷首领",
	"valley_report": "Q004 · 向曹斌复命", "north_hunt": "Q005 · 寒石古道狩猎",
	"north_boss": "Q005 · 挑战寒石古道首领", "north_report": "Q005 · 向曹斌复命",
	"completed": "Q001～Q005 已全部交付",
}


# Read saved values only. The current catalog supplies display names, never quantities or progress.
static func panels(character: Dictionary, creation: Dictionary) -> Dictionary:
	var catalog := CATALOG.preview_catalog()
	if not catalog["ok"]:
		return catalog
	var maps := CATALOG.CONFIG_LOADER.read_object(CATALOG.MAP_NAMES_PATH, CATALOG.validate_map_names)
	if not maps["ok"]:
		return maps
	var error := LOG.inspect(character)
	var summary := _character(character, catalog, maps["data"])
	if not error.is_empty():
		summary += "\n\n" + error
	return {
		"ok": true,
		"character": summary,
		"inventory": _inventory(character, catalog["items"]),
		"skills": _skills(character.get("skills"), catalog["abilities"]),
		"quests": _quests(character.get("quests")),
		"history": error if not error.is_empty() else _history(character, creation, catalog["items"], maps["data"]),
	}


static func _character(character: Dictionary, catalog: Dictionary, maps: Dictionary) -> String:
	var identity: Dictionary = character["identity"]
	var appearance: Dictionary = identity["appearance"]
	var options: Dictionary = catalog["options"]
	var lines := PackedStringArray([
		"%s    ·    %s" % [identity["name"], catalog["classes"][identity["class_id"]]["name"]],
		"%s    %s    %s    %s" % [
			"男" if appearance["body_type"] == "male" else "女",
			options["skin_tones"][appearance["skin_tone_id"]],
			options["hairstyles"][appearance["hairstyle_id"]],
			options["outfit_palettes"][appearance["outfit_palette_id"]],
		],
	])
	var progress: Variant = character.get("progress")
	for key: String in ["hp", "mana", "stamina", "total_xp", "completed_rank"]:
		if not progress is Dictionary or not LOG.integer(progress.get(key)):
			return "\n\n".join(lines) + "\n\n旧档角色属性无效。"
	lines.append("气血 %d    内力 %d    体力 %d" % [progress["hp"], progress["mana"], progress["stamina"]])
	lines.append("累计经验 %d    已完成转职 %d 次" % [progress["total_xp"], progress["completed_rank"]])
	var location: Variant = character.get("location")
	if location is Dictionary and location.get("map_id") is String and maps.has(location["map_id"]):
		lines.append("存档地点    " + maps[location["map_id"]])
	else:
		lines.append("无法识别存档地点。")
	lines.append("历程记录    %d 条" % character["local_journey"]["events"].size())
	return "\n\n".join(lines)


static func _inventory(character: Dictionary, items: Dictionary) -> String:
	var active: Variant = character.get("active_loadout_id")
	var equipped: Variant = character.get("loadouts")
	var instances: Variant = character.get("equipment_instances")
	var bag: Variant = character.get("inventory")
	var stacks: Variant = character.get("item_stacks")
	if (
		not LOG.integer(character.get("silver")) or not active is String
		or not equipped is Dictionary or not equipped.get(active) is Dictionary or not instances is Dictionary
		or not bag is Dictionary or not bag.get("slots") is Array or not stacks is Dictionary
	):
		return "旧档背包或装备数据不完整。"
	var lines := PackedStringArray(["随身银两    %d" % character["silver"]])
	var names := PackedStringArray()
	for slot: String in equipped[active]:
		var id: Variant = equipped[active][slot]
		if id == null:
			continue
		if not id is String or not instances.get(id) is Dictionary:
			return "旧档装备实例引用无效。"
		var instance: Dictionary = instances[id]
		if (
			not is_same(instance.get("instance_id"), id)
			or not is_same(instance.get("owner_character_id"), character["identity"]["character_id"])
			or not instance.get("item_id") is String or not items.has(instance["item_id"])
		):
			return "旧档装备归属或物品编号无法识别。"
		names.append(items[instance["item_id"]]["name"])
	lines.append("当前装备    " + ("无" if names.is_empty() else "、".join(names)))
	var seen := {}
	for slot: Variant in bag["slots"]:
		if not slot is Dictionary or not is_same(slot.get("kind"), "stack") or not slot.get("target_id") is String:
			return "旧档背包格类型无法识别。"
		var id: String = slot["target_id"]
		var stack: Variant = stacks.get(id)
		if (
			seen.has(id) or not stack is Dictionary or not is_same(stack.get("stack_id"), id)
			or not stack.get("item_id") is String or not items.has(stack["item_id"])
			or not LOG.integer(stack.get("quantity"), 1)
		):
			return "旧档背包物品引用或数量无效。"
		seen[id] = true
		lines.append("%s    × %d" % [items[stack["item_id"]]["name"], stack["quantity"]])
	return "\n\n".join(lines)


static func _skills(skills: Variant, abilities: Dictionary) -> String:
	if not skills is Dictionary or not skills.get("ordinary_active") is Dictionary:
		return "旧档普通主动武学记录不完整。"
	var lines := PackedStringArray()
	for id: String in skills["ordinary_active"]:
		var entry: Variant = skills["ordinary_active"][id]
		if not entry is Dictionary or not LOG.integer(entry.get("phase"), 1) or not abilities.has(id):
			return "旧档武学或阶段无法识别。"
		lines.append("%s    %d 阶" % [abilities[id]["name"], entry["phase"]])
	return "尚未习得普通主动武学。" if lines.is_empty() else "\n\n".join(lines)


static func _quests(quests: Variant) -> String:
	if not quests is Dictionary or not quests.get("retained_story_adventure") is Dictionary:
		return "旧档缺少主线记录。"
	var story: Dictionary = quests["retained_story_adventure"]
	var stage: Variant = story.get("story_stage")
	if stage is String and STORY.has(stage):
		return STORY[stage]
	var journey: Variant = story.get("journey")
	if (
		not is_same(stage, "completed") or not journey is Dictionary
		or not journey.get("stage") is String or not JOURNEY.has(journey["stage"])
		or not journey.get("kills") is Array or journey["kills"].size() != 2
		or not LOG.integer(journey["kills"][0]) or not LOG.integer(journey["kills"][1])
	):
		return "旧档主线阶段或狩猎计数无效。"
	return JOURNEY[journey["stage"]] + "\n\n累计击败    野猪 %d    霜狼 %d" % journey["kills"]


static func _history(character: Dictionary, creation: Dictionary, items: Dictionary, maps: Dictionary) -> String:
	var events: Array = character["local_journey"]["events"]
	if events.is_empty():
		return "暂无历程记录。"
	var ledger := LOG.purchases(character, creation, items)
	var lines := PackedStringArray(["末次角色快照与记录一致。中间快照尚未核验。"])
	if ledger.has("error"):
		lines.append(ledger["error"])
	elif ledger["count"] > 0:
		lines.append("按当前价格核对 %d 笔购买，收支和物品堆一致。" % ledger["count"])
		lines.append("起始 %d 两    支出 %d 两    结余 %d 两" % [
			ledger["opening"], ledger["opening"] - ledger["balance"], ledger["balance"],
		])
	lines.append("")
	for index: int in range(events.size() - 1, -1, -1):
		var command: Dictionary = events[index]["command"]
		var args: Dictionary = command["args"]
		var text: String
		match command["action"]:
			"town_buy":
				if not args.get("item_id") is String or not items.has(args["item_id"]):
					return "第 %d 条历程的购买物品无法识别。" % (index + 1)
				text = "购买 · " + items[args["item_id"]]["name"]
				if ledger.has("balances"):
					text += "    余 %d 两" % ledger["balances"][command["command_id"]]
			"map_travel":
				if not args.get("map_id") is String or not maps.has(args["map_id"]):
					return "第 %d 条历程的目的地无法识别。" % (index + 1)
				text = "前往 · " + maps[args["map_id"]]
			"field_accept":
				text = "接取野外任务"
			"field_enemy_strike":
				text = "遭到野外敌人攻击"
			"respawn":
				text = "复活"
			_:
				text = "未识别的操作 · " + command["action"]
		lines.append("%02d    %s" % [index + 1, text])
	return "\n".join(lines)
