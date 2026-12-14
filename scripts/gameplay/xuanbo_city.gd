extends Control

signal exit_requested
signal settings_requested

const PORTRAIT := preload("res://scripts/character_portrait.gd")
const BACKGROUND_PATH := "res://assets/images/xuanbo_dusk.png"
const UI := preload("res://scripts/dusk_theme.gd")
const CHARACTER_PREVIEW := preload("res://scripts/character_preview.gd")
const LEGACY_VIEW := preload("res://scripts/legacy_character_view.gd")

const TEXT := UI.TEXT
const MUTED := UI.MUTED
const ACCENT := UI.GOLD

var profile_name: String
var saved_selection: Dictionary
var _saved_panels: Dictionary
var _overlay: PanelContainer
var _overlay_title: Label
var _overlay_body: RichTextLabel
var _model_pivot: Node3D
var _preview: CHARACTER_PREVIEW
var _character_status: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UI.make(16)
	_build_scene()
	if not saved_selection.is_empty():
		_saved_panels = LEGACY_VIEW.panels(saved_selection["character"], saved_selection["creation"])
		_character_status.text = "旧版只读 · %s" % saved_selection["character"]["identity"]["name"]
		_on_action("character")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("close_or_pause") and _overlay.visible:
		_overlay.hide()
		get_viewport().set_input_as_handled()
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	for action: String in ["character", "inventory", "skills", "quests"]:
		if event.is_action_pressed("open_" + action):
			_on_action(action)
			get_viewport().set_input_as_handled()
			return


func _build_scene() -> void:
	var background := TextureRect.new()
	background.name = "XuanboBackground"
	background.texture = load(BACKGROUND_PATH)
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	_build_character()
	_build_hud()
	_build_overlay()


func _build_character() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var portrait := PORTRAIT.new("male")
	portrait.name = "CharacterPortrait"
	portrait.hide()
	portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	portrait.anchor_left = 0.25
	portrait.anchor_right = 0.85
	add_child(portrait)
	_model_pivot = portrait.pivot


func _build_hud() -> void:
	var top_left := _panel(Vector2(24, 22), Vector2(310, 86))
	top_left.name = "PlayerStatus"
	var status := VBoxContainer.new()
	status.add_theme_constant_override("separation", 5)
	top_left.add_child(status)
	var title := _label("泫勃派预览" if profile_name.is_empty() else "档案 · " + profile_name, 20, TEXT)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.tooltip_text = title.text
	title.mouse_filter = Control.MOUSE_FILTER_PASS
	status.add_child(title)
	_character_status = _label("角色尚未载入  |  不保存进度", 15, ACCENT)
	_character_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status.add_child(_character_status)

	var right := VBoxContainer.new()
	right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	right.position = Vector2(-216, 22)
	right.custom_minimum_size.x = 192
	right.add_theme_constant_override("separation", 7)
	right.z_index = 3
	add_child(right)
	var map_button := _button("世界地图", "world_map")
	map_button.custom_minimum_size.y = 44
	right.add_child(map_button)
	var portrait := get_node_or_null("CharacterPortrait") as PORTRAIT
	if portrait != null:
		var toggle := _button("查看模型", "")
		toggle.toggle_mode = true
		toggle.toggled.connect(portrait.switch_view.bind(toggle, get_node("XuanboBackground"), BACKGROUND_PATH))
		right.add_child(toggle)

	var quick_menu := HBoxContainer.new()
	quick_menu.set_anchors_preset(Control.PRESET_TOP_LEFT)
	quick_menu.position = Vector2(24, 158)
	quick_menu.add_theme_constant_override("separation", 6)
	quick_menu.z_index = 3
	add_child(quick_menu)
	for item in [["背包", "inventory"], ["角色", "character"], ["武学", "skills"], ["任务", "quests"]]:
		quick_menu.add_child(_button(item[0], item[1]))
	if not saved_selection.is_empty():
		quick_menu.add_child(_button("历程", "history"))

	var shop_menu := VBoxContainer.new()
	shop_menu.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	shop_menu.position = Vector2(-164, -74)
	shop_menu.custom_minimum_size.x = 140
	shop_menu.add_theme_constant_override("separation", 8)
	shop_menu.z_index = 3
	add_child(shop_menu)
	shop_menu.add_child(_button("补给商", "official_shop"))
	shop_menu.add_child(_button("交易市场", "market"))
	shop_menu.add_child(_button("铁匠铺", "blacksmith"))

	var chat := _panel(Vector2.ZERO, Vector2(348, 84))
	chat.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	chat.position = Vector2(24, -108)
	chat.name = "ChatPanel"
	var chat_text := _label("C 试配角色    B 初装    K 武学    T 任务\n预览不会保存进度。", 15, TEXT)
	if not saved_selection.is_empty():
		chat_text.text = "C 角色    B 背包    K 武学    T 主线\n旧版只读，点击历程查看操作记录。"
	chat.add_child(chat_text)

	var footer := HBoxContainer.new()
	footer.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	footer.position = Vector2(-208, -68)
	footer.add_theme_constant_override("separation", 8)
	footer.z_index = 3
	add_child(footer)
	footer.add_child(_button("设置", "settings"))
	footer.add_child(_button("返回档案", "return"))


