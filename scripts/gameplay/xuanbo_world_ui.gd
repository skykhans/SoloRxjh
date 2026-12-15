class_name XuanboWorldUI
extends CanvasLayer

signal panel_action_requested(action_id: String)
signal save_requested
signal settings_requested
signal exit_requested
signal qigong_allocate_requested(qigong_id: String)
signal qigong_training_requested(action: String, id: String, quote: Dictionary)
signal item_use_requested(item_id: String)
signal item_equip_requested(inventory_index: int)
signal item_discard_requested(inventory_index: int)
signal quest_accept_requested
signal quest_turn_in_requested
signal shop_buy_requested(item_id: String)
signal shop_sell_requested(inventory_index: int)
signal enhance_requested(slot: String)
signal enhance_with_charm_requested(slot: String)
signal socket_gem_requested(slot: String, stone_id: String)
signal unsocket_gems_requested(slot: String)
signal return_to_town_requested
signal advance_rank_requested
signal advance_rank_2_requested(route: String)
signal advance_rank_3_requested
signal advance_rank_4_requested
signal advance_higher_rank_requested
signal promote_weapon_true_requested
signal seal_enhance_requested
signal apply_enhance_requested
signal warehouse_deposit_silver_requested(amount: int)
signal warehouse_withdraw_silver_requested(amount: int)
signal warehouse_deposit_item_requested(inventory_index: int)
signal warehouse_withdraw_item_requested(warehouse_index: int)
signal train_skill_requested(id: String, phase: int)
signal ascension_exchange_requested(action: String, quantity: int, id: String)
signal ascension_reset_requested(quote: Dictionary)
signal assign_skill_requested(slot: int, skill_id: String)
signal hotbar_action_requested(action_id: String)
signal bounty_accept_requested
signal bounty_turn_in_requested
signal qianzhu_accept_requested
signal qianzhu_turn_in_requested
signal liuzheng_accept_requested
signal liuzheng_turn_in_requested
signal map_travel_requested(target_map_id: String)
signal sect_join_requested(sect_name: String)
signal daily_practice_accept_requested
signal daily_practice_turn_in_requested
signal sect_redeem_requested(item_id: String)
signal craft_recipe_requested(recipe_id: String)
signal pet_unlock_requested
signal pet_toggle_requested
signal pet_ride_requested
signal achievement_claim_requested(ach_id: String)
signal chat_message_submitted(channel: String, text: String)
signal customization_apply_requested(draft: Dictionary)
signal customization_clear_overrides_requested
signal customization_import_requested(preset: Dictionary)
signal lan_host_requested(room_name: String, port: int, password: String)
signal lan_join_requested(host_ip: String, port: int, password: String)
signal lan_leave_requested
signal party_create_requested
signal party_invite_requested(member_info: Dictionary)
signal party_leave_requested

const TradeSession := preload("res://scripts/gameplay/player_trade_session.gd")
var trade_session: TradeSession
signal element_stone_requested(slot: String, element_type: String)
signal awakening_requested(slot: String, deity: String)
signal qiyu_jade_requested(slot: String, attr_type: String)
signal evolve_equipment_requested(slot: String)
signal orb_equip_requested(orb_index: int, orb_id: String)
signal orb_decompose_requested(orb_index: int)
signal tianchi_elixir_requested
signal repurchase_requested(rep_index: int)
signal pouch_deposit_requested(inv_index: int)
signal pouch_withdraw_requested(pouch_index: int)
signal tuling_save_requested
signal tuling_teleport_requested(slot_index: int)
signal tuling_remove_requested(slot_index: int)

const UI := preload("res://scripts/dusk_theme.gd")
const PORTRAIT := preload("res://scripts/character_portrait.gd")
const MARTIAL_CATALOG := preload("res://scripts/gameplay/martial_catalog.gd")
const CONFIG_LOADER := preload("res://scripts/config_loader.gd")
const COLOR_TEXT := UI.TEXT
const COLOR_MUTED := UI.MUTED
const COLOR_ACCENT := UI.GOLD
const COLOR_HEALTH := Color("#cf755e")
const COLOR_MANA := Color("#5b8fc7")
const COLOR_XP := Color("#d9b45b")
const COLOR_PANEL := UI.PANEL

var _theme: Theme
var _player_name_label: Label
var _hp_bar: ProgressBar
var _hp_label: Label
var _mp_bar: ProgressBar
var _mp_label: Label
var _xp_bar: ProgressBar
var _xp_label: Label
var _silver_label: Label
var _zone_label: Label
var _target_panel: PanelContainer
var _target_name_label: Label
var _target_bar: ProgressBar
var _quest_tracker_label: Label
var _skill_slot_label: Button
var _skill_2_slot_label: Button
var _skill_3_slot_label: Button
var _skill_4_slot_label: Button
var _potion_hp_label: Button
var _potion_mp_label: Button
var _toast_label: Label
var _toast_timer: float = 0.0
var _log_label: RichTextLabel
var _log_lines: Array[String] = []
var _chat_channel: OptionButton
var _chat_input: LineEdit

var _panel: PanelContainer
var _panel_title: Label
var _panel_scroll: ScrollContainer
var _panel_body: VBoxContainer
var _current_panel_id: String = ""


func _ready() -> void:
	_theme = UI.make(15)
	_build_hud()
	_build_modal_panel()


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		if _toast_timer == 0.0 and _toast_label != null:
			_toast_label.visible = false


func is_panel_open() -> bool:
	return _panel != null and _panel.visible


func close_panel() -> void:
	if _panel != null:
		_panel.visible = false
	_current_panel_id = ""


func get_current_panel_id() -> String:
	return _current_panel_id if is_panel_open() else ""


func show_toast(message: String, duration: float = 2.6) -> void:
	if _toast_label == null:
		return
	_toast_label.text = message
	_toast_label.visible = true
	_toast_timer = duration


func add_log(message: String) -> void:
	_log_lines.append(message)
	if _log_lines.size() > 6:
		_log_lines.remove_at(0)
	if _log_label != null:
		_log_label.text = "\n".join(_log_lines)


func update_hud(
	pc: PlayableCharacter,
	zone_text: String,
	skill_cd: float,
	target_info: Dictionary,
	skill_2_cd: float = 0.0,
	skill_3_cd: float = 0.0,
	skill_4_cd: float = 0.0
) -> void:
	var eff := pc.effective_stats()
	var route_cn := "正派" if pc.route == "lawful" else ("邪派" if pc.route == "evil" else "")
	var rank_tag := "一转·" if pc.rank == 1 else ("%s二转·" % route_cn if pc.rank == 2 else ("%s三转·" % route_cn if pc.rank == 3 else ("%s%d转·" % [route_cn, pc.rank] if pc.rank >= 4 else "")))
	var next_name := "%s · %s%s Lv.%d" % [
		pc.identity.get("name", "剑客"),
		rank_tag,
		pc.class_name_cn,
		pc.level,
	]
	if _player_name_label.text != next_name:
		_player_name_label.text = next_name
	_hp_bar.max_value = eff["max_hp"]
	_hp_bar.value = pc.hp
	var next_hp := "生命 %d / %d" % [pc.hp, eff["max_hp"]]
	if _hp_label.text != next_hp:
		_hp_label.text = next_hp
	_mp_bar.max_value = eff["max_mp"]
	_mp_bar.value = pc.mp
	var next_mp := "内力 %d / %d" % [pc.mp, eff["max_mp"]]
	if _mp_label.text != next_mp:
		_mp_label.text = next_mp
	_xp_bar.max_value = pc.xp_to_next
	var capped := pc.level == PlayableCharacter.AWARDS.MAX_LEVEL
	_xp_bar.value = pc.xp_to_next if capped else pc.xp
	var next_xp := "已满级" if capped else "经验 %d / %d" % [pc.xp, pc.xp_to_next]
	if _xp_label.text != next_xp:
		_xp_label.text = next_xp
	var qg_hint := "  |  气功点 %d" % pc.qigong_points if pc.qigong_points > 0 else ""
	var next_silver := "银两 %d%s" % [pc.silver, qg_hint]
	if _silver_label.text != next_silver:
		_silver_label.text = next_silver
	if _zone_label.text != zone_text:
		_zone_label.text = zone_text

	var q_status: String = str(pc.quest.get("status", "not_started"))
	if q_status == "not_started":
		_quest_tracker_label.text = "任务：与曹彬对话接取 [泫勃除妖]"
	elif q_status == "in_progress":
		_quest_tracker_label.text = "任务：泫勃除妖 (%d / %d)" % [
			int(pc.quest.get("kills", 0)),
			int(pc.quest.get("target_kills", 3)),
		]
	elif q_status == "completed":
		_quest_tracker_label.text = "任务：泫勃除妖 (已完成，回报曹彬)"
	elif pc.rank >= 1:
		var b_status: String = str(pc.bounty_quest.get("status", "not_started"))
		if b_status == "in_progress":
			_quest_tracker_label.text = "悬赏：击败山狼头领 (%d / 1)" % int(pc.bounty_quest.get("kills", 0))
		elif b_status == "completed":
			_quest_tracker_label.text = "悬赏：山狼悬赏 (已完成，回报曹彬)"
		else:
			_quest_tracker_label.text = "悬赏：可在曹彬处接取 [山狼悬赏]"
	else:
		_quest_tracker_label.text = "任务：泫勃除妖 (已领奖，可一转)"

	var hp_qty := pc.get_item_quantity("consumable_hp_small")
	var mp_qty := pc.get_item_quantity("consumable_mana_ginseng")
	_potion_hp_label.text = "1 金创药(%d)" % hp_qty
	_potion_mp_label.text = "2 人参(%d)" % mp_qty
	if skill_cd > 0.05:
		_skill_slot_label.text = "Q %s (%.1fs)" % [pc.skill.get("name", "武功"), skill_cd]
	else:
		_skill_slot_label.text = "Q %s" % pc.skill.get("name", "武功")
	if pc.skill_2.is_empty():
		_skill_2_slot_label.text = "R 未解锁(一转)"
	elif skill_2_cd > 0.05:
		_skill_2_slot_label.text = "R %s (%.1fs)" % [pc.skill_2.get("name", "二式"), skill_2_cd]
	else:
		_skill_2_slot_label.text = "R %s" % pc.skill_2.get("name", "二式")
	if pc.skill_3.is_empty():
		_skill_3_slot_label.text = "G 未解锁(二转)"
	elif skill_3_cd > 0.05:
		_skill_3_slot_label.text = "G %s (%.1fs)" % [pc.skill_3.get("name", "三式"), skill_3_cd]
	else:
		_skill_3_slot_label.text = "G %s" % pc.skill_3.get("name", "三式")
	if pc.skill_4.is_empty():
		_skill_4_slot_label.text = "V 未解锁(三转)"
	elif skill_4_cd > 0.05:
		_skill_4_slot_label.text = "V %s (%.1fs)" % [pc.skill_4.get("name", "四式"), skill_4_cd]
	else:
		_skill_4_slot_label.text = "V %s" % pc.skill_4.get("name", "四式")

	if target_info.is_empty():
		_target_panel.visible = false
	else:
		_target_panel.visible = true
		_target_name_label.text = "%s  (%d / %d)" % [
			target_info.get("name", "目标"),
			int(target_info.get("hp", 0)),
			int(target_info.get("max_hp", 1)),
		]
		_target_bar.max_value = int(target_info.get("max_hp", 1))
		_target_bar.value = int(target_info.get("hp", 0))


func open_panel(panel_id: String, pc: PlayableCharacter) -> void:
	if trade_session != null and trade_session.busy() and panel_id != "lan":
		show_toast("请先完成或取消玩家交易。")
		return
	if is_panel_open() and _current_panel_id == panel_id:
		close_panel()
		return
	_current_panel_id = panel_id
	_clear_panel_body()
	match panel_id:
		"character":
			_render_character_panel(pc)
		"qigong", "qigong_vendor":
			_render_qigong(pc, panel_id == "qigong_vendor")
		"qigong_reset":
			_render_qigong_reset(pc)
		"ginseng_vendor":
			_panel_title.text = "平十指 · 长白山参"
			_panel_body.add_child(_make_label("背包持有 %d 支。每次洗点消耗 1 支，已读秘籍保留。" % pc.get_item_quantity(pc.GINSENG), 14, COLOR_TEXT))
			var buy := _make_button("购买长白山参 · 10 万两", qigong_training_requested.emit.bind("ginseng", "", {}))
			buy.disabled = pc.silver < pc.GINSENG_PRICE
			_panel_body.add_child(buy)
			_panel_body.add_child(_make_button("洗点预览", open_panel.bind("qigong_reset", pc)))
		"inventory":
			_render_inventory_panel(pc)
		"skills":
			_render_skills_panel(pc)
		"ordinary", "ascension", "manual_vendor":
			_render_martial_catalog(pc, panel_id != "ordinary", panel_id == "manual_vendor")
		"reset_vendor":
			_render_reset_vendor(pc)
		"ascension_reset":
			_render_ascension_reset(pc)
		"quests":
			_render_quests_panel(pc)
		"npc_quest":
			_render_npc_quest_panel(pc)
		"npc_qianzhu":
			_render_npc_qianzhu_panel(pc)
		"npc_liuzheng":
			_render_npc_liuzheng_panel(pc)
		"shop":
			_render_shop_panel(pc)
		"blacksmith":
			_render_blacksmith_panel(pc)
		"map":
			_render_map_panel(pc)
		"warehouse":
			_render_warehouse_panel(pc)
		"sect":
			_render_sect_panel(pc)
		"codex":
			_render_codex_panel(pc)
		"config_center":
			_render_config_center_panel(pc)
		"lan":
			_render_lan_panel(pc)
		_:
			close_panel()
			return
	_panel.visible = true


