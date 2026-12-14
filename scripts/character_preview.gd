extends VBoxContainer

signal applied(summary: String)

const CATALOG := preload("res://scripts/character_template_catalog.gd")
const IDENTITY := preload("res://scripts/character_identity_validator.gd")

var _catalog: Dictionary
var _choices: Dictionary = {}
var _name_input: LineEdit
var _details: Label
var _feedback: Label
var _form: GridContainer
var _quest_text: String
var selection: Dictionary = {}


func configure() -> Dictionary:
	_catalog = CATALOG.preview_catalog()
	if not _catalog["ok"]:
		return _catalog
	add_theme_constant_override("separation", 12)
	_form = GridContainer.new()
	_form.columns = 4
	_form.add_theme_constant_override("h_separation", 12)
	_form.add_theme_constant_override("v_separation", 10)
	add_child(_form)
	_name_input = LineEdit.new()
	_name_input.placeholder_text = "2～12 个字符"
	_add_field("姓名", _name_input)
	var class_names := {}
	for id: String in IDENTITY.CLASS_IDS:
		class_names[id] = _catalog["classes"][id]["name"]
	_add_options("职业", "class_id", class_names)
	_add_options("体型", "body_type", {"male": "男", "female": "女"})
	_add_options("肤色", "skin_tone_id", _catalog["options"]["skin_tones"])
	_add_options("发型", "hairstyle_id", _catalog["options"]["hairstyles"])
	_add_options("衣色", "outfit_palette_id", _catalog["options"]["outfit_palettes"])
	add_child(HSeparator.new())
	_details = Label.new()
	_details.add_theme_constant_override("line_spacing", 6)
	add_child(_details)
	_feedback = Label.new()
	_feedback.add_theme_color_override("font_color", Color("#ecc698"))
	add_child(_feedback)
	var apply := Button.new()
	apply.name = "ApplyPreview"
	apply.text = "应用本次预览"
	apply.custom_minimum_size.y = 44
	apply.pressed.connect(_apply)
	add_child(apply)
	_refresh()
	return {"ok": true}


func select_identity(identity: Dictionary) -> void:
	_name_input.text = identity["name"]
	for field: String in _choices:
		var value: String = identity["class_id"] if field == "class_id" else identity["appearance"][field]
		var option: OptionButton = _choices[field]
		for index: int in option.item_count:
			if option.get_item_metadata(index) == value:
				option.select(index)
				break
	_refresh()
	_apply()


func _add_field(caption: String, control: Control) -> void:
	var label := Label.new()
	label.text = caption
	_form.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.custom_minimum_size = Vector2(175, 40)
	_form.add_child(control)


func _add_options(caption: String, field: String, labels: Dictionary) -> void:
	var option := OptionButton.new()
	for id: String in labels:
		option.add_item(labels[id])
		option.set_item_metadata(option.item_count - 1, id)
	option.item_selected.connect(_refresh)
	_choices[field] = option
	_add_field(caption, option)


func _value(field: String) -> String:
	var option: OptionButton = _choices[field]
	return option.get_item_metadata(option.selected)


func _refresh(_index: int = 0) -> void:
	var entry: Dictionary = _catalog["classes"][_value("class_id")]
	var base: Dictionary = entry["base"]
	_details.text = "基础属性    气血 %d    内力 %d    攻击 %d    防御 %d\n%s\n%s" % [
		base["max_hp"], base["max_mana"], base["attack"], base["defense"],
		_gear(entry["template"]), _skills(entry["template"]),
	]
	_feedback.text = "仅预览数据，场景模型保持不变，返回档案后清除。"


func _apply() -> void:
	var normalized: Dictionary = IDENTITY.UNICODE_NORMALIZER.normalize_character_name(_name_input.text)
	if not normalized["ok"]:
		_feedback.text = "姓名须为 2～12 个字符，不能含控制字符。"
		return
	var class_id := _value("class_id")
	var appearance := {}
	for field: String in ["body_type", "skin_tone_id", "hairstyle_id", "outfit_palette_id"]:
		appearance[field] = _value(field)
	if not IDENTITY.validate_appearance(class_id, appearance)["ok"]:
		_feedback.text = "所选职业不支持当前体型，请调整体型后再预览。"
		return
	_name_input.text = normalized["character_name"]
	selection = {"name": _name_input.text, "class_id": class_id, "appearance": appearance}
	applied.emit("%s · %s" % [selection["name"], _catalog["classes"][class_id]["name"]])


func panel_text(action: String) -> String:
	if action == "quests":
		if _quest_text.is_empty():
			_quest_text = _initial_quests()
		return _quest_text
	var entry: Dictionary = _catalog["classes"][selection["class_id"]]
	var template: Dictionary = entry["template"]
	if action == "skills":
		var skills := PackedStringArray()
		for learned: Dictionary in template["learned_active_phases"]:
			var ability: Dictionary = _catalog["abilities"][learned["ability_id"]]
			var phase: Dictionary = ability["adopted_phases"][0]
			skills.append("[color=#ecc698]%s（%d 阶）[/color]\n消耗内力 %d    距离 %.1f 米    冷却 %.1f 秒" % [
				ability["name"], learned["phase"], phase["mana_cost"],
				phase["range_mm"] / 1000.0, float(phase["cooldown_steps"]) / Engine.physics_ticks_per_second,
			])
		return "\n\n".join(skills)
	var lines := PackedStringArray([_gear(template), "初始银两    %d" % template["silver"]])
	for grant: Dictionary in template["bag_grants"]:
		lines.append("%s    × %d" % [_catalog["items"][grant["item_id"]]["name"], grant["quantity"]])
	return "\n\n".join(lines)


func _initial_quests() -> String:
	var quests: Array = _catalog["quests"]
	var titles := ["杂役与残剑", "挥剑有所得", "自己的修行路", "云溪谷", "寒石古道"]
	var lines := PackedStringArray()
	for index: int in range(quests.size()):
		var quest: Variant = quests[index]
		var id: String = quest["quest_id"]
		if index == 0:
			lines.append("[color=#ecc698]%s  %s    进行中 · 第 1 步[/color]\n前往工棚向曹斌报到，随后到工具架取剑、去东侧山涧认主。" % [id, titles[index]])
			continue
		var previous: String = quests[index - 1]["quest_id"]
		var rewards := PackedStringArray()
		for key: String in ["reward_xp", "reward_silver", "reward_hp_potions"]:
			if quest[key] > 0:
				var units := {"reward_xp": "经验", "reward_silver": "两", "reward_hp_potions": "份金创药（小）"}
				rewards.append("%d %s" % [quest[key], units[key]])
		lines.append("%s  %s    交付 %s 后开放\n%s" % [id, titles[index], previous, "    ".join(rewards)])
	return "\n\n".join(lines)


func _gear(template: Dictionary) -> String:
	var names := PackedStringArray()
	for grant: Dictionary in template["equipped_grants"]:
		names.append(_catalog["items"][grant["item_id"]]["name"])
	return "初始装备    " + "、".join(names)


func _skills(template: Dictionary) -> String:
	var names := PackedStringArray()
	for ability: Dictionary in template["learned_active_phases"]:
		names.append("%s（%d 阶）" % [_catalog["abilities"][ability["ability_id"]]["name"], ability["phase"]])
	return "初始武学    " + "、".join(names)