func _build_overlay() -> void:
	_overlay = _panel(Vector2.ZERO, Vector2(620, 470))
	_overlay.name = "GamePanel"
	_overlay.size = _overlay.custom_minimum_size
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	_overlay.z_index = 8
	_overlay.visible = false
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	_overlay.add_child(content)
	var heading_row := HBoxContainer.new()
	content.add_child(heading_row)
	_overlay_title = _label("", 24, TEXT)
	_overlay_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading_row.add_child(_overlay_title)
	var close := _button("关闭", "")
	close.pressed.connect(_overlay.hide)
	heading_row.add_child(close)
	_overlay_body = RichTextLabel.new()
	_overlay_body.bbcode_enabled = saved_selection.is_empty()
	_overlay_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_overlay_body.add_theme_color_override("default_color", MUTED)
	content.add_child(_overlay_body)


func _panel(position: Vector2, size: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.position = position
	panel.custom_minimum_size = size
	add_child(panel)
	return panel


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _button(text: String, action: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(88, 44)
	if not action.is_empty():
		button.pressed.connect(_on_action.bind(action))
	return button


func _on_action(action: String) -> void:
	if not saved_selection.is_empty() and LEGACY_VIEW.TITLES.has(action):
		if not _saved_panels["ok"]:
			_open_panel("旧档读取失败", _saved_panels["error"])
			return
		_open_panel(LEGACY_VIEW.TITLES[action] + " · 只读", _saved_panels[action])
		return
	match action:
		"return":
			exit_requested.emit()
		"world_map":
			_open_panel("世界地图", "[color=#ffdaa1]泫勃派[/color] · 当前所在\n\n当前可见：泫勃派城区。此处为安全据点。\n\n区域切换会在地图内容制作并接入后开放。")
		"character":
			_open_character_preview()
		"inventory", "skills", "quests":
			if _preview == null or _preview.selection.is_empty():
				_open_character_preview()
				return
			var titles := {"inventory": "背包预览", "skills": "武学预览", "quests": "任务预览"}
			_open_panel(titles[action], _preview.panel_text(action))
		"official_shop":
			_open_panel("泫勃派补给商", "官方商店商品与价格配置尚未接入。\n不会展示虚构库存或余额。")
		"market":
			_open_panel("交易市场", "当前世界没有可验证的玩家挂单。市场交易接口尚未接入。")
		"blacksmith":
			_open_panel("泫勃派铁匠", "装备强化和修理服务尚未接入。")
		"settings":
			settings_requested.emit()


func _open_character_preview() -> void:
	if _preview == null:
		_preview = CHARACTER_PREVIEW.new()
		var result := _preview.configure()
		if not result["ok"]:
			_preview.free()
			_preview = null
			_open_panel("无法预览角色", result["error"])
			return
		_overlay_body.get_parent().add_child(_preview)
		_preview.applied.connect(_on_preview_applied)
	_overlay_title.text = "角色试配"
	_overlay_body.hide()
	_preview.show()
	_overlay.show()


func _on_preview_applied(summary: String) -> void:
	_character_status.text = "预览 · " + summary
	_overlay.hide()


func _open_panel(title: String, body: String) -> void:
	if _preview != null:
		_preview.hide()
	_overlay_body.show()
	_overlay_title.text = title
	_overlay_body.text = body
	_overlay_body.scroll_to_line(0)
	_overlay.show()