func refresh_open_panel(pc: PlayableCharacter) -> void:
	if not is_panel_open():
		return
	var panel_id := _current_panel_id
	_current_panel_id = ""
	open_panel(panel_id, pc)


func _build_hud() -> void:
	var root_ctrl := Control.new()
	root_ctrl.name = "UIRoot"
	root_ctrl.theme = _theme
	root_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root_ctrl)

	# Top-left Player Vitals
	var status_panel := _make_panel(Vector2(20, 18), Vector2(300, 148))
	status_panel.name = "PlayerStatusPanel"
	root_ctrl.add_child(status_panel)
	var status_box := VBoxContainer.new()
	status_box.add_theme_constant_override("separation", 4)
	status_panel.add_child(status_box)
	_player_name_label = _make_label("剑客 Lv.1", 17, COLOR_TEXT)
	status_box.add_child(_player_name_label)
	var hp_pair := _make_bar(COLOR_HEALTH)
	_hp_bar = hp_pair[0]
	_hp_label = hp_pair[1]
	status_box.add_child(_hp_label)
	status_box.add_child(_hp_bar)
	var mp_pair := _make_bar(COLOR_MANA)
	_mp_bar = mp_pair[0]
	_mp_label = mp_pair[1]
	status_box.add_child(_mp_label)
	status_box.add_child(_mp_bar)
	var xp_pair := _make_bar(COLOR_XP)
	_xp_bar = xp_pair[0]
	_xp_label = xp_pair[1]
	status_box.add_child(_xp_label)
	status_box.add_child(_xp_bar)
	_silver_label = _make_label("银两 2000", 14, COLOR_ACCENT)
	status_box.add_child(_silver_label)

	# Top-center Zone + Target
	var top_center := VBoxContainer.new()
	top_center.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top_center.position = Vector2(-160, 16)
	top_center.custom_minimum_size = Vector2(320, 0)
	top_center.add_theme_constant_override("separation", 6)
	top_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(top_center)
	_zone_label = _make_label("泫勃派 · 城区安全区", 20, COLOR_TEXT)
	_zone_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zone_label.add_theme_color_override("font_outline_color", COLOR_PANEL)
	_zone_label.add_theme_constant_override("outline_size", 6)
	top_center.add_child(_zone_label)

	_target_panel = _make_panel(Vector2.ZERO, Vector2(320, 56))
	_target_panel.visible = false
	top_center.add_child(_target_panel)
	var target_box := VBoxContainer.new()
	target_box.add_theme_constant_override("separation", 4)
	_target_panel.add_child(target_box)
	_target_name_label = _make_label("目标", 15, COLOR_TEXT)
	target_box.add_child(_target_name_label)
	var t_pair := _make_bar(COLOR_HEALTH)
	_target_bar = t_pair[0]
	(t_pair[1] as Label).free()
	target_box.add_child(_target_bar)

	# Top-right Quest Tracker & System Actions
	var top_right := _make_panel(Vector2(-320, 18), Vector2(300, 96))
	top_right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_right.position = Vector2(-320, 18)
	root_ctrl.add_child(top_right)
	var right_box := VBoxContainer.new()
	right_box.add_theme_constant_override("separation", 6)
	top_right.add_child(right_box)
	_quest_tracker_label = _make_label("任务追踪", 14, COLOR_ACCENT)
	_quest_tracker_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_box.add_child(_quest_tracker_label)
	var sys_row := HBoxContainer.new()
	sys_row.add_theme_constant_override("separation", 6)
	right_box.add_child(sys_row)
	var save_btn := _make_button("保存", func(): save_requested.emit())
	save_btn.name = "SaveProgressButton"
	sys_row.add_child(save_btn)
	sys_row.add_child(_make_button("江湖录", func(): panel_action_requested.emit("codex")))
	sys_row.add_child(_make_button("设置", func(): settings_requested.emit()))
	sys_row.add_child(_make_button("返回", func(): exit_requested.emit()))

	# Bottom-left Log + Chat Input
	var log_panel := _make_panel(Vector2(20, -196), Vector2(304, 178))
	log_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	log_panel.position = Vector2(20, -196)
	root_ctrl.add_child(log_panel)
	var log_vbox := VBoxContainer.new()
	log_vbox.add_theme_constant_override("separation", 6)
	log_panel.add_child(log_vbox)
	_log_label = RichTextLabel.new()
	_log_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_label.bbcode_enabled = false
	_log_label.scroll_following = true
	_log_label.add_theme_color_override("default_color", COLOR_MUTED)
	_log_label.add_theme_font_size_override("normal_font_size", 13)
	log_vbox.add_child(_log_label)
	var chat_row := HBoxContainer.new()
	chat_row.add_theme_constant_override("separation", 4)
	log_vbox.add_child(chat_row)
	_chat_channel = OptionButton.new()
	_chat_channel.add_item("世界")
	_chat_channel.add_item("队伍")
	_chat_channel.add_item("门派")
	_chat_channel.custom_minimum_size = Vector2(62, 28)
	chat_row.add_child(_chat_channel)
	_chat_input = LineEdit.new()
	_chat_input.name = "ChatInput"
	_chat_input.placeholder_text = "Enter 聊天..."
	_chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_input.max_length = 80
	_chat_input.text_submitted.connect(_on_chat_submitted)
	chat_row.add_child(_chat_input)
	var send_btn := _make_button("发送", func(): _on_chat_submitted(_chat_input.text))
	send_btn.custom_minimum_size = Vector2(52, 28)
	chat_row.add_child(send_btn)

	# Bottom-center Hotbar + Quick Menus
	var bottom_box := VBoxContainer.new()
	bottom_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom_box.position = Vector2(-335, -106)
	bottom_box.custom_minimum_size = Vector2(670, 92)
	bottom_box.add_theme_constant_override("separation", 6)
	root_ctrl.add_child(bottom_box)

	var menu_row := HBoxContainer.new()
	menu_row.alignment = BoxContainer.ALIGNMENT_CENTER
	menu_row.add_theme_constant_override("separation", 6)
	bottom_box.add_child(menu_row)
	for entry in [
		["C 角色", "character"],
		["B 背包", "inventory"],
		["K 武学", "skills"],
		["T 任务", "quests"],
		["M 地图", "map"],
		["补给商", "shop"],
		["铁匠铺", "blacksmith"],
		["仓库", "warehouse"],
		["门派", "sect"],
		["F8 配参", "config_center"],
		["联机交易", "lan"],
	]:
		menu_row.add_child(_make_button(entry[0], func(): panel_action_requested.emit(entry[1])))

	var hotbar := _make_panel(Vector2.ZERO, Vector2(620, 46))
	bottom_box.add_child(hotbar)
	var hotbar_row := HBoxContainer.new()
	hotbar_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hotbar_row.add_theme_constant_override("separation", 6)
	hotbar.add_child(hotbar_row)
	_potion_hp_label = _make_button("1 金创药(5)", func(): hotbar_action_requested.emit("hp_potion"))
	_potion_mp_label = _make_button("2 人参(5)", func(): hotbar_action_requested.emit("mp_potion"))
	_skill_slot_label = _make_button("Q 清风剑法", func(): hotbar_action_requested.emit("skill_1"))
	_skill_2_slot_label = _make_button("R 未解锁", func(): hotbar_action_requested.emit("skill_2"))
	_skill_3_slot_label = _make_button("G 未解锁", func(): hotbar_action_requested.emit("skill_3"))
	_skill_4_slot_label = _make_button("V 未解锁", func(): hotbar_action_requested.emit("skill_4"))
	hotbar_row.add_child(_potion_hp_label)
	hotbar_row.add_child(_potion_mp_label)
	hotbar_row.add_child(_skill_slot_label)
	hotbar_row.add_child(_skill_2_slot_label)
	hotbar_row.add_child(_skill_3_slot_label)
	hotbar_row.add_child(_skill_4_slot_label)
	hotbar_row.add_child(_make_button("J 普攻", func(): hotbar_action_requested.emit("normal_attack")))
	hotbar_row.add_child(_make_button("F 交互", func(): hotbar_action_requested.emit("interact")))
	hotbar_row.add_child(_make_button("Space 闪避", func(): hotbar_action_requested.emit("dodge")))

	# Toast Banner
	_toast_label = _make_label("", 18, COLOR_ACCENT)
	_toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_label.position = Vector2(-240, 128)
	_toast_label.custom_minimum_size = Vector2(480, 32)
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.visible = false
	root_ctrl.add_child(_toast_label)


func _build_modal_panel() -> void:
	_panel = _make_panel(Vector2.ZERO, Vector2(560, 440))
	_panel.name = "WorldModalPanel"
	_panel.theme = _theme
	_panel.size = Vector2(560, 440)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	_panel.visible = false
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_panel.add_child(vbox)

	var header := HBoxContainer.new()
	vbox.add_child(header)
	_panel_title = _make_label("面板", 20, COLOR_TEXT)
	_panel_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_panel_title)
	header.add_child(_make_button("关闭", close_panel))

	_panel_scroll = ScrollContainer.new()
	_panel_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_panel_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(_panel_scroll)

	_panel_body = VBoxContainer.new()
	_panel_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel_body.add_theme_constant_override("separation", 8)
	_panel_scroll.add_child(_panel_body)


func _clear_panel_body() -> void:
	for child: Node in _panel_body.get_children():
		child.queue_free()


func _render_character_panel(pc: PlayableCharacter) -> void:
	_panel_title.text = "角色属性与气功"
	var eff := pc.effective_stats()
	var weapon_name: String = str(PlayableCharacter.ITEM_CATALOG.get(pc.equipment.get("weapon", ""), {}).get("name", "无"))
	var body_name: String = str(PlayableCharacter.ITEM_CATALOG.get(pc.equipment.get("body", ""), {}).get("name", "无"))
	var inner_name: String = str(PlayableCharacter.ITEM_CATALOG.get(pc.equipment.get("inner_armor", ""), {}).get("name", "无"))
	var boots_name: String = str(PlayableCharacter.ITEM_CATALOG.get(pc.equipment.get("boots", ""), {}).get("name", "无"))
	var neck_name: String = str(PlayableCharacter.ITEM_CATALOG.get(pc.equipment.get("necklace", ""), {}).get("name", "无"))
	var ring_name: String = str(PlayableCharacter.ITEM_CATALOG.get(pc.equipment.get("ring", ""), {}).get("name", "无"))
	var cape_name: String = str(PlayableCharacter.ITEM_CATALOG.get(pc.equipment.get("cape", ""), {}).get("name", "无"))
	var summary := HBoxContainer.new()
	summary.add_theme_constant_override("separation", 16)
	_panel_body.add_child(summary)
	var portrait := TextureRect.new()
	portrait.texture = PORTRAIT.face(pc.identity.appearance.body_type)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.custom_minimum_size = Vector2(144, 180)
	summary.add_child(portrait)
	summary.add_child(_make_label(
		"%s  ·  %s  ·  Lv.%d\n武勋：%d（%s）\n生命：%d / %d    内力：%d / %d\n攻击：%d～%d    防御：%d    罡气：%d\n命中评分：%d    回避评分：%d\n武器：%s  |  衣服：%s\n内甲：%s  |  靴子：%s\n项链：%s  |  戒指：%s\n披风：%s  |  可用气功点：%d" % [
			pc.identity.get("name", ""),
			pc.class_name_cn,
			pc.level,
			pc.martial_merit,
			pc.merit_title(),
			pc.hp, eff["max_hp"],
			pc.mp, eff["max_mp"],
			eff.attack_low, eff.attack_high, eff.defense, eff.gangqi,
			eff.accuracy, eff.evasion,
			weapon_name, body_name,
			inner_name, boots_name,
			neck_name, ring_name,
			cape_name, pc.qigong_points,
		],
		14,
		COLOR_TEXT
	))
	var resources := "历练 %d · 升天点 %d" % [pc.practice, pc.ascension_points]
	if pc.identity.class_id == "mei_liuzhen":
		resources += " · 障力 %d / %d" % [pc.barrier, pc.max_barrier()]
	_panel_body.add_child(_make_label(resources, 14, COLOR_ACCENT))
	_panel_body.add_child(_make_button("职业气功 · 研读、加点与洗点", open_panel.bind("qigong", pc)))
	_panel_body.add_child(_make_label("原有专精", 14, COLOR_ACCENT))
	for qg: Dictionary in PlayableCharacter.qigong_definitions_for_class(str(pc.identity.get("class_id", "sword"))):
		var qg_id: String = qg["id"]
		var rank: int = int(pc.qigong.get(qg_id, 0))
		var row := HBoxContainer.new()
		_panel_body.add_child(row)
		var lbl := _make_label("%s (Lv.%d) — %s" % [qg["name"], rank, qg["effect"]], 14, COLOR_MUTED)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)
		var btn := _make_button("加点 +1", func(): qigong_allocate_requested.emit(qg_id))
		btn.disabled = pc.qigong_points <= 0
		row.add_child(btn)

	_panel_body.add_child(_make_label("\n— 灵兽伙伴（召唤 +6攻 / +30血，骑乘 +2.2移速）—", 14, COLOR_ACCENT))
	if not bool(pc.spirit_pet.get("unlocked", false)):
		var unlock_btn := _make_button("契约苍狼灵宠（300 两）", func(): pet_unlock_requested.emit())
		unlock_btn.disabled = pc.silver < 300
		_panel_body.add_child(unlock_btn)
	else:
		var is_active := bool(pc.spirit_pet.get("active", false))
		var is_riding := bool(pc.spirit_pet.get("riding", false))
		var pet_row := HBoxContainer.new()
		pet_row.add_theme_constant_override("separation", 8)
		_panel_body.add_child(pet_row)
		var state_lbl := _make_label(
			"%s（%s%s）" % [
				str(pc.spirit_pet.get("name", "苍狼灵宠")),
				"已召唤" if is_active else "休息中",
				" · 骑乘中" if is_riding else "",
			],
			14,
			COLOR_TEXT
		)
		state_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pet_row.add_child(state_lbl)
		pet_row.add_child(_make_button("收回" if is_active else "召唤", func(): pet_toggle_requested.emit()))
		var ride_btn := _make_button("下骑" if is_riding else "骑乘", func(): pet_ride_requested.emit())
		ride_btn.disabled = not is_active
		pet_row.add_child(ride_btn)


func _render_inventory_panel(pc: PlayableCharacter) -> void:
	_panel_title.text = "背包与装备（银两：%d）" % pc.silver
	var slot_summary: Array[String] = []
	for slot_pair in [
		["weapon", "武器"], ["body", "衣服"], ["inner_armor", "内甲"],
		["boots", "靴子"], ["necklace", "项链"], ["ring", "戒指"], ["cape", "披风"],
	]:
		var s_id: String = str(pc.equipment.get(slot_pair[0], ""))
		var s_name: String = str(PlayableCharacter.ITEM_CATALOG.get(s_id, {}).get("name", "无"))
		var gems: int = (pc.equipment_sockets.get(slot_pair[0], []) as Array).size()
		slot_summary.append("%s:%s(%d/2石)" % [slot_pair[1], s_name, gems])
	var summary_lbl := _make_label("穿戴：" + " | ".join(slot_summary), 13, COLOR_ACCENT)
	summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel_body.add_child(summary_lbl)
	var tianchi_row := HBoxContainer.new()
	tianchi_row.add_theme_constant_override("separation", 8)
	_panel_body.add_child(tianchi_row)
	var t_qty := pc.get_item_quantity("consumable_tianchi_elixir")
	var t_lbl := _make_label("天池神丹叠加：%d / 4 层（每层 +15攻/+10防，背包剩余 %d）" % [pc.tianchi_stacks, t_qty], 13, COLOR_TEXT)
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tianchi_row.add_child(t_lbl)
	var t_btn := _make_button("服用神丹", func(): tianchi_elixir_requested.emit())
	t_btn.disabled = pc.tianchi_stacks >= 4 or t_qty < 1
	tianchi_row.add_child(t_btn)
	_panel_body.add_child(_make_label("— 独立行囊（%d / 20 格）—" % pc.pouch_items.size(), 14, COLOR_ACCENT))
	if pc.pouch_items.is_empty():
		_panel_body.add_child(_make_label("独立行囊为空。", 13, COLOR_MUTED))
	else:
		for p_idx: int in range(pc.pouch_items.size()):
			var pe: Dictionary = pc.pouch_items[p_idx]
			var pid: String = str(pe["item_id"])
			var pname: String = str(PlayableCharacter.ITEM_CATALOG.get(pid, {}).get("name", pid))
			var p_row := HBoxContainer.new()
			_panel_body.add_child(p_row)
			var pl := _make_label("%s ×%d" % [pname, int(pe["quantity"])], 13, COLOR_TEXT)
			pl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			p_row.add_child(pl)
			var cap_p := p_idx
			p_row.add_child(_make_button("取回背包", func(): pouch_withdraw_requested.emit(cap_p)))
	_panel_body.add_child(_make_label("— 随身背包 —", 14, COLOR_ACCENT))
	if pc.inventory.is_empty():
		_panel_body.add_child(_make_label("背包空空如也。", 14, COLOR_MUTED))
		return
	for idx: int in range(pc.inventory.size()):
		var entry: Dictionary = pc.inventory[idx]
		var item_id: String = entry["item_id"]
		var item_def: Dictionary = PlayableCharacter.ITEM_CATALOG.get(item_id, {})
		var row := HBoxContainer.new()
		_panel_body.add_child(row)
		var lbl := _make_label("%s ×%d  (%s)" % [
			item_def.get("name", item_id),
			int(entry["quantity"]),
			item_def.get("description", ""),
		], 14, COLOR_TEXT)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(lbl)
		if item_def.get("category") == "consumable":
			row.add_child(_make_button("使用", func(): item_use_requested.emit(item_id)))
		elif item_def.get("category") == "equipment":
			var captured_idx := idx
			row.add_child(_make_button("装备", func(): item_equip_requested.emit(captured_idx)))
		var cap_pouch_idx := idx
		var pouch_btn := _make_button("存行囊", func(): pouch_deposit_requested.emit(cap_pouch_idx))
		pouch_btn.disabled = pc.pouch_items.size() >= 20
		row.add_child(pouch_btn)
		if item_def.category == "manual":
			var discard := Button.new()
			discard.text = "丢弃"
			discard.pressed.connect(func():
				if discard.text == "确认丢弃":
					item_discard_requested.emit(idx)
				else:
					discard.text = "确认丢弃"
			)
			row.add_child(discard)
		elif item_id not in [PlayableCharacter.STONE, PlayableCharacter.RESET_TOKEN, PlayableCharacter.GINSENG]:
			row.add_child(_make_button("丢弃", item_discard_requested.emit.bind(idx)))


func _render_qigong(pc: PlayableCharacter, vendor: bool) -> void:
	_panel_title.text = "泫勃派门主 · 气功秘籍" if vendor else pc.class_name_cn + " · 职业气功"
	var stats := pc.effective_stats()
	var grades := pc.active_qigong()
	_panel_body.add_child(_make_label("气功点 %d · 银两 %d · 攻击 %d～%d · 罡气 %d" % [pc.qigong_points, pc.silver, stats.attack_low, stats.attack_high, stats.gangqi], 14, COLOR_ACCENT))
	_panel_body.add_child(_make_label("命中评分 %d · 回避评分 %d" % [stats.accuracy, stats.evasion], 14, COLOR_MUTED))
	if vendor:
		_panel_body.add_child(_make_button("查看职业气功", open_panel.bind("qigong", pc)))
	else:
		_panel_body.add_child(_make_button("洗点预览 · 长白山参 %d 支（平十指出售）" % pc.get_item_quantity(pc.GINSENG), open_panel.bind("qigong_reset", pc)))
	for row: Dictionary in pc.QIGONG.by_class[pc.identity.class_id]:
		if vendor and not row.has("book"):
			continue
		var gate := pc.meets_qigong_gate(row)
		var owned: int = pc.qigong_allocations.get(row.id, 0)
		var required: int = row.buy_level if vendor else row.level
		var text := "%s · %d 级 / %d 转" % [row.name, required, row.rank]
		if row.has("effect"):
			text += " · 投入 %d/%d · 生效 %d" % [owned, row.cap, grades.get(row.effect, 0)]
		else:
			text += " · 效果未开放"
		_panel_body.add_child(_make_label(text, 15, COLOR_ACCENT))
		if row.has("task"):
			_panel_body.add_child(_make_label("需完成 " + row.task, 14, COLOR_MUTED))
		if row.has("effect"):
			_panel_body.add_child(_make_label(pc.QIGONG.EFFECTS[row.effect], 14, COLOR_TEXT))
		var known: bool = not row.has("book") or pc.qigong_manuals.has(row.book)
		if vendor:
			var buy := _make_button("%s · %d 两 · 背包 %d" % [row.title, row.price, pc.get_item_quantity(row.book)], qigong_training_requested.emit.bind("book", row.id, {}))
			buy.disabled = not gate or pc.level < required or pc.silver < row.price
			_panel_body.add_child(buy)
		elif not known:
			var read := _make_button("研读 %s · 背包 %d" % [row.title, pc.get_item_quantity(row.book)], qigong_training_requested.emit.bind("read", row.id, {}))
			read.disabled = not gate or pc.get_item_quantity(row.book) == 0
			_panel_body.add_child(read)
		elif row.has("effect"):
			var add := _make_button("加点 +1 · " + row.name, qigong_training_requested.emit.bind("allocate", row.id, {}))
			add.disabled = not gate or owned >= row.cap or pc.qigong_points < 1
			_panel_body.add_child(add)
		elif row.has("book"):
			_panel_body.add_child(_make_label("秘籍已研读", 13, COLOR_MUTED))


func _render_qigong_reset(pc: PlayableCharacter) -> void:
	_panel_title.text = "气功洗点预览"
	_panel_body.add_child(_make_button("返回职业气功", open_panel.bind("qigong", pc)))
	var quote := pc.qigong_reset_quote()
	if not quote.ok:
		_panel_body.add_child(_make_label(quote.error, 14, COLOR_MUTED))
		return
	for entry: Dictionary in quote.entries.values():
		_panel_body.add_child(_make_label("%s · %d → 0" % [entry.name, entry.grade], 14, COLOR_TEXT))
	var labels := {"attack_low": "攻击下限", "attack_high": "攻击上限", "defense": "防御", "max_hp": "生命上限", "max_mp": "内力上限", "gangqi": "罡气", "accuracy": "命中评分", "evasion": "回避评分"}
	for key: String in labels:
		if quote.before[key] != quote.after[key]:
			_panel_body.add_child(_make_label("%s · %d → %d" % [labels[key], quote.before[key], quote.after[key]], 14, COLOR_MUTED))
	_panel_body.add_child(_make_label("消耗长白山参 1 支（持有 %d） · 返还 %d 点 · 可用 %d → %d" % [quote.ginseng, quote.refund, quote.points, quote.points + quote.refund], 14, COLOR_ACCENT))
	_panel_body.add_child(_make_label("保留秘籍资格、反气功、武功阶段与冷却。", 14, COLOR_TEXT))
	var confirm := _make_button("确认洗点", qigong_training_requested.emit.bind("reset", "", quote))
	confirm.disabled = quote.ginseng == 0
	_panel_body.add_child(confirm)


func _render_skills_panel(pc: PlayableCharacter) -> void:
	_panel_title.text = "武学录 · 已解锁 %d 招" % pc.learned_skills.size()
	_render_book_tabs(pc)
	var stats := pc.effective_stats()
	var attack := (int(stats.attack_low) + int(stats.attack_high)) / 2
	_panel_body.add_child(_make_label("点击按键设置招式。已上栏的两招将互换，冷却时间保留。", 14, COLOR_MUTED))
	_panel_body.add_child(_make_label("J / 左键  普攻 · 攻击 %d～%d · 冷却 %.2f 秒" % [stats.attack_low, stats.attack_high, 0.7 if pc.identity.class_id == "archer" else 0.55], 14, COLOR_MUTED))
	var keys := ["Q", "R", "G", "V"]
	for source: Dictionary in pc.learned_skills:
		var sk := pc.martial_with_qigong(source)
		var title := "初式" if sk.required_rank == 0 else "%d转" % sk.required_rank
		var shape := "群攻 %.1f 米" % sk.aoe_radius if sk.get("aoe_radius", 0.0) > 0 else "单体"
		if sk.has("phase"):
			shape = "障力恢复" if sk.recovery else "最多 %d 个目标" % sk.targets
			if MARTIAL_CATALOG.definition_for(sk.id).row.get("duel", false):
				shape = "仅限切磋"
			elif sk.has("effect") and sk.effect.has("duration_steps"):
				shape = "自身状态 · %.1f 秒" % (sk.effect.duration_steps / 60.0)
		_panel_body.add_child(_make_label("%s  %s · %s" % [title, sk.name, shape], 15, COLOR_ACCENT))
		var detail := "内力 %d · 冷却 %.2f 秒" % [sk.mp_cost, sk.cooldown]
		if sk.get("recovery", false):
			detail = "内力 %d · 共用冷却 %.1f 秒 · 恢复 %d 障力" % [sk.mp_cost, sk.cooldown, sk.power]
		elif sk.has("effect"):
			var effect: Dictionary = sk.effect
			if effect.has("normal_flat_power"):
				detail += " · 普攻 +%d，额外耗蓝 %d，空闲时再按关闭" % [effect.normal_flat_power, effect.normal_extra_mana]
			elif effect.has("secondary_attack_multiplier_bp"):
				detail += " · 副箭 %d%%，额外耗蓝 %d，空闲时再按关闭" % [effect.secondary_attack_multiplier_bp / 100, effect.normal_extra_mana]
			elif effect.has("block_chance_bp"):
				detail += " · %d%% 格挡怪物直接攻击" % (effect.block_chance_bp / 100)
			else:
				detail += " · 骨折 %.1f 秒，每秒出血 %d，共 %d 次" % [effect.fracture_duration_steps / 60.0, effect.bleed_per_tick, effect.bleed_tick_count]
		else:
			detail += " · 射程 %.1f 米 · 伤害约 %d" % [sk.range, roundi((attack + int(sk.get("power", 0))) * sk.damage_multiplier)]
		if sk.get("heal_hp", 0) > 0:
			detail += " · 回复 %d" % (sk.heal_hp + (pc.qigong_heal_bonus() if sk.required_rank < 2 else 0))
		_panel_body.add_child(_make_label(detail, 14, COLOR_TEXT))
		var row := HBoxContainer.new()
		_panel_body.add_child(row)
		for i in mini(pc.rank + 1, keys.size()):
			var active: bool = pc.get(PlayableCharacter.SKILL_SLOTS[i]).id == sk.id
			var btn := _make_button(keys[i] + (" 已选" if active else ""), assign_skill_requested.emit.bind(i + 1, sk.id))
			btn.disabled = active
			row.add_child(btn)


func _render_book_tabs(pc: PlayableCharacter) -> void:
	var tabs := HBoxContainer.new()
	_panel_body.add_child(tabs)
	for tab: Array in [["快捷武功", "skills"], ["普通武功图鉴", "ordinary"], ["升天武功图鉴", "ascension"]]:
		var btn := _make_button(tab[0], open_panel.bind(tab[1], pc))
		btn.disabled = _current_panel_id == tab[1]
		tabs.add_child(btn)


func _render_stones(pc: PlayableCharacter) -> void:
	var stones := pc.get_item_quantity(PlayableCharacter.STONE)
	var summary := "升天历练 %.2f%%  ·  待领 %d  ·  背包天机石 %d" % [pc.ascension_exp / 100.0, pc.unclaimed_heavenly_stones, stones]
	_panel_body.add_child(_make_label(summary, 14, COLOR_ACCENT))
	var line := HBoxContainer.new()
	_panel_body.add_child(line)
	var qty := SpinBox.new()
	qty.min_value = 1
	qty.max_value = 9999
	qty.value = 1
	line.add_child(qty)
	var claim := _make_button("领取天机石", func(): ascension_exchange_requested.emit("claim", int(qty.value), ""))
	var convert := _make_button("转为升天点", func(): ascension_exchange_requested.emit("convert", int(qty.value), ""))
	line.add_child(claim)
	line.add_child(convert)
	var update := func(amount: float):
		claim.disabled = pc.rank < 6 or pc.unclaimed_heavenly_stones < amount
		convert.disabled = pc.rank < 6 or stones < amount
	qty.value_changed.connect(update)
	update.call(1.0)
	var tip := _make_label("六转后击败至少 %d 级的怪物可积累进度。每满 100%% 可领 1 颗，每颗转 1 点。" % maxi(1, pc.level - 10), 13, COLOR_MUTED)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel_body.add_child(tip)
	_panel_body.add_child(_make_button("初始化预览 · 持符 %d 张（南林月宫姮娥出售）" % pc.get_item_quantity(pc.RESET_TOKEN), open_panel.bind("ascension_reset", pc)))


func _render_reset_vendor(pc: PlayableCharacter) -> void:
	_panel_title.text = "月宫姮娥 · 升天武功初始化符"
	_panel_body.add_child(_make_label("六转后可购，每张 100 万两。随身银两 %d，持符 %d 张。" % [pc.silver, pc.get_item_quantity(pc.RESET_TOKEN)], 14, COLOR_TEXT))
	var qty := SpinBox.new()
	qty.min_value = 1
	qty.max_value = 9999
	_panel_body.add_child(qty)
	var buy := _make_button("", func(): ascension_exchange_requested.emit("buy_token", int(qty.value), ""))
	_panel_body.add_child(buy)
	var update := func(count: float):
		var price := int(count) * PlayableCharacter.RESET_PRICE
		buy.text = "购买 %d 张 · %d 两" % [count, price]
		buy.disabled = pc.rank < 6 or pc.silver < price
	qty.value_changed.connect(update)
	update.call(qty.value)
	_panel_body.add_child(_make_button("查看初始化预览", open_panel.bind("ascension_reset", pc)))


func _render_ascension_reset(pc: PlayableCharacter) -> void:
	_panel_title.text = "升天武功初始化预览"
	_panel_body.add_child(_make_button("返回升天武功", open_panel.bind("ascension", pc)))
	var quote := pc.ascension_reset_quote()
	if not quote.ok:
		_panel_body.add_child(_make_label(quote.error, 14, COLOR_MUTED))
		return
	for id: String in quote.entries:
		var entry: Dictionary = quote.entries[id]
		_panel_body.add_child(_make_label("%s · %d 阶 → 1 阶 · 已投入 %d 点" % [MARTIAL_CATALOG.ascended[id].row.name, entry.phase, entry.paid], 14, COLOR_TEXT))
	var summary := "消耗 1 张符，返还 %d 颗天机石 · 占用格数 %+d · 重量 %+d 克" % [quote.refund, quote.slots, quote.refund - PlayableCharacter.ITEM_CATALOG[pc.RESET_TOKEN].grams]
	_panel_body.add_child(_make_label(summary, 14, COLOR_ACCENT))
	_panel_body.add_child(_make_label("解除自身升天状态，保留冷却和未分配点数。秘籍、历练与银两不退。", 13, COLOR_MUTED))
	_panel_body.add_child(_make_button("确认初始化全部升天武功", ascension_reset_requested.emit.bind(quote)))


func _render_martial_catalog(pc: PlayableCharacter, ascended: bool, vendor: bool) -> void:
	_render_book_tabs(pc)
	if vendor:
		_panel_body.add_child(_make_button("购买气功秘籍", open_panel.bind("qigong_vendor", pc)))
	var info := "等级 %d · %d 转 · 历练 %d · 银两 %d" % [pc.level, pc.rank, pc.practice, pc.silver]
	if ascended:
		info += " · 升天点 %d" % pc.ascension_points
	_panel_body.add_child(_make_label(info, 14, COLOR_TEXT))
	if ascended and not vendor:
		_render_stones(pc)
	var hint := "脱战后可修习。修习成功自动保存，快捷栏可自行设置。"
	if ascended:
		hint = "购书后在 K 键武学录研读，秘籍绑定本角色。" if vendor else "在泫勃派门主处购书。首次研读消耗秘籍、历练与银两，升阶只扣升天点。"
	var description := _make_label(hint, 14, COLOR_MUTED)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel_body.add_child(description)
	var count := 0
	for row: Dictionary in MARTIAL_CATALOG.by_class[pc.identity.class_id]:
		if row.has("manual") != ascended:
			continue
		count += 1
		var status := MARTIAL_CATALOG.requirements(row, pc.level, pc.rank, pc.route)
		var title := "%s · %s · %d 级 / %d 转 · %s" % [row.name, MARTIAL_CATALOG.ROUTES[row.route], row.level, row.rank, status]
		var label := _make_label(title, 15, COLOR_ACCENT)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_panel_body.add_child(label)
		var definition := MARTIAL_CATALOG.definition_for(row.id)
		var phase: int = pc.trained_phases.get(row.id, 0)
		var state := "未学" if phase == 0 else "已学 %d / %d 阶" % [phase, row.phases]
		if definition.has("dependency") and not pc.trained_phases.has(definition.dependency):
			state += " · 需先学" + MARTIAL_CATALOG.ascended[definition.dependency].row.name
		if vendor:
			_panel_body.add_child(_make_label(state, 14, COLOR_MUTED))
			var buy := _make_button("%s · %d 两（背包 %d）" % [row.manual, row.price, pc.get_item_quantity(definition.book)], ascension_exchange_requested.emit.bind("buy", 1, row.id))
			buy.disabled = not pc.meets_training_gate(definition, 1) or pc.silver < row.price
			_panel_body.add_child(buy)
			continue
		if row.get("duel", false):
			state += " · 仅限切磋"
		if phase == row.phases:
			_panel_body.add_child(_make_label(state, 14, COLOR_MUTED))
			continue
		var next: Dictionary = definition.stages[phase]
		var line := HBoxContainer.new()
		_panel_body.add_child(line)
		var text := "%s · %d 级 · 历练 %d · 银两 %d" % [state, next.level, next.practice, next.silver]
		if ascended and phase == 0:
			text += "\n%s · 书价 %d 两 · 背包 %d" % [row.manual, row.price, pc.get_item_quantity(definition.book)]
		elif ascended:
			text = "%s · %d 级 · 升天点 %d" % [state, next.level, next.points]
		var detail := _make_label(text, 14, COLOR_TEXT)
		detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.add_child(detail)
		var btn := _make_button("学习" if phase == 0 else "升至 %d 阶" % (phase + 1), train_skill_requested.emit.bind(row.id, phase + 1))
		btn.disabled = not pc.meets_training_gate(definition, phase + 1) or pc.practice < next.practice or pc.silver < next.silver
		if ascended:
			btn.disabled = btn.disabled or pc.ascension_points < next.points or (phase == 0 and pc.get_item_quantity(definition.book) == 0)
			if phase == 0:
				btn.text = "研读"
		line.add_child(btn)
	_panel_title.text = "%s · %s武功（%d）" % [pc.class_name_cn, "升天" if ascended else "普通", count]
	if vendor:
		_panel_title.text = "泫勃派门主 · 升天秘籍"


func _render_quests_panel(pc: PlayableCharacter) -> void:
	_panel_title.text = "当前任务"
	var q := pc.quest
	var status_cn := "未接取"
	match q.get("status"):
		"in_progress": status_cn = "进行中"
		"completed": status_cn = "已达成（待回报曹彬）"
		"rewarded": status_cn = "已完成并领奖"
	var reward_name: String = str(PlayableCharacter.ITEM_CATALOG.get(str(q.get("reward_item", "")), {}).get("name", ""))
	_panel_body.add_child(_make_label(
		"【%s】 — %s\n\n%s\n\n进度：击杀野怪 %d / %d\n奖励：经验 %d + 银两 %d + %s" % [
			q.get("title", "泫勃除妖"),
			status_cn,
			q.get("description", ""),
			int(q.get("kills", 0)),
			int(q.get("target_kills", 3)),
			int(q.get("reward_xp", 120)),
			int(q.get("reward_silver", 500)),
			reward_name,
		],
		15,
		COLOR_TEXT
	))
	if pc.qianzhu_quest.get("status") != "not_started" or pc.location.get("map_id") == "qianzhu_ridge":
		var qz := pc.qianzhu_quest
		var qz_status := "未接取"
		if qz.get("status") == "in_progress":
			qz_status = "进行中 (%d / 2)" % int(qz.get("kills", 0))
		elif qz.get("status") == "completed":
			qz_status = "已达成（待回报千竹守卫）"
		elif qz.get("status") == "rewarded":
			qz_status = "已完成并领奖"
		_panel_body.add_child(_make_label(
			"\n【%s】 — %s\n%s\n奖励：经验 %d + 银两 %d + 强化石 ×2" % [
				qz.get("title", "千竹清剿"),
				qz_status,
				qz.get("description", ""),
				int(qz.get("reward_xp", 300)),
				int(qz.get("reward_silver", 800)),
			],
			14,
			COLOR_TEXT
		))
	if pc.liuzheng_quest.get("status") != "not_started" or pc.location.get("map_id") == "liuzheng_pass":
		var lz := pc.liuzheng_quest
		var lz_status := "未接取"
		if lz.get("status") == "in_progress":
			lz_status = "进行中 (%d / 3)" % int(lz.get("kills", 0))
		elif lz.get("status") == "completed":
			lz_status = "已达成（待回报柳正守卫）"
		elif lz.get("status") == "rewarded":
			lz_status = "已完成并领奖"
		_panel_body.add_child(_make_label(
			"\n【%s】 — %s\n%s\n奖励：经验 %d + 银两 %d + 镇关玉佩 ×1" % [
				lz.get("title", "柳正剿妖"),
				lz_status,
				lz.get("description", ""),
				int(lz.get("reward_xp", 480)),
				int(lz.get("reward_silver", 1200)),
			],
			14,
			COLOR_TEXT
		))
	if pc.rank >= 1:
		var b := pc.bounty_quest
		var b_status_cn := "可接取"
		if b.get("status") == "in_progress":
			b_status_cn = "进行中 (%d / 1)" % int(b.get("kills", 0))
		elif b.get("status") == "completed":
			b_status_cn = "已达成（待回报曹彬）"
		_panel_body.add_child(_make_label(
			"\n【%s】 — %s\n%s\n奖励：经验 %d + 银两 %d + 强化石 ×1" % [
				b.get("title", "山狼悬赏（循环）"),
				b_status_cn,
				b.get("description", ""),
				int(b.get("reward_xp", 150)),
				int(b.get("reward_silver", 300)),
			],
			14,
			COLOR_ACCENT
		))


func _render_npc_quest_panel(pc: PlayableCharacter) -> void:
	_panel_title.text = "泫勃派弟子 · 曹彬"
	var q := pc.quest
	var status: String = str(q.get("status", "not_started"))
	if status == "not_started":
		_panel_body.add_child(_make_label("曹彬：「近来泫勃派北门外野猪与竹林兽频频滋扰行人。少侠可愿前往清理 3 只野怪？事成必有重谢！」", 15, COLOR_TEXT))
		var btn := _make_button("接取任务：泫勃除妖", func(): quest_accept_requested.emit())
		btn.name = "AcceptQuestButton"
		_panel_body.add_child(btn)
	elif status == "in_progress":
		_panel_body.add_child(_make_label("曹彬：「少侠进度如何？目前已击败 %d / %d 只野怪。」" % [
			int(q.get("kills", 0)),
			int(q.get("target_kills", 3)),
		], 15, COLOR_TEXT))
	elif status == "completed":
		_panel_body.add_child(_make_label("曹彬：「少侠身手不凡！这是答应你的酬谢：经验 120、银两 500 与青锋铁剑一柄！」", 15, COLOR_ACCENT))
		var btn := _make_button("交付任务并领奖", func(): quest_turn_in_requested.emit())
		btn.name = "TurnInQuestButton"
		_panel_body.add_child(btn)
	else:
		if pc.rank == 0:
			_panel_body.add_child(_make_label("曹彬：「少侠既已达成 Lv.%d 并平定除妖，现在可进行一转晋级，习得群攻剑诀 [长虹贯日·二式]！」" % pc.level, 15, COLOR_ACCENT))
			var adv_btn := _make_button("进行一转晋级", func(): advance_rank_requested.emit())
			adv_btn.name = "AdvanceRankButton"
			adv_btn.disabled = pc.level < 2
			_panel_body.add_child(adv_btn)
		else:
			if pc.rank == 1:
				var can_adv2: bool = pc.level >= 3 and str(pc.qianzhu_quest.get("status", "")) == "rewarded"
				_panel_body.add_child(_make_label(
					"曹彬：「少侠已成一转剑侠！若达 Lv.3 且完成千竹岭 [千竹清剿]，可择正邪路线完成二转晋级。」",
					14,
					COLOR_ACCENT if can_adv2 else COLOR_MUTED
				))
				var route_row := HBoxContainer.new()
				route_row.add_theme_constant_override("separation", 8)
				_panel_body.add_child(route_row)
				var lawful_btn := _make_button("加入正派·二转", func(): advance_rank_2_requested.emit("lawful"))
				lawful_btn.name = "AdvanceLawfulButton"
				lawful_btn.disabled = not can_adv2
				route_row.add_child(lawful_btn)
				var evil_btn := _make_button("加入邪派·二转", func(): advance_rank_2_requested.emit("evil"))
				evil_btn.name = "AdvanceEvilButton"
				evil_btn.disabled = not can_adv2
				route_row.add_child(evil_btn)
			elif pc.rank == 2:
				var can_adv3: bool = pc.level >= 4 and pc.total_kills >= 6
				_panel_body.add_child(_make_label(
					"曹彬：「少侠二转已成！若达 Lv.4 且累计击败 6 只妖兽，即可进行三转晋级，获赠 [玄冥披风] 并习得四式绝学！」",
					14,
					COLOR_ACCENT if can_adv3 else COLOR_MUTED
				))
				var adv3_btn := _make_button("进行三转晋级", func(): advance_rank_3_requested.emit())
				adv3_btn.name = "AdvanceRank3Button"
				adv3_btn.disabled = not can_adv3
				_panel_body.add_child(adv3_btn)
			elif pc.rank == 3:
				var can_adv4: bool = pc.level >= 5 and pc.martial_merit >= 100
				_panel_body.add_child(_make_label(
					"曹彬：「少侠三转已成！若达 Lv.5 且武勋值达到 100（当前 %d），即可进行四转晋级！」" % pc.martial_merit,
					14,
					COLOR_ACCENT if can_adv4 else COLOR_MUTED
				))
				var adv4_btn := _make_button("进行四转晋级", func(): advance_rank_4_requested.emit())
				adv4_btn.name = "AdvanceRank4Button"
				adv4_btn.disabled = not can_adv4
				_panel_body.add_child(adv4_btn)
			elif pc.rank >= 4 and pc.rank < 12:
				var req := pc.next_higher_rank_req()
				var can_high: bool = pc.level >= int(req["req_level"]) and pc.martial_merit >= int(req["req_merit"])
				_panel_body.add_child(_make_label(
					"曹彬：「少侠可冲击 %s！需 Lv.%d 且武勋 ≥ %d（当前 Lv.%d / 武勋 %d）。」" % [
						PlayableCharacter.rank_label(req["next_rank"]), int(req["req_level"]), int(req["req_merit"]), pc.level, pc.martial_merit
					],
					14,
					COLOR_ACCENT if can_high else COLOR_MUTED
				))
				var adv_high_btn := _make_button("进行 %d 转晋级" % int(req["next_rank"]), func(): advance_higher_rank_requested.emit())
				adv_high_btn.disabled = not can_high
				_panel_body.add_child(adv_high_btn)
			else:
				_panel_body.add_child(_make_label("曹彬：「十二转升天七式已臻武道巅峰！」", 15, COLOR_ACCENT))
			var b_status: String = str(pc.bounty_quest.get("status", "not_started"))
			if b_status == "not_started":
				var b_btn := _make_button("接取悬赏：击败山狼头领（奖励强化石）", func(): bounty_accept_requested.emit())
				b_btn.name = "AcceptBountyButton"
				_panel_body.add_child(b_btn)
			elif b_status == "in_progress":
				_panel_body.add_child(_make_label("悬赏进度：山狼头领 %d / 1" % int(pc.bounty_quest.get("kills", 0)), 14, COLOR_ACCENT))
			elif b_status == "completed":
				var bt_btn := _make_button("交付山狼悬赏（领强化石 + 300两）", func(): bounty_turn_in_requested.emit())
				bt_btn.name = "TurnInBountyButton"
				_panel_body.add_child(bt_btn)


func _render_shop_panel(pc: PlayableCharacter) -> void:
	_panel_title.text = "泫勃补给商 · 银娇龙（银两：%d）" % pc.silver
	_panel_body.add_child(_make_label("— 购买补给与装备 —", 14, COLOR_ACCENT))
	for item_id: String in [
		"consumable_hp_small", "consumable_mana_ginseng", "consumable_tianchi_elixir",
		"material_enhance_stone", "material_luck_charm", "stone_diamond", "stone_cold_jade",
		"material_fire_stone", "material_poison_stone", "material_awakening_stone",
		"material_jade_qiyu", "material_evolution_core", "orb_attack_t1", "orb_defense_t1", "orb_hp_t1",
		"weapon_sword_iron", "armor_xuanbo_robe",
		"inner_cotton", "boots_leather", "necklace_jade", "ring_iron", "cape_qingfeng",
	]:
		var item_def: Dictionary = PlayableCharacter.ITEM_CATALOG[item_id]
		var price := int(item_def["buy_price"])
		var row := HBoxContainer.new()
		_panel_body.add_child(row)
		var lbl := _make_label("%s (%s) — %d 两" % [item_def["name"], item_def["description"], price], 14, COLOR_TEXT)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(lbl)
		var captured_id := item_id
		var btn := _make_button("购买", func(): shop_buy_requested.emit(captured_id))
		btn.disabled = pc.silver < price
		row.add_child(btn)

	_panel_body.add_child(_make_label("\n— 商店复购（最近出售 %d / 20）—" % pc.repurchase_history.size(), 14, COLOR_ACCENT))
	if pc.repurchase_history.is_empty():
		_panel_body.add_child(_make_label("暂无可复购的已售物品。", 13, COLOR_MUTED))
	else:
		for r_idx: int in range(pc.repurchase_history.size()):
			var rep: Dictionary = pc.repurchase_history[r_idx]
			var r_iid: String = str(rep.get("item_id", ""))
			var r_price: int = int(rep.get("price", 0))
			var r_name: String = str(PlayableCharacter.ITEM_CATALOG.get(r_iid, {}).get("name", r_iid))
			var rep_row := HBoxContainer.new()
			_panel_body.add_child(rep_row)
			var rep_lbl := _make_label("%s（原价退回 %d 两）" % [r_name, r_price], 13, COLOR_TEXT)
			rep_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rep_row.add_child(rep_lbl)
			var cap_r := r_idx
			var rep_btn := _make_button("复购", func(): repurchase_requested.emit(cap_r))
			rep_btn.disabled = pc.silver < r_price
			rep_row.add_child(rep_btn)

	_panel_body.add_child(_make_label("\n— 出售背包物品 —", 14, COLOR_ACCENT))
	if pc.inventory.is_empty():
		_panel_body.add_child(_make_label("背包中没有可出售的物品。", 14, COLOR_MUTED))
		return
	for idx: int in range(pc.inventory.size()):
		var entry: Dictionary = pc.inventory[idx]
		var item_def: Dictionary = PlayableCharacter.ITEM_CATALOG.get(entry["item_id"], {})
		var sell_price := int(item_def.get("sell_price", 0))
		if sell_price <= 0:
			continue
		var row := HBoxContainer.new()
		_panel_body.add_child(row)
		var lbl := _make_label("%s ×%d — 回收价 %d 两" % [item_def["name"], int(entry["quantity"]), sell_price], 14, COLOR_MUTED)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)
		var captured_idx := idx
		row.add_child(_make_button("出售 1 个", func(): shop_sell_requested.emit(captured_idx)))


func _render_blacksmith_panel(pc: PlayableCharacter) -> void:
	_panel_title.text = "铁匠铺 · 刀剑笑（银两：%d）" % pc.silver
	var stone_qty := pc.get_item_quantity("material_enhance_stone")
	var charm_qty := pc.get_item_quantity("material_luck_charm")
	_panel_body.add_child(_make_label(
		"强化石：%d 颗 | 幸运符：%d 张（最高 +%d，+5起激活共鸣，失败不掉级不碎装）" % [
			stone_qty, charm_qty, PlayableCharacter.ENHANCE_MAX_LEVEL
		],
		14,
		COLOR_ACCENT
	))
	for slot_info in [
		["weapon", "当前武器"],
		["body", "当前防具"],
	]:
		var slot: String = slot_info[0]
		var slot_label: String = slot_info[1]
		var item_id: String = str(pc.equipment.get(slot, ""))
		var item_name: String = str(PlayableCharacter.ITEM_CATALOG.get(item_id, {}).get("name", "无"))
		var lv := int(pc.equipment_enhance.get(slot, 0))
		var cost := (lv + 1) * 100
		var bonus_text := (
			"当前+%d攻%s" % [lv * 3 + (3 if lv >= 5 else 0), " (含+5共鸣)" if lv >= 5 else ""]
			if slot == "weapon"
			else "当前+%d防 +%d血%s" % [lv * 2 + (4 if lv >= 5 else 0), lv * 10, " (含+5共鸣)" if lv >= 5 else ""]
		)
		var row := HBoxContainer.new()
		_panel_body.add_child(row)
		var desc := "%s：%s +%d（%s）" % [slot_label, item_name, lv, bonus_text]
		if lv < PlayableCharacter.ENHANCE_MAX_LEVEL:
			var rate := PlayableCharacter.enhance_success_rate(lv + 1, false)
			desc += " → +%d（1石+%d两，成功率 %d%%）" % [lv + 1, cost, rate]
		else:
			desc += "  （已满级）"
		var lbl := _make_label(desc, 13, COLOR_TEXT)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(lbl)
		var btn := _make_button("强化", func(): enhance_requested.emit(slot))
		btn.disabled = lv >= PlayableCharacter.ENHANCE_MAX_LEVEL or stone_qty < 1 or pc.silver < cost or item_id.is_empty()
		row.add_child(btn)
		if lv < PlayableCharacter.ENHANCE_MAX_LEVEL and PlayableCharacter.enhance_success_rate(lv + 1, false) < 100:
			var c_btn := _make_button("幸运+20%", func(): enhance_with_charm_requested.emit(slot))
			c_btn.disabled = charm_qty < 1 or stone_qty < 1 or pc.silver < cost or item_id.is_empty()
			row.add_child(c_btn)

	var diamond_qty := pc.get_item_quantity("stone_diamond")
	var jade_qty := pc.get_item_quantity("stone_cold_jade")
	_panel_body.add_child(_make_label(
		"\n— 宝石合成（每次 150 两 | 金刚石：%d | 寒玉石：%d）—" % [diamond_qty, jade_qty],
		14,
		COLOR_ACCENT
	))
	for sock_info in [
		["weapon", "武器", "stone_diamond", "金刚石(+5攻)"],
		["ring", "戒指", "stone_diamond", "金刚石(+5攻)"],
		["body", "衣服", "stone_cold_jade", "寒玉石(+4防)"],
		["inner_armor", "内甲", "stone_cold_jade", "寒玉石(+4防)"],
		["boots", "靴子", "stone_cold_jade", "寒玉石(+4防)"],
		["necklace", "项链", "stone_cold_jade", "寒玉石(+4防)"],
		["cape", "披风", "stone_cold_jade", "寒玉石(+4防)"],
	]:
		var s_slot: String = sock_info[0]
		var s_item_id: String = str(pc.equipment.get(s_slot, ""))
		var s_item_name: String = str(PlayableCharacter.ITEM_CATALOG.get(s_item_id, {}).get("name", "未穿戴"))
		var s_stone: String = sock_info[2]
		var gems: Array = pc.equipment_sockets.get(s_slot, [])
		var gems_count: int = gems.size()
		var gem_summary := ""
		if gems_count > 0:
			gem_summary = " [%s×%d]" % [str(PlayableCharacter.ITEM_CATALOG.get(str(gems[0]), {}).get("name", "宝石")), gems_count]
		var s_row := HBoxContainer.new()
		_panel_body.add_child(s_row)
		var s_lbl := _make_label("%s [%s]  宝石 %d/2%s  — 合成 %s" % [sock_info[1], s_item_name, gems_count, gem_summary, sock_info[3]], 13, COLOR_TEXT)
		s_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s_row.add_child(s_lbl)
		var s_btn := _make_button("合成", func(): socket_gem_requested.emit(s_slot, s_stone))
		var has_stone := (diamond_qty if s_stone == "stone_diamond" else jade_qty) >= 1
		s_btn.disabled = s_item_id.is_empty() or gems_count >= 2 or not has_stone or pc.silver < 150
		s_row.add_child(s_btn)
		if gems_count > 0:
			var u_btn := _make_button("拆解", func(): unsocket_gems_requested.emit(s_slot))
			u_btn.disabled = pc.silver < 100
			s_row.add_child(u_btn)

	var herb_qty := pc.get_item_quantity("gather_spirit_herb")
	var shoot_qty := pc.get_item_quantity("gather_bamboo_shoot")
	var ore_qty := pc.get_item_quantity("gather_iron_ore")
	_panel_body.add_child(_make_label(
		"\n— 采集炼制（灵草：%d | 翠竹心：%d | 玄铁矿：%d）—" % [herb_qty, shoot_qty, ore_qty],
		14,
		COLOR_ACCENT
	))
	for recipe in [
		["craft_hp_potion", "炼制 金创药（小）×2（需 灵草×2 + 20两）", herb_qty >= 2 and pc.silver >= 20],
		["craft_mp_ginseng", "炼制 人参×2（需 翠竹心×2 + 25两）", shoot_qty >= 2 and pc.silver >= 25],
		["craft_enhance_stone", "炼制 强化石×1（需 玄铁矿×3 + 50两）", ore_qty >= 3 and pc.silver >= 50],
	]:
		var r_id: String = recipe[0]
		var r_row := HBoxContainer.new()
		_panel_body.add_child(r_row)
		var r_lbl := _make_label(recipe[1], 13, COLOR_TEXT)
		r_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r_row.add_child(r_lbl)
		var r_btn := _make_button("炼制", func(): craft_recipe_requested.emit(r_id))
		r_btn.disabled = not bool(recipe[2])
		r_row.add_child(r_btn)

	_panel_body.add_child(_make_label("\n— 武器提真与强化转移 —", 14, COLOR_ACCENT))
	var cur_weapon_id: String = str(pc.equipment.get("weapon", ""))
	var cur_weapon_enh: int = int(pc.equipment_enhance.get("weapon", 0))
	var true_row := HBoxContainer.new()
	_panel_body.add_child(true_row)
	var true_lbl := _make_label("玄冥神剑提真 → 真·玄冥神剑（+48攻，需 +1、2强化石、500两）", 13, COLOR_TEXT)
	true_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	true_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	true_row.add_child(true_lbl)
	var true_btn := _make_button("提真", func(): promote_weapon_true_requested.emit())
	true_btn.disabled = cur_weapon_id != "weapon_sword_xuanming" or cur_weapon_enh < 1 or stone_qty < 2 or pc.silver < 500
	true_row.add_child(true_btn)

	var trans_row := HBoxContainer.new()
	trans_row.add_theme_constant_override("separation", 6)
	_panel_body.add_child(trans_row)
	var trans_lbl := _make_label("强化转移缓冲：+%d（封存需100两）" % pc.stored_enhance_level, 13, COLOR_MUTED)
	trans_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trans_row.add_child(trans_lbl)
	var seal_btn := _make_button("封存当前", func(): seal_enhance_requested.emit())
	seal_btn.disabled = cur_weapon_enh <= 0 or pc.stored_enhance_level > 0 or pc.silver < 100
	trans_row.add_child(seal_btn)
	var apply_btn := _make_button("注入新兵", func(): apply_enhance_requested.emit())
	apply_btn.disabled = pc.stored_enhance_level <= 0 or cur_weapon_id.is_empty()
	trans_row.add_child(apply_btn)

	_panel_body.add_child(_make_label("\n— 高阶锻造：属性石 / 四神觉醒 / 奇玉 / 进化 —", 14, COLOR_ACCENT))
	var elem_info: Dictionary = pc.equipment_element.get("weapon", {"type": "", "level": 0})
	var awak_info: Dictionary = pc.equipment_awakening.get("weapon", {"stage": 0, "deity": ""})
	var jade_info: String = str(pc.equipment_jade.get("weapon", ""))
	var evo_lv: int = int(pc.equipment_evolution.get("weapon", 0))
	_panel_body.add_child(_make_label(
		"武器状态：属性=%s(%d/10) | 觉醒=%s(%d/5) | 奇玉=%s | 进化=%d/2" % [
			str(elem_info.get("type", "无")), int(elem_info.get("level", 0)),
			str(awak_info.get("deity", "无")), int(awak_info.get("stage", 0)),
			"无" if jade_info.is_empty() else jade_info, evo_lv
		],
		12, COLOR_MUTED
	))
	var adv_row := HBoxContainer.new()
	adv_row.add_theme_constant_override("separation", 6)
	_panel_body.add_child(adv_row)
	adv_row.add_child(_make_button("火属性", func(): element_stone_requested.emit("weapon", "fire")))
	adv_row.add_child(_make_button("毒属性", func(): element_stone_requested.emit("weapon", "poison")))
	adv_row.add_child(_make_button("青龙觉醒", func(): awakening_requested.emit("weapon", "qinglong")))
	adv_row.add_child(_make_button("奇玉·攻", func(): qiyu_jade_requested.emit("weapon", "atk")))
	adv_row.add_child(_make_button("二阶进化", func(): evolve_equipment_requested.emit("weapon")))

	_panel_body.add_child(_make_label("\n— 宝珠 6 槽镶嵌与分解 —", 14, COLOR_ACCENT))
	var bag_orbs: Array[String] = []
	for entry: Dictionary in pc.inventory:
		var eid: String = str(entry["item_id"])
		if str(PlayableCharacter.ITEM_CATALOG.get(eid, {}).get("category", "")) == "orb" and not eid in bag_orbs:
			bag_orbs.append(eid)
	for o_idx: int in range(6):
		var cur_orb: String = pc.orb_slots[o_idx]
		var orb_name := "空槽" if cur_orb.is_empty() else str(PlayableCharacter.ITEM_CATALOG.get(cur_orb, {}).get("name", cur_orb))
		var o_row := HBoxContainer.new()
		o_row.add_theme_constant_override("separation", 6)
		_panel_body.add_child(o_row)
		var ol := _make_label("宝珠位 %d：%s" % [o_idx + 1, orb_name], 13, COLOR_TEXT)
		ol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		o_row.add_child(ol)
		var cap_o := o_idx
		if not bag_orbs.is_empty():
			var first_orb := bag_orbs[0]
			o_row.add_child(_make_button("镶入", func(): orb_equip_requested.emit(cap_o, first_orb)))
		if not cur_orb.is_empty():
			o_row.add_child(_make_button("分解", func(): orb_decompose_requested.emit(cap_o)))


func _render_map_panel(pc: PlayableCharacter) -> void:
	_panel_title.text = "泫勃派导览图"
	var cur_map: String = str(pc.location.get("map_id", "xuanbo_world"))
	var pos: Array = pc.location.get("position", [0.0, 0.0, 12.0])
	var cur_x := float(pos[0]) if pos.size() >= 3 else 0.0
	var cur_z := float(pos[2]) if pos.size() >= 3 else 12.0
	var map_cn := "千竹岭" if cur_map == "qianzhu_ridge" else ("秘境首领殿" if cur_map == "boss_sanctum" else ("修炼之门" if cur_map == "training_trial" else "泫勃派"))
	_panel_title.text = "%s导览图（修炼最佳：%d 击杀）" % [map_cn, pc.training_gate_best_kills]
	if cur_map == "training_trial":
		_panel_body.add_child(_make_label("当前地图：修炼之门限时试炼（60 秒波次，双倍经验，随时可由南口返回泫勃派）。", 14, COLOR_TEXT))
	elif cur_map == "boss_sanctum":
		var area_name := "秘境入口安全区" if cur_z >= 2.0 else "首领决战祭坛（玄冥魔将）"
		_panel_body.add_child(_make_label(
			"当前地图：秘境首领殿 — %s\n坐标：(%.1f, %.1f)\n\n" % [area_name, cur_x, cur_z]
			+ "【南侧 · 秘境入口 (Z ≥ 2)】\n"
			+ "  • 传送阵（返回千竹岭）：(0.0, 16.0)\n\n"
			+ "【北侧 · 首领祭坛 (Z < 2)】\n"
			+ "  • 玄冥魔将（首领）：(0.0, -16.0) — 掉落 [玄冥神剑]，蓄力红圈请用 Space 闪避！",
			14,
			COLOR_TEXT
		))
	elif cur_map == "qianzhu_ridge":
		var area_name := "千竹林营地安全区（自然回血回蓝）" if cur_z >= 2.0 else "千竹岭深林（高阶妖兽出没）"
		_panel_body.add_child(_make_label(
			"当前地图：千竹岭 — %s\n坐标：(%.1f, %.1f)\n\n" % [area_name, cur_x, cur_z]
			+ "【南侧 · 千竹林营地 (Z ≥ 2)】\n"
			+ "  • 千竹守卫（任务）：(-4.0, 10.0) — 接取/交付 [千竹清剿]\n"
			+ "  • 传送阵（返回泫勃派）：(0.0, 16.0)\n\n"
			+ "【北侧 · 千竹岭深林 (Z < 2)】\n"
			+ "  • 竹林巨兽 / 苍狼王\n"
			+ "  • 北境秘境入口（前往秘境首领殿）：(0.0, -32.0)",
			14,
			COLOR_TEXT
		))
	else:
		var area_name := "城区安全区（自然回血回蓝）" if cur_z >= 2.0 else "郊外演武林（野怪出没区）"
		_panel_body.add_child(_make_label(
			"当前地图：泫勃派 — %s\n坐标：(%.1f, %.1f)\n\n" % [area_name, cur_x, cur_z]
			+ "【南侧 · 泫勃派城区安全区 (Z ≥ 2)】\n"
			+ "  • 曹彬（任务）：(-4.5, 9.5) — 接取/交付任务与一/二转晋级\n"
			+ "  • 银娇龙（补给商）：(4.5, 9.5) — 买卖药品、装备与宝石\n"
			+ "  • 刀剑笑（铁匠）：(-6.8, 14.0) — 强化与宝石合成\n\n"
			+ "【北侧 · 郊外演武林 (Z < 2)】\n"
			+ "  • 野猪 / 竹林兽 / 山狼头领 (0.0, -27.0)\n"
			+ "  • 北境传送阵（前往千竹岭）：(0.0, -32.0)",
			14,
			COLOR_TEXT
		))
	var nav_row := HBoxContainer.new()
	nav_row.add_theme_constant_override("separation", 8)
	_panel_body.add_child(nav_row)
	var return_btn := _make_button("一键回城（安全区）", func(): return_to_town_requested.emit())
	return_btn.name = "ReturnToTownButton"
	nav_row.add_child(return_btn)
	var target_map := "qianzhu_ridge" if cur_map == "boss_sanctum" else ("xuanbo_world" if cur_map == "training_trial" else ("boss_sanctum" if cur_map == "qianzhu_ridge" else "qianzhu_ridge"))
	var travel_label := "返回千竹岭" if cur_map == "boss_sanctum" else ("退出修炼之门" if cur_map == "training_trial" else ("前往秘境首领殿" if cur_map == "qianzhu_ridge" else "前往千竹岭"))
	var travel_btn := _make_button(travel_label, func(): map_travel_requested.emit(target_map))
	travel_btn.name = "MapTravelButton"
	nav_row.add_child(travel_btn)

	_panel_body.add_child(_make_label("\n— 官方 79 地图快速传送 —", 14, COLOR_ACCENT))
	var map_res: Dictionary = CONFIG_LOADER.read_object("res://assets/config/map_names.json")
	if map_res.get("ok", false):
		var map_dict: Dictionary = map_res["data"]
		var map_opt := OptionButton.new()
		var mkeys := map_dict.keys()
		mkeys.sort()
		for i: int in range(mkeys.size()):
			var mk: String = str(mkeys[i])
			map_opt.add_item("%s (%s)" % [str(map_dict[mk]), mk])
			map_opt.set_item_metadata(i, mk)
		var m_row := HBoxContainer.new()
		m_row.add_theme_constant_override("separation", 8)
		_panel_body.add_child(m_row)
		map_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		m_row.add_child(map_opt)
		m_row.add_child(_make_button("立即前往", func():
			var sel_id := str(map_opt.get_item_metadata(map_opt.selected))
			map_travel_requested.emit(sel_id)
		))

	_panel_body.add_child(_make_label("\n— 土灵符（%d / 30 格）—" % pc.tuling_slots.size(), 14, COLOR_ACCENT))
	var tl_save_btn := _make_button("记录当前坐标到土灵符", func(): tuling_save_requested.emit())
	tl_save_btn.disabled = pc.tuling_slots.size() >= 30
	_panel_body.add_child(tl_save_btn)
	for t_idx: int in range(pc.tuling_slots.size()):
		var ts: Dictionary = pc.tuling_slots[t_idx]
		var t_row := HBoxContainer.new()
		t_row.add_theme_constant_override("separation", 6)
		_panel_body.add_child(t_row)
		var tl := _make_label("%d. %s" % [t_idx + 1, str(ts.get("map_name", ts.get("map_id", "")))], 13, COLOR_TEXT)
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t_row.add_child(tl)
		var cap_t := t_idx
		t_row.add_child(_make_button("传送", func(): tuling_teleport_requested.emit(cap_t)))
		t_row.add_child(_make_button("删除", func(): tuling_remove_requested.emit(cap_t)))
	if cur_map == "xuanbo_world":
		var trial_btn := _make_button("进入修炼之门", func(): map_travel_requested.emit("training_trial"))
		trial_btn.name = "EnterTrainingGateButton"
		nav_row.add_child(trial_btn)


func _render_npc_qianzhu_panel(pc: PlayableCharacter) -> void:
	_panel_title.text = "千竹岭守卫 · 凌云"
	var qz := pc.qianzhu_quest
	var status: String = str(qz.get("status", "not_started"))
	if status == "not_started":
		_panel_body.add_child(_make_label("凌云：「千竹岭深林近来涌现竹林巨兽与苍狼王，极为凶猛。少侠可愿前往清剿 2 只高阶妖兽？」", 15, COLOR_TEXT))
		var btn := _make_button("接取任务：千竹清剿", func(): qianzhu_accept_requested.emit())
		btn.name = "AcceptQianzhuQuestButton"
		_panel_body.add_child(btn)
	elif status == "in_progress":
		_panel_body.add_child(_make_label("凌云：「少侠务必小心！目前进度：%d / 2 只高阶妖兽。」" % int(qz.get("kills", 0)), 15, COLOR_TEXT))
	elif status == "completed":
		_panel_body.add_child(_make_label("凌云：「果真英雄出少年！这是 300 经验、800 两银两与 2 颗强化石！」", 15, COLOR_ACCENT))
		var btn := _make_button("交付千竹清剿并领奖", func(): qianzhu_turn_in_requested.emit())
		btn.name = "TurnInQianzhuQuestButton"
		_panel_body.add_child(btn)
	else:
		_panel_body.add_child(_make_label("凌云：「多谢少侠相助，千竹岭已恢复安宁！」", 15, COLOR_MUTED))


func _render_npc_liuzheng_panel(pc: PlayableCharacter) -> void:
	_panel_title.text = "柳正关守卫 · 卫青"
	var lz := pc.liuzheng_quest
	var status: String = str(lz.get("status", "not_started"))
	if status == "not_started":
		_panel_body.add_child(_make_label("卫青：「柳正关外血狼妖与铁甲竹魔横行，少侠若能助我清剿 3 只高阶妖兽，定当重谢！」", 15, COLOR_TEXT))
		var btn := _make_button("接取任务：柳正剿妖", func(): liuzheng_accept_requested.emit())
		btn.name = "AcceptLiuzhengQuestButton"
		_panel_body.add_child(btn)
	elif status == "in_progress":
		_panel_body.add_child(_make_label("卫青：「妖兽凶悍，目前清剿进度：%d / 3 只。」" % int(lz.get("kills", 0)), 15, COLOR_TEXT))
	elif status == "completed":
		_panel_body.add_child(_make_label("卫青：「少侠神威！请收下 480 经验、1200 两银两与护身信物 [镇关玉佩]！」", 15, COLOR_ACCENT))
		var btn := _make_button("交付柳正剿妖并领奖", func(): liuzheng_turn_in_requested.emit())
		btn.name = "TurnInLiuzhengQuestButton"
		_panel_body.add_child(btn)
	else:
		_panel_body.add_child(_make_label("卫青：「柳正关防线已固若金汤，少侠可继续深入秘境首领殿！」", 15, COLOR_MUTED))


func _render_warehouse_panel(pc: PlayableCharacter) -> void:
	_panel_title.text = "泫勃钱庄仓库（随身：%d 两 | 仓库：%d 两）" % [pc.silver, pc.warehouse_silver]
	var silver_row := HBoxContainer.new()
	silver_row.add_theme_constant_override("separation", 8)
	_panel_body.add_child(silver_row)
	var dep_btn := _make_button("存入 100 两", func(): warehouse_deposit_silver_requested.emit(100))
	dep_btn.disabled = pc.silver < 100
	silver_row.add_child(dep_btn)
	var wit_btn := _make_button("取出 100 两", func(): warehouse_withdraw_silver_requested.emit(100))
	wit_btn.disabled = pc.warehouse_silver < 100
	silver_row.add_child(wit_btn)

	_panel_body.add_child(_make_label("— 仓库物品 —", 14, COLOR_ACCENT))
	if pc.warehouse_items.is_empty():
		_panel_body.add_child(_make_label("仓库暂无寄存物品。", 14, COLOR_MUTED))
	else:
		for idx: int in range(pc.warehouse_items.size()):
			var entry: Dictionary = pc.warehouse_items[idx]
			var item_def: Dictionary = PlayableCharacter.ITEM_CATALOG.get(entry["item_id"], {})
			var row := HBoxContainer.new()
			_panel_body.add_child(row)
			var lbl := _make_label("%s ×%d" % [item_def.get("name", entry["item_id"]), int(entry["quantity"])], 14, COLOR_TEXT)
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(lbl)
			var captured_idx := idx
			row.add_child(_make_button("取出 1 个", func(): warehouse_withdraw_item_requested.emit(captured_idx)))

	_panel_body.add_child(_make_label("\n— 随身背包（点击存入）—", 14, COLOR_ACCENT))
	for idx: int in range(pc.inventory.size()):
		var entry: Dictionary = pc.inventory[idx]
		var item_def: Dictionary = PlayableCharacter.ITEM_CATALOG.get(entry["item_id"], {})
		var row := HBoxContainer.new()
		_panel_body.add_child(row)
		var lbl := _make_label("%s ×%d" % [item_def.get("name", entry["item_id"]), int(entry["quantity"])], 14, COLOR_MUTED)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)
		var captured_idx := idx
		row.add_child(_make_button("存入 1 个", func(): warehouse_deposit_item_requested.emit(captured_idx)))


func _render_sect_panel(pc: PlayableCharacter) -> void:
	_panel_title.text = "门派长老 · 玄风"
	if not bool(pc.sect.get("joined", false)):
		_panel_body.add_child(_make_label("玄风：「江湖路远，独行难支。少侠可创立或加入门派，接取每日修行并兑换门派宝库秘宝。」", 15, COLOR_TEXT))
		var name_row := HBoxContainer.new()
		name_row.add_theme_constant_override("separation", 8)
		_panel_body.add_child(name_row)
		var sect_input := LineEdit.new()
		sect_input.text = "琉璃剑宗"
		sect_input.max_length = 10
		sect_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_row.add_child(sect_input)
		var join_btn := _make_button("创立并加入门派", func(): sect_join_requested.emit(sect_input.text))
		join_btn.name = "JoinSectButton"
		name_row.add_child(join_btn)
		return
	var s_rank := "内门弟子" if int(pc.sect.get("rank", 1)) >= 2 else "外门弟子"
	var contrib := int(pc.sect.get("contribution", 0))
	_panel_body.add_child(_make_label(
		"所属门派：%s  |  职位：%s\n当前门派贡献：%d 点" % [
			str(pc.sect.get("name", "")),
			s_rank,
			contrib,
		],
		15,
		COLOR_ACCENT
	))
	var d_state: String = str(pc.daily_practice.get("state", "not_started"))
	var d_kills := int(pc.daily_practice.get("kills", 0))
	_panel_body.add_child(_make_label("\n— 每日修行（击败任意 5 只妖兽，奖励 +100 贡献 / 200 经验 / 250 两）—", 14, COLOR_TEXT))
	if d_state == "not_started":
		var acc_btn := _make_button("接取每日修行", func(): daily_practice_accept_requested.emit())
		acc_btn.name = "AcceptDailyPracticeButton"
		_panel_body.add_child(acc_btn)
	elif d_state == "in_progress":
		_panel_body.add_child(_make_label("修行进度：%d / 5" % d_kills, 14, COLOR_MUTED))
	else:
		var turn_btn := _make_button("交付每日修行（领 +100 贡献）", func(): daily_practice_turn_in_requested.emit())
		turn_btn.name = "TurnInDailyPracticeButton"
		_panel_body.add_child(turn_btn)

	_panel_body.add_child(_make_label("\n— 门派宝库兑换 —", 14, COLOR_ACCENT))
	for reward in [
		["material_enhance_stone", 40],
		["stone_diamond", 60],
		["stone_cold_jade", 60],
		["armor_xuanming_robe", 180],
	]:
		var r_id: String = reward[0]
		var r_cost: int = reward[1]
		var r_def: Dictionary = PlayableCharacter.ITEM_CATALOG[r_id]
		var r_row := HBoxContainer.new()
		_panel_body.add_child(r_row)
		var r_lbl := _make_label("%s（%s）— %d 贡献" % [r_def["name"], r_def["description"], r_cost], 13, COLOR_TEXT)
		r_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		r_row.add_child(r_lbl)
		var r_btn := _make_button("兑换", func(): sect_redeem_requested.emit(r_id))
		r_btn.disabled = contrib < r_cost
		r_row.add_child(r_btn)


func _render_codex_panel(pc: PlayableCharacter) -> void:
	_panel_title.text = "江湖录 · 图鉴与成就"
	_panel_body.add_child(_make_label(
		"累计击杀：%d 只  |  最高单次伤害：%d  |  图鉴收录：%d / %d 种" % [
			pc.total_kills,
			pc.best_hit_damage,
			pc.codex_kills.size(),
			PlayableCharacter.CODEX_MONSTERS.size(),
		],
		14,
		COLOR_ACCENT
	))
	_panel_body.add_child(_make_label("\n— 妖兽图鉴 —", 14, COLOR_TEXT))
	for m_name: String in PlayableCharacter.CODEX_MONSTERS:
		var kills := int(pc.codex_kills.get(m_name, 0))
		var status_text := "已击杀 %d 只" % kills if kills > 0 else "尚未遭遇"
		_panel_body.add_child(_make_label("  • %s：%s" % [m_name, status_text], 13, COLOR_TEXT if kills > 0 else COLOR_MUTED))

	_panel_body.add_child(_make_label("\n— 成就里程碑 —", 14, COLOR_ACCENT))
	for ach: Dictionary in PlayableCharacter.ACHIEVEMENT_DEFS:
		var a_id: String = ach["id"]
		var unlocked := pc.is_achievement_unlocked(a_id)
		var claimed := a_id in pc.claimed_achievements
		var row := HBoxContainer.new()
		_panel_body.add_child(row)
		var state_tag := "已领取" if claimed else ("可领取" if unlocked else "未达成")
		var lbl := _make_label("【%s】%s（奖：%s）[%s]" % [ach["name"], ach["desc"], ach["reward_desc"], state_tag], 13, COLOR_TEXT if unlocked else COLOR_MUTED)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(lbl)
		var btn := _make_button("已领" if claimed else "领奖", func(): achievement_claim_requested.emit(a_id))
		btn.disabled = claimed or not unlocked
		row.add_child(btn)


func _on_chat_submitted(raw_text: String) -> void:
	var text := raw_text.strip_edges()
	_chat_input.clear()
	_chat_input.release_focus()
	if text.is_empty():
		return
	var channel := _chat_channel.get_item_text(_chat_channel.selected)
	chat_message_submitted.emit(channel, text)


func focus_chat() -> void:
	if _chat_input != null:
		_chat_input.grab_focus()


func is_chat_focused() -> bool:
	return _chat_input != null and _chat_input.has_focus()


func clear_log() -> void:
	_log_lines.clear()
	if _log_label != null:
		_log_label.text = ""


func _make_panel(pos: Vector2, min_size: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.position = pos
	panel.custom_minimum_size = min_size
	panel.add_theme_stylebox_override("panel", UI.box(UI.PANEL, UI.EDGE, 12))
	return panel


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl


func _make_button(text: String, on_pressed: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(68, 32)
	btn.pressed.connect(on_pressed)
	return btn


func _make_bar(fill_color: Color) -> Array:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(0, 10)
	bar.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = UI.DARK
	bg.set_corner_radius_all(3)
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	var lbl := _make_label("", 12, COLOR_MUTED)
	return [bar, lbl]


func _render_config_center_panel(pc: PlayableCharacter) -> void:
	_panel_title.text = "角色参数配置中心 (F8)"
	var cust: Dictionary = pc.customization
	var rev: int = int(cust.get("revision", 0))
	var char_id := str(pc.identity.get("character_id", ""))
	_panel_body.add_child(_make_label(
		"角色：%s | 职业：%s | 等级：%d | 配置修订：%d\nID：%s" % [
			str(pc.identity.get("name", "")), pc.class_name_cn, pc.level, rev, char_id
		],
		13, COLOR_ACCENT
	))

	var name_input := LineEdit.new()
	name_input.text = str(pc.identity.get("name", ""))
	_add_config_row("角色姓名", name_input)

	var class_opt := OptionButton.new()
	var class_ids := PlayableCharacter.IDENTITY_VALIDATOR.CLASS_IDS
	var cur_class := str(pc.identity.get("class_id", "sword"))
	for i: int in range(class_ids.size()):
		var cid: String = class_ids[i]
		class_opt.add_item(cid)
		class_opt.set_item_metadata(i, cid)
		if cid == cur_class:
			class_opt.select(i)
	_add_config_row("职业 ID (14职业)", class_opt)

	var lv_input := LineEdit.new()
	lv_input.text = str(pc.level)
	_add_config_row("等级 (1~180)", lv_input)

	var rank_input := LineEdit.new()
	rank_input.text = str(pc.rank)
	_add_config_row("转职阶数 (0~12)", rank_input)

	var route_opt := OptionButton.new()
	route_opt.add_item("未选派别", 0)
	route_opt.add_item("正派 (zheng)", 1)
	route_opt.add_item("邪派 (xie)", 2)
	route_opt.select(1 if pc.route == "zheng" else (2 if pc.route == "xie" else 0))
	_add_config_row("正邪路线", route_opt)

	var silver_input := LineEdit.new()
	silver_input.text = str(pc.silver)
	_add_config_row("随身银两", silver_input)

	var wh_silver_input := LineEdit.new()
	wh_silver_input.text = str(pc.warehouse_silver)
	_add_config_row("仓库银两", wh_silver_input)

	var merit_input := LineEdit.new()
	merit_input.text = str(pc.martial_merit)
	_add_config_row("武勋", merit_input)

	var practice_input := LineEdit.new()
	practice_input.text = str(pc.practice)
	_add_config_row("普通历练", practice_input)

	var qg_pts_input := LineEdit.new()
	qg_pts_input.text = str(pc.qigong_points)
	_add_config_row("气功点数", qg_pts_input)

	_panel_body.add_child(_make_label("属性覆盖（留空=使用规则计算值）", 14, COLOR_ACCENT))
	var calc := pc.calculated_stats()
	var exp_map: Dictionary = cust.get("explicit", {})
	var ov_inputs: Dictionary = {}
	for stat_spec: Array in [
		["max_hp", "最大生命"],
		["max_mp", "最大内力"],
		["attack", "攻击力"],
		["defense", "防御力"],
	]:
		var sk: String = stat_spec[0]
		var sl: String = stat_spec[1]
		var inp := LineEdit.new()
		inp.placeholder_text = "计算值: %d" % int(calc[sk])
		if exp_map.has(sk) and exp_map[sk] != null:
			inp.text = str(int(exp_map[sk]))
		ov_inputs[sk] = inp
		_add_config_row("%s (计算 %d)" % [sl, int(calc[sk])], inp)

	_panel_body.add_child(_make_label("物品发放（可选）", 14, COLOR_ACCENT))
	var item_opt := OptionButton.new()
	item_opt.add_item("不发放", 0)
	var item_keys := PlayableCharacter.ITEM_CATALOG.keys()
	item_keys.sort()
	for idx: int in range(item_keys.size()):
		var ik: String = str(item_keys[idx])
		var iname: String = str(PlayableCharacter.ITEM_CATALOG[ik].get("name", ik))
		item_opt.add_item("%s (%s)" % [iname, ik])
		item_opt.set_item_metadata(idx + 1, ik)
	_add_config_row("选择物品", item_opt)

	var item_qty_input := LineEdit.new()
	item_qty_input.text = "1"
	_add_config_row("发放数量", item_qty_input)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 8)
	_panel_body.add_child(action_row)
	action_row.add_child(_make_button("应用并保存", func():
		var sel_class := str(class_opt.get_item_metadata(class_opt.selected))
		var sel_route := ""
		if route_opt.selected == 1:
			sel_route = "zheng"
		elif route_opt.selected == 2:
			sel_route = "xie"
		var exp_draft: Dictionary = {}
		for sk: String in ov_inputs:
			var t := (ov_inputs[sk] as LineEdit).text.strip_edges()
			exp_draft[sk] = null if t.is_empty() else int(t)
		if not practice_input.text.is_valid_int():
			show_toast("普通历练必须为整数。")
			return
		var draft := {
			"name": name_input.text,
			"class_id": sel_class,
			"level": int(lv_input.text),
			"rank": int(rank_input.text),
			"route": sel_route,
			"silver": int(silver_input.text),
			"warehouse_silver": int(wh_silver_input.text),
			"martial_merit": int(merit_input.text),
			"practice": int(practice_input.text),
			"qigong_points": int(qg_pts_input.text),
			"explicit": exp_draft,
		}
		if item_opt.selected > 0:
			draft["grant_item_id"] = str(item_opt.get_item_metadata(item_opt.selected))
			draft["grant_item_qty"] = int(item_qty_input.text)
		customization_apply_requested.emit(draft)
	))
	action_row.add_child(_make_button("清除全部覆盖", func():
		customization_clear_overrides_requested.emit()
	))

	_panel_body.add_child(_make_label("配置方案导出 / 导入 (JSON)", 14, COLOR_ACCENT))
	var json_box := TextEdit.new()
	json_box.custom_minimum_size = Vector2(0, 110)
	json_box.text = JSON.stringify(pc.export_customization_preset(), "\t")
	_panel_body.add_child(json_box)
	var io_row := HBoxContainer.new()
	io_row.add_theme_constant_override("separation", 8)
	_panel_body.add_child(io_row)
	io_row.add_child(_make_button("刷新导出JSON", func():
		json_box.text = JSON.stringify(pc.export_customization_preset(), "\t")
	))
	io_row.add_child(_make_button("导入并应用", func():
		var parsed: Variant = JSON.parse_string(json_box.text)
		if parsed is Dictionary:
			customization_import_requested.emit(parsed)
		else:
			show_toast("JSON 格式无效，无法导入。")
	))


func _add_config_row(label_text: String, ctrl: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var lbl := _make_label(label_text, 13, COLOR_TEXT)
	lbl.custom_minimum_size = Vector2(180, 0)
	ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	row.add_child(ctrl)
	_panel_body.add_child(row)


var _lan_snapshot: Dictionary = {
	"mode": "offline",
	"room_name": "",
	"port": 24572,
	"members": {},
	"party": {"leader_id": "", "members": []},
}


func update_lan_snapshot(mode: String, room_name: String, port: int, members: Dictionary, party: Dictionary) -> void:
	_lan_snapshot = {
		"mode": mode,
		"room_name": room_name,
		"port": port,
		"members": members.duplicate(true),
		"party": party.duplicate(true),
	}


func _render_lan_panel(pc: PlayableCharacter) -> void:
	_panel_title.text = "局域网 · 组队与交易"
	if trade_session != null and trade_session.mode != "offline":
		_render_player_trade(pc)
		return
	if not pc.player_trade.pending.is_empty():
		_panel_body.add_child(_make_label("有待决交易，请由原房主重新建房，其他玩家重新加入。", 14, COLOR_ACCENT))
	var lan_mode: String = str(_lan_snapshot.get("mode", "offline"))
	if lan_mode == "offline":
		_panel_body.add_child(_make_label("当前模式：离线单人（默认端口 24572，ENet UDP）", 13, COLOR_ACCENT))
	else:
		_panel_body.add_child(_make_label(
			"当前模式：%s | 房间：%s（端口 %d）" % [
				"房主" if lan_mode == "host" else "成员",
				str(_lan_snapshot.get("room_name", "江湖侠客房")),
				int(_lan_snapshot.get("port", 24572)),
			],
			13,
			COLOR_ACCENT
		))
	var room_inp := LineEdit.new()
	room_inp.text = "江湖侠客房"
	_add_config_row("房间名称", room_inp)
	var ip_inp := LineEdit.new()
	ip_inp.text = "127.0.0.1"
	_add_config_row("房主 IP", ip_inp)
	var port_inp := LineEdit.new()
	port_inp.text = "24572"
	_add_config_row("端口", port_inp)
	var pwd_inp := LineEdit.new()
	pwd_inp.secret = true
	pwd_inp.placeholder_text = "可选口令"
	_add_config_row("房间口令", pwd_inp)
	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)
	_panel_body.add_child(btn_row)
	btn_row.add_child(_make_button("创建房间", func(): lan_host_requested.emit(room_inp.text, int(port_inp.text), pwd_inp.text)))
	btn_row.add_child(_make_button("加入房间", func(): lan_join_requested.emit(ip_inp.text, int(port_inp.text), pwd_inp.text)))
	if lan_mode != "offline":
		btn_row.add_child(_make_button("离开房间", func(): lan_leave_requested.emit()))
	btn_row.add_child(_make_button("创建队伍", func(): party_create_requested.emit()))

	# Online Members & Party Invite
	var my_cid: String = str(pc.identity.get("character_id", ""))
	var members_dict: Dictionary = _lan_snapshot.get("members", {})
	if not members_dict.is_empty():
		_panel_body.add_child(_make_label("\n— 房间在线成员（%d 人）—" % members_dict.size(), 14, COLOR_ACCENT))
		for pid: Variant in members_dict:
			var m_info: Dictionary = members_dict[pid]
			var m_row := HBoxContainer.new()
			m_row.add_theme_constant_override("separation", 8)
			_panel_body.add_child(m_row)
			var m_lbl := _make_label(
				"%s · Lv.%d [%s]" % [str(m_info.get("name", "侠客")), int(m_info.get("level", 1)), str(m_info.get("map_id", "xuanbo_world"))],
				13,
				COLOR_TEXT
			)
			m_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			m_row.add_child(m_lbl)
			if str(m_info.get("character_id", "")) != my_cid:
				var captured := m_info.duplicate(true)
				m_row.add_child(_make_button("邀请入队", func(): party_invite_requested.emit(captured)))

	# Party Roster
	var party_dict: Dictionary = _lan_snapshot.get("party", {})
	var p_members: Array = party_dict.get("members", [])
	if not p_members.is_empty():
		_panel_body.add_child(_make_label("\n— 当前队伍（%d / 6）—" % p_members.size(), 14, COLOR_ACCENT))
		var leader_id := str(party_dict.get("leader_id", ""))
		for pm: Dictionary in p_members:
			var tag := "[队长] " if str(pm.get("character_id", "")) == leader_id else ""
			_panel_body.add_child(_make_label("  • %s%s (Lv.%d)" % [tag, str(pm.get("name", "侠客")), int(pm.get("level", 1))], 13, COLOR_TEXT))
		_panel_body.add_child(_make_button("退出队伍", func(): party_leave_requested.emit()))
	_panel_body.add_child(_make_label("\n当前角色：%s (Lv.%d)" % [str(pc.identity.get("name", "侠士")), pc.level], 13, COLOR_MUTED))


func _render_player_trade(pc: PlayableCharacter) -> void:
	var me: String = pc.identity.character_id
	var t := trade_session.current
	var names := trade_session.roster
	var row := HBoxContainer.new()
	_panel_body.add_child(row)
	if t.is_empty():
		row.add_child(_make_button("离开房间", func(): lan_leave_requested.emit()))
		if trade_session.busy():
			_panel_body.add_child(_make_label("等待原房主确认上次交易，请勿重复操作。", 14, COLOR_ACCENT))
			return
		row.add_child(_make_button("创建队伍", func(): party_create_requested.emit()))
		_panel_body.add_child(_make_label("同图脱战后，靠近至 3 米内发起交易。当前房间 %d 人" % names.size(), 14, COLOR_MUTED))
		for cid: String in names:
			if cid != me:
				_panel_body.add_child(_make_button("邀请交易 · %s" % names[cid], func(): trade_session.action("invite", {"target": cid})))
		return
	var plan: Dictionary = t.plan
	var other: String = plan.ids[1] if plan.ids[0] == me else plan.ids[0]
	_panel_title.text = "与 %s 交易" % names.get(other, "离线玩家")
	if t.state == "preparing":
		_panel_body.add_child(_make_label("正在保存双方交易。若保存失败，请重连原房主。", 14, COLOR_ACCENT))
		row.add_child(_make_button("断开连接", func(): lan_leave_requested.emit()))
		return
	if t.state == "invited":
		if plan.ids[1] == me:
			row.add_child(_make_button("接受邀请", func(): trade_session.action("accept")))
		else:
			_panel_body.add_child(_make_label("等待对方接受，邀请 30 秒内有效。", 14, COLOR_MUTED))
	row.add_child(_make_button("取消交易", func(): trade_session.action("cancel")))
	if t.state == "invited":
		return
	for cid: String in [me, other]:
		var offer: Dictionary = plan.offers[cid]
		var status := "已确认" if cid in t.confirmed else ("已锁定" if cid in t.locked else "报价中")
		var details := PackedStringArray(["%d 两" % offer.silver])
		for item: String in offer.items:
			details.append("%s × %d" % [PlayableCharacter.ITEM_CATALOG[item].name, offer.items[item]])
		var line := _make_label("%s  ·  %s    %s" % ["送出" if cid == me else "收到", status, "，".join(details)], 15, COLOR_TEXT)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_panel_body.add_child(line)
	if not t.locked.is_empty():
		row.add_child(_make_button("解锁重报", func(): trade_session.action("unlock")))
	if t.state == "reviewing":
		var gift: bool = plan.offers.values().any(func(o: Dictionary): return o.silver == 0 and o.items.is_empty())
		_panel_body.add_child(_make_label("%s · 税费 0 两 · 成交后 %d 两，材料包 %d / 60 格" % ["单向赠予" if gift else "交换", plan.after[me].silver, plan.after[me].slots], 14, COLOR_ACCENT))
		if me not in t.confirmed:
			row.add_child(_make_button("确认成交", func(): trade_session.action("confirm")))
		return
	if me not in t.locked:
		row.add_child(_make_button("锁定已提交报价", func(): trade_session.action("lock")))
	if not t.locked.is_empty():
		return
	_panel_body.add_child(_make_label("最多 8 种材料。先提交报价，再锁定。留空可接受赠予。", 13, COLOR_MUTED))
	var fields := {}
	var silver := LineEdit.new()
	silver.text = str(plan.offers[me].silver)
	_add_config_row("银两（持有 %d）" % pc.silver, silver)
	for item: String in plan.before[me].stock:
		var input := LineEdit.new()
		input.text = str(plan.offers[me].items.get(item, 0))
		fields[item] = input
		_add_config_row("%s（%d）" % [PlayableCharacter.ITEM_CATALOG[item].name, plan.before[me].stock[item]], input)
	_panel_body.add_child(_make_button("提交报价", func():
		var items := {}
		for key: String in fields:
			var text: String = fields[key].text.strip_edges()
			if not text.is_valid_int() or text.length() > 4:
				show_toast("材料数量须为 0 到 9999 的整数。")
				return
			if int(text) != 0:
				items[key] = int(text)
		if not silver.text.is_valid_int() or silver.text.length() > 16:
			show_toast("请输入有效的银两整数。")
			return
		trade_session.action("offer", {"silver": int(silver.text), "items": items})
	))
