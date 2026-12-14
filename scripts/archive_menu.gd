extends Control

signal practice_requested
signal city_requested(profile_name: String, selection: Dictionary)
signal world_requested(
	profile_id: String,
	profile_name: String,
	revision: int,
	character_record: Dictionary,
	repository: RefCounted
)
signal quit_requested
signal session_settings_changed(settings: Dictionary)

const ARCHIVE_REPOSITORY: Script = preload("res://scripts/archive_repository.gd")
const PORTRAIT := preload("res://scripts/character_portrait.gd")
const UI := preload("res://scripts/dusk_theme.gd")
const BACKGROUND_PATH := "res://assets/images/cloud_sea.png"
const COLOR_TEXT := UI.TEXT
const COLOR_MUTED := UI.MUTED
const COLOR_ACCENT := UI.GOLD
const COLOR_ERROR := UI.ROSE

var _repository: RefCounted
var _profile_list: VBoxContainer
var _name_input: LineEdit
var _create_button: Button
var _migrate_button: Button
var _status: Label
var _capacity_label: Label
var _model_pivot: Node3D
var _rename_dialog: ConfirmationDialog
var _rename_input: LineEdit
var _rename_profile_id: String = ""
var _rename_expected_name: String = ""
var _rename_expected_revision: int = 0
var _delete_dialog: ConfirmationDialog
var _delete_summary: Label
var _delete_input: LineEdit
var _delete_profile_id: String = ""
var _delete_expected_name: String = ""
var _delete_expected_revision: int = 0
var _all_profiles_valid: bool = false
var _profiles_directory: String = ""
var _map_overlay: Control
var _settings_dialog: ConfirmationDialog
var _settings_note: Label
var _quit_dialog: ConfirmationDialog
var _settings_values: Dictionary = {}
var _confirmed_settings: Dictionary = {}
var _settings_controls: Dictionary = {}
var _settings_apply_generation: int = 0
var _settings_profile_id: String = ""
var _settings_profile_name: String = ""
var _settings_profile_revision: int = 0
var _create_char_dialog: ConfirmationDialog
var _create_char_name: LineEdit
var _create_char_class: OptionButton
var _create_char_body: OptionButton
var _create_char_portrait: TextureRect
var _create_char_error: Label
var _create_char_existing_box: VBoxContainer
var _create_char_profile_id: String = ""
var _create_char_profile_revision: int = 0


func _init(profiles_directory: String = "") -> void:
	_profiles_directory = profiles_directory


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_repository = ARCHIVE_REPOSITORY.new(_profiles_directory)
	theme = UI.make(18)
	_build_layout()
	_refresh_profiles()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _map_overlay != null and _map_overlay.visible:
		_map_overlay.hide()
		get_viewport().set_input_as_handled()


func _build_layout() -> void:
	_build_valley_background()

	var columns: HBoxContainer = HBoxContainer.new()
	columns.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	columns.add_theme_constant_override("separation", 0)
	add_child(columns)

	var left_column: MarginContainer = MarginContainer.new()
	left_column.custom_minimum_size = Vector2(640.0, 0.0)
	left_column.size_flags_horizontal = Control.SIZE_FILL
	left_column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	left_column.custom_minimum_size.y = 720
	left_column.add_theme_constant_override("margin_left", 46)
	left_column.add_theme_constant_override("margin_top", 28)
	left_column.add_theme_constant_override("margin_right", 26)
	left_column.add_theme_constant_override("margin_bottom", 28)
	columns.add_child(left_column)

	var content: VBoxContainer = VBoxContainer.new()
	content.add_theme_constant_override("separation", 9)
	left_column.add_child(content)

	var brand: Label = Label.new()
	brand.text = "SoloRxjh"
	brand.add_theme_font_size_override("font_size", 46)
	brand.add_theme_color_override("font_color", UI.GOLD)
	content.add_child(brand)

	var tagline: Label = Label.new()
	tagline.text = "热血江湖    ·    单机角色扮演"
	tagline.add_theme_font_size_override("font_size", 16)
	tagline.add_theme_color_override("font_color", UI.MUTED)
	content.add_child(tagline)

	var divider: ColorRect = ColorRect.new()
	divider.color = UI.EDGE
	divider.custom_minimum_size = Vector2(0.0, 1.0)
	content.add_child(divider)

	var section_heading: Label = Label.new()
	section_heading.text = "本地档案"
	section_heading.add_theme_font_size_override("font_size", 24)
	section_heading.add_theme_color_override("font_color", COLOR_TEXT)
	var section_heading_row: HBoxContainer = HBoxContainer.new()
	section_heading_row.add_child(section_heading)
	_capacity_label = Label.new()
	_capacity_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_capacity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_capacity_label.add_theme_font_size_override("font_size", 15)
	_capacity_label.add_theme_color_override("font_color", COLOR_MUTED)
	section_heading_row.add_child(_capacity_label)
	content.add_child(section_heading_row)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0.0, 172.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)

	_profile_list = VBoxContainer.new()
	_profile_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_profile_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_profile_list)

	var create_heading: Label = Label.new()
	create_heading.text = "新建档案"
	create_heading.add_theme_font_size_override("font_size", 20)
	create_heading.add_theme_color_override("font_color", COLOR_TEXT)
	content.add_child(create_heading)

	var form: HBoxContainer = HBoxContainer.new()
	form.add_theme_constant_override("separation", 8)
	content.add_child(form)

	_name_input = LineEdit.new()
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_input.custom_minimum_size = Vector2(0.0, 48.0)
	_name_input.max_length = 16
	_name_input.placeholder_text = "档案名称（2～16个字符）"
	_name_input.text_submitted.connect(_on_name_submitted)
	form.add_child(_name_input)

	_create_button = _make_button("新建", true)
	_create_button.pressed.connect(_on_create_pressed)
	form.add_child(_create_button)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(0.0, 42.0)
	_status.add_theme_color_override("font_color", COLOR_MUTED)
	content.add_child(_status)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	content.add_child(actions)
	var city_button := _make_button("泫勃派预览", true)
	city_button.name = "CityButton"
	city_button.pressed.connect(city_requested.emit.bind("", {}))
	actions.add_child(city_button)
	var practice_button := _make_button("演练场", false)
	practice_button.name = "PracticeButton"
	practice_button.pressed.connect(practice_requested.emit)
	actions.add_child(practice_button)
	var settings_button: Button = _make_button("本次设置", false)
	settings_button.pressed.connect(_on_settings_pressed)
	actions.add_child(settings_button)
	var quit_button: Button = _make_button("退出游戏", false)
	quit_button.name = "QuitButton"
	quit_button.pressed.connect(_on_quit_pressed)
	actions.add_child(quit_button)
	_migrate_button = _make_button("迁移旧档", false)
	_migrate_button.name = "MigrateLegacyButton"
	_migrate_button.visible = false
	_migrate_button.pressed.connect(_on_migrate_legacy_pressed)
	actions.add_child(_migrate_button)
	for button: Button in actions.get_children():
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var image_column: Control = Control.new()
	image_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(image_column)
	_build_character_view(image_column)
	_build_map_overlay()
	_build_rename_dialog()
	_build_delete_dialog()
	_build_settings_dialog()
	_build_quit_dialog()
	_build_create_character_dialog()


func _build_valley_background() -> void:
	var texture: Texture2D = load(BACKGROUND_PATH) as Texture2D
	if texture == null:
		push_error("无法加载正式主菜单背景：%s" % BACKGROUND_PATH)
		return
	var background: TextureRect = TextureRect.new()
	background.name = "MenuBackground"
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.texture = texture
	background.z_index = -2
	add_child(background)

	var wash := GradientTexture2D.new()
	wash.gradient = Gradient.new()
	wash.gradient.offsets = PackedFloat32Array([0, 0.37, 0.6, 1])
	wash.gradient.colors = PackedColorArray([
		Color("#061127b8"), Color("#101a307a"), Color.TRANSPARENT, Color.TRANSPARENT
	])
	wash.fill_to = Vector2.RIGHT
	var shade := TextureRect.new()
	shade.texture = wash
	shade.name = "MenuBackgroundShade"
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.z_index = -1
	add_child(shade)


func _build_map_overlay() -> void:
	_map_overlay = Control.new()
	_map_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map_overlay.visible = false
	_map_overlay.z_index = 4
	add_child(_map_overlay)

	var backdrop: ColorRect = ColorRect.new()
	var scenery := TextureRect.new()
	scenery.texture = load("res://assets/images/dusk_panorama.png")
	scenery.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scenery.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	scenery.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map_overlay.add_child(scenery)
	backdrop.color = Color("#08152cd0")
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map_overlay.add_child(backdrop)

	var map: Control = Control.new()
	map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map.offset_left = 80.0
	map.offset_top = 72.0
	map.offset_right = -80.0
	map.offset_bottom = -72.0
	map.draw.connect(_draw_region_map.bind(map))
	_map_overlay.add_child(map)

	var heading: Label = Label.new()
	heading.text = "千竹岭"
	heading.position = Vector2(112.0, 80.0)
	heading.add_theme_font_size_override("font_size", 30)
	_map_overlay.add_child(heading)

	var description: Label = Label.new()
	description.text = "泫勃派外郊 · 竹林山径"
	description.position = Vector2(112.0, 124.0)
	description.add_theme_color_override("font_color", COLOR_MUTED)
	_map_overlay.add_child(description)

	var close_button: Button = _make_button("返回", false)
	close_button.position = Vector2(112.0, 168.0)
	close_button.pressed.connect(_map_overlay.hide)
	_map_overlay.add_child(close_button)

	var map_button: Button = _make_button("查看地图", false)
	map_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	map_button.offset_left = -150
	map_button.offset_top = 36
	map_button.size = map_button.custom_minimum_size
	map_button.z_index = 2
	map_button.pressed.connect(_map_overlay.show)
	add_child(map_button)


func _draw_region_map(map: Control) -> void:
	var size: Vector2 = map.size
	var origin: Vector2 = Vector2(size.x * 0.12, size.y * 0.2)
	var route: PackedVector2Array = PackedVector2Array([
		origin + Vector2(size.x * 0.08, size.y * 0.66),
		origin + Vector2(size.x * 0.23, size.y * 0.54),
		origin + Vector2(size.x * 0.39, size.y * 0.61),
		origin + Vector2(size.x * 0.54, size.y * 0.38),
		origin + Vector2(size.x * 0.66, size.y * 0.42),
		origin + Vector2(size.x * 0.78, size.y * 0.18),
	])
	map.draw_polyline(route, UI.GOLD, 3.0, true)
	var font: Font = theme.default_font
	var places: Array[Dictionary] = [
		{"name": "泫勃派", "at": route[0], "color": Color("#aecaff")},
		{"name": "竹桥", "at": route[1], "color": Color("#c4b17f")},
		{"name": "竹林营地", "at": route[2], "color": Color("#d28d67")},
		{"name": "千竹岭", "at": route[3], "color": Color("#aecaff")},
		{"name": "巡山小径", "at": route[4], "color": Color("#c4b17f")},
		{"name": "琉璃剑宗", "at": route[5], "color": Color("#d1c18d")},
	]
	for place: Dictionary in places:
		var point: Vector2 = place["at"]
		map.draw_circle(point, 9.0, place["color"])
		map.draw_arc(point, 13.0, 0.0, TAU, 32, Color("#e5e7d8"), 1.5, true)
		map.draw_string(font, point + Vector2(17.0, 6.0), place["name"], HORIZONTAL_ALIGNMENT_LEFT, -1.0, 19, COLOR_TEXT)
	map.draw_string(font, Vector2(size.x * 0.67, size.y * 0.83), "溪流", HORIZONTAL_ALIGNMENT_CENTER, -1.0, 16, Color("#82b7bb"))


func _dialog_note(content: VBoxContainer, text: String) -> Label:
	var note := Label.new()
	note.custom_minimum_size.x = 480
	note.text = text
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_color_override("font_color", COLOR_MUTED)
	content.add_child(note)
	return note


func _build_rename_dialog() -> void:
	_rename_dialog = ConfirmationDialog.new()
	_rename_dialog.title = "更改档案名称"
	_rename_dialog.get_cancel_button().text = "取消"
	_rename_dialog.confirmed.connect(_on_rename_confirmed)
	add_child(_rename_dialog)

	var content: VBoxContainer = VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	_rename_dialog.add_child(content)
	_dialog_note(content, "新名称将立即保存。")

	_rename_input = LineEdit.new()
	_rename_input.custom_minimum_size = Vector2(440.0, 44.0)
	_rename_input.max_length = 16
	_rename_input.placeholder_text = "2～16个字符"
	content.add_child(_rename_input)

	_rename_dialog.get_ok_button().text = "保存"


func _build_delete_dialog() -> void:
	_delete_dialog = ConfirmationDialog.new()
	_delete_dialog.title = "永久删除档案"
	_delete_dialog.get_cancel_button().text = "取消"
	_delete_dialog.confirmed.connect(_on_delete_confirmed)
	_delete_dialog.canceled.connect(_clear_delete_confirmation)
	add_child(_delete_dialog)

	var content: VBoxContainer = VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	_delete_dialog.add_child(content)
	_dialog_note(content, "此操作不可撤销。请输入完整档案名称确认。")

	_delete_summary = Label.new()
	_delete_summary.custom_minimum_size.x = 520
	_delete_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_delete_summary)

	_delete_input = LineEdit.new()
	_delete_input.custom_minimum_size = Vector2(440.0, 44.0)
	_delete_input.max_length = 32
	_delete_input.placeholder_text = "完整档案名称"
	_delete_input.text_changed.connect(_on_delete_input_changed)
	content.add_child(_delete_input)

	_delete_dialog.get_ok_button().text = "永久删除"
	_delete_dialog.get_ok_button().disabled = true


func _build_settings_dialog() -> void:
	_settings_dialog = ConfirmationDialog.new()
	_settings_dialog.title = "设置"
	_settings_dialog.dialog_hide_on_ok = false
	_settings_dialog.get_ok_button().text = "应用"
	_settings_dialog.get_cancel_button().text = "取消"
	_settings_dialog.confirmed.connect(_on_settings_confirmed)
	_settings_dialog.canceled.connect(_on_settings_cancelled)
	var content: VBoxContainer = VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	_settings_dialog.add_child(content)
	_settings_note = _dialog_note(content, "")

	var volume_labels: Array[String] = ["主音量", "音乐音量", "音效音量", "界面音量"]
	var volume_keys: Array[String] = [
		"master_volume", "music_volume", "sfx_volume", "ui_volume",
	]
	for index: int in range(volume_keys.size()):
		var row: HBoxContainer = HBoxContainer.new()
		content.add_child(row)
		var label: Label = Label.new()
		label.text = volume_labels[index]
		label.custom_minimum_size.x = 112.0
		row.add_child(label)
		var slider: HSlider = HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.01
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(slider)
		var value_label: Label = Label.new()
		value_label.custom_minimum_size.x = 48.0
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value_label)
		_settings_controls[volume_keys[index]] = [slider, value_label]

	_add_settings_option(
		content,
		"镜头距离",
		"camera_distance",
		[3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0, 11.0, 12.0],
		["3米", "4米", "5米", "6米", "7米", "8米", "9米", "10米", "11米", "12米"]
	)
	_add_settings_option(
		content,
		"窗口模式",
		"window_mode",
		["windowed", "borderless_fullscreen"],
		["窗口", "无边框全屏"]
	)
	_add_settings_option(
		content,
		"窗口分辨率",
		"window_resolution",
		[[1280, 720], [1600, 900], [1920, 1080], [2560, 1440]],
		["1280 × 720", "1600 × 900", "1920 × 1080", "2560 × 1440"]
	)
	_add_settings_option(
		content,
		"画质",
		"graphics_preset",
		["low", "medium", "high"],
		["低", "中", "高"]
	)
	_add_settings_option(
		content,
		"垂直同步",
		"vsync_enabled",
		[true, false],
		["开启", "关闭"]
	)
	add_child(_settings_dialog)


func _build_quit_dialog() -> void:
	_quit_dialog = ConfirmationDialog.new()
	_quit_dialog.name = "QuitDialog"
	_quit_dialog.title = "退出游戏"
	_quit_dialog.dialog_text = "确定退出 SoloRxjh？"
	_quit_dialog.get_ok_button().text = "退出"
	_quit_dialog.get_cancel_button().text = "继续游戏"
	_quit_dialog.confirmed.connect(_on_quit_confirmed)
	add_child(_quit_dialog)


func _build_create_character_dialog() -> void:
	_create_char_dialog = ConfirmationDialog.new()
	_create_char_dialog.name = "CreateCharacterDialog"
	_create_char_dialog.title = "创建角色"
	_create_char_dialog.dialog_hide_on_ok = false
	_create_char_dialog.get_ok_button().text = "创建并进入江湖"
	_create_char_dialog.get_cancel_button().text = "取消"
	_create_char_dialog.confirmed.connect(_on_create_character_confirmed)
	var layout := HBoxContainer.new()
	layout.add_theme_constant_override("separation", 20)
	_create_char_dialog.add_child(layout)
	_create_char_portrait = TextureRect.new()
	_create_char_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_create_char_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_create_char_portrait.custom_minimum_size = Vector2(208, 260)
	_create_char_portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	layout.add_child(_create_char_portrait)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_child(content)

	var name_row := HBoxContainer.new()
	content.add_child(name_row)
	var name_label := Label.new()
	name_label.text = "角色姓名"
	name_label.custom_minimum_size.x = 96.0
	name_row.add_child(name_label)
	_create_char_name = LineEdit.new()
	_create_char_name.placeholder_text = "2～12个字符（例如：清风）"
	_create_char_name.max_length = 12
	_create_char_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(_create_char_name)

	var class_row := HBoxContainer.new()
	content.add_child(class_row)
	var class_label := Label.new()
	class_label.text = "选择职业"
	class_label.custom_minimum_size.x = 96.0
	class_row.add_child(class_label)
	_create_char_class = OptionButton.new()
	_create_char_class.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var class_options := [
		["sword", "剑客（推荐）"],
		["blade", "刀客"],
		["spear", "枪客"],
		["physician", "医师"],
		["archer", "弓手"],
		["assassin", "刺客"],
		["musician", "乐师"],
		["fighter", "格斗家"],
		["han_feiguan", "韩飞官"],
		["tan_hualing", "谭花灵"],
		["mei_liuzhen", "梅柳真"],
		["lu_fenglang", "卢风郎（限男侠）"],
		["dongling_shennv", "东陵神女（限女侠）"],
		["zhen_fengbai", "甄凤柏（限男侠）"],
	]
	for idx: int in range(class_options.size()):
		_create_char_class.add_item(class_options[idx][1])
		_create_char_class.set_item_metadata(idx, class_options[idx][0])
	_create_char_class.item_selected.connect(_on_create_char_class_selected)
	class_row.add_child(_create_char_class)

	var body_row := HBoxContainer.new()
	content.add_child(body_row)
	var body_label := Label.new()
	body_label.text = "角色体型"
	body_label.custom_minimum_size.x = 96.0
	body_row.add_child(body_label)
	_create_char_body = OptionButton.new()
	_create_char_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_create_char_body.add_item("男侠")
	_create_char_body.set_item_metadata(0, "male")
	_create_char_body.add_item("女侠")
	_create_char_body.set_item_metadata(1, "female")
	_create_char_body.item_selected.connect(_set_creation_portrait)
	body_row.add_child(_create_char_body)

	_create_char_error = Label.new()
	_create_char_error.add_theme_color_override("font_color", COLOR_ERROR)
	_create_char_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_create_char_error.custom_minimum_size.x = 440
	content.add_child(_create_char_error)

	_create_char_existing_box = VBoxContainer.new()
	_create_char_existing_box.add_theme_constant_override("separation", 6)
	content.add_child(_create_char_existing_box)
	add_child(_create_char_dialog)


func _set_creation_portrait(index: int) -> void:
	_create_char_portrait.texture = PORTRAIT.face(_create_char_body.get_item_metadata(index))


func _on_quit_pressed() -> void:
	_quit_dialog.popup_centered()


func _on_quit_confirmed() -> void:
	quit_requested.emit()


func _on_migrate_legacy_pressed() -> void:
	var catalog: Dictionary = _repository.list_profiles()
	if not catalog.get("ok", false):
		return
	var legacy: Dictionary = {}
	for p: Dictionary in catalog.get("profiles", []):
		if p.get("valid", false) and p.get("read_only", false):
			legacy = p
			break
	if legacy.is_empty():
		_status.text = "没有可迁移的旧版档案。"
		_status.add_theme_color_override("font_color", COLOR_ERROR)
		return
	var base_name: String = str(legacy.get("profile_name", "旧版")).substr(0, 12)
	var target_name := "%s·新档" % base_name
	var res: Dictionary = _repository.import_legacy_profile(legacy["profile_id"], target_name)
	_refresh_profiles(true)
	if not res.get("ok", false):
		_status.text = res.get("error", "旧档迁移失败")
		_status.add_theme_color_override("font_color", COLOR_ERROR)
		return
	_status.text = "已无损迁移旧档至：%s（原旧档保持只读未改动）" % res["profile"]["profile_name"]
	_status.add_theme_color_override("font_color", COLOR_ACCENT)


func _add_settings_option(
	content: VBoxContainer,
	label_text: String,
	key: String,
	values: Array,
	display_values: Array
) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	content.add_child(row)
	var label: Label = Label.new()
	label.text = label_text
	label.custom_minimum_size.x = 112.0
	row.add_child(label)
	var option: OptionButton = OptionButton.new()
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for index: int in range(values.size()):
		option.add_item(str(display_values[index]))
	option.set_meta("setting_values", values)
	option.item_selected.connect(_on_settings_option_selected.bind(key))
	row.add_child(option)
	_settings_controls[key] = option


func _on_settings_pressed() -> void:
	_settings_profile_id = ""
	_settings_profile_name = ""
	_settings_profile_revision = 0
	_settings_note.text = "应用后立即生效，新建的档案会保存这些设置。"
	if _confirmed_settings.is_empty():
		_confirmed_settings = SettingsRuntime.default_settings()
		if _confirmed_settings.is_empty():
			show_settings_error("无法读取本次会话设置默认值。")
			return
	_settings_values = _confirmed_settings.duplicate(true)
	_populate_settings_dialog()
	_settings_dialog.popup_centered(Vector2i(620, 580))


func _on_profile_settings_pressed(
		profile_id: String,
		profile_name: String,
		profile_revision: int,
		settings: Dictionary
) -> void:
	_settings_profile_id = profile_id
	_settings_profile_name = profile_name
	_settings_profile_revision = profile_revision
	_settings_note.text = "应用后立即生效，并保存到此档案。"
	_settings_values = settings.duplicate(true)
	_populate_settings_dialog()
	_settings_dialog.popup_centered(Vector2i(620, 580))


func _populate_settings_dialog() -> void:
	_settings_note.add_theme_color_override("font_color", COLOR_MUTED)
	for key: String in _settings_controls:
		var control: Variant = _settings_controls[key]
		if key in ["master_volume", "music_volume", "sfx_volume", "ui_volume"]:
			var pair: Array = control
			var slider: HSlider = pair[0]
			var value_label: Label = pair[1]
			slider.set_value_no_signal(float(_settings_values[key]))
			value_label.text = "%d%%" % roundi(slider.value * 100.0)
			var callback: Callable = _on_volume_changed.bind(key, value_label)
			if not slider.value_changed.is_connected(callback):
				slider.value_changed.connect(callback)
		elif key != "window_resolution":
			var option: OptionButton = control
			var values: Array = option.get_meta("setting_values")
			var index := values.find(_settings_values[key])
			option.select(index)
			if key == "camera_distance" and index == -1:
				option.text = "%s米" % _settings_values[key]
	_update_resolution_control()


func _update_resolution_control() -> void:
	var option: OptionButton = _settings_controls["window_resolution"]
	option.disabled = _settings_values["window_mode"] == "borderless_fullscreen"
	if option.disabled:
		var desktop := DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())
		option.select(-1)
		option.text = "%d × %d（桌面）" % [desktop.x, desktop.y]
	else:
		var values: Array = option.get_meta("setting_values")
		option.select(values.find(_settings_values["window_resolution"]))


func _on_volume_changed(value: float, key: String, value_label: Label) -> void:
	_settings_values[key] = value
	value_label.text = "%d%%" % roundi(value * 100.0)


func _on_settings_option_selected(index: int, key: String) -> void:
	var option: OptionButton = _settings_controls[key]
	var values: Array = option.get_meta("setting_values")
	_settings_values[key] = (
		values[index].duplicate(true)
		if values[index] is Array
		else values[index]
	)
	if key == "window_mode":
		_update_resolution_control()


func _on_settings_confirmed() -> void:
	var candidate: Dictionary = _settings_values.duplicate(true)
	if not _apply_settings(candidate):
		return
	_settings_dialog.hide()
	if _settings_profile_id.is_empty():
		return

	var result: Dictionary = _repository.save_profile_settings(
		_settings_profile_id,
		_settings_profile_revision,
		candidate
	)
	if not result.get("ok", false):
		_status.text = "设置已应用到本次会话，但档案保存失败：%s" % result.get(
			"error",
			"未知错误"
		)
		_status.add_theme_color_override("font_color", COLOR_ERROR)
	elif not str(result.get("warning", "")).is_empty():
		_status.text = result["warning"]
		_status.add_theme_color_override("font_color", COLOR_ERROR)
	else:
		_status.text = (
			"档案设置已保存：%s" % _settings_profile_name
			if result.get("changed", false)
			else "档案设置没有变化：%s" % _settings_profile_name
		)
		_status.add_theme_color_override("font_color", COLOR_ACCENT)
	_refresh_profiles(true)
	_settings_profile_id = ""
	_settings_profile_name = ""
	_settings_profile_revision = 0


func _on_settings_cancelled() -> void:
	_settings_profile_id = ""
	_settings_profile_name = ""
	_settings_profile_revision = 0
	_settings_values = _confirmed_settings.duplicate(true)


func _apply_settings(settings: Dictionary) -> bool:
	var generation := _settings_apply_generation
	session_settings_changed.emit(settings)
	return _settings_apply_generation != generation


func set_confirmed_session_settings(settings: Dictionary) -> void:
	_confirmed_settings = settings.duplicate(true)
	_settings_values = _confirmed_settings.duplicate(true)
	_settings_apply_generation += 1


func show_settings_error(message: String) -> void:
	if _settings_dialog.visible:
		_settings_note.text = message
		_settings_note.add_theme_color_override("font_color", COLOR_ERROR)
		return
	_status.text = message
	_status.add_theme_color_override("font_color", COLOR_ERROR)


func _build_character_view(parent: Control) -> void:
	var portrait := PORTRAIT.new("female")
	portrait.name = "CharacterPreviewContainer"
	portrait.hide()
	portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(portrait)
	_model_pivot = portrait.pivot

	var toggle := _make_button("查看模型", false)
	toggle.name = "ModelToggle"
	toggle.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	toggle.position = Vector2(-150, 92)
	toggle.toggle_mode = true
	toggle.toggled.connect(portrait.switch_view.bind(toggle, get_node("MenuBackground"), BACKGROUND_PATH))
	parent.add_child(toggle)


func _refresh_profiles(preserve_status: bool = false) -> void:
	for child: Node in _profile_list.get_children():
		child.queue_free()

	var catalog: Dictionary = _repository.list_profiles()
	if not catalog.get("ok", false):
		_all_profiles_valid = false
		_capacity_label.text = "数量无法读取"
		if not preserve_status:
			_status.text = catalog.get("error", "档案目录读取失败")
			_status.add_theme_color_override("font_color", COLOR_ERROR)
		_create_button.disabled = true
		return

	_all_profiles_valid = catalog.get("all_valid", false)
	var profiles: Array = catalog.get("profiles", [])
	_capacity_label.text = "档案 %d / 3" % profiles.size()
	if profiles.is_empty():
		var empty_state: Label = Label.new()
		empty_state.text = "尚无档案，输入名称开始新的旅程"
		empty_state.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_state.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		empty_state.custom_minimum_size.y = 82
		var empty_style := UI.box(Color("#15244288"))
		empty_state.add_theme_stylebox_override("normal", empty_style)
		empty_state.add_theme_color_override("font_color", COLOR_MUTED)
		_profile_list.add_child(empty_state)
	for profile: Dictionary in profiles:
		_profile_list.add_child(_make_profile_row(profile))

	_create_button.disabled = not catalog.get("can_create", false)
	if _migrate_button != null:
		var has_legacy := false
		for p: Dictionary in profiles:
			if p.get("valid", false) and p.get("read_only", false):
				has_legacy = true
				break
		_migrate_button.visible = has_legacy
		_migrate_button.disabled = not catalog.get("can_create", false)
	if not preserve_status:
		if not catalog.get("all_valid", false):
			_status.text = "有档案无法验证，新建已停用。"
			_status.add_theme_color_override("font_color", COLOR_ERROR)
		elif not catalog.get("can_create", false):
			_status.text = "档案数量已达上限。"
			_status.add_theme_color_override("font_color", COLOR_MUTED)
		elif _status.text.is_empty():
			_status.text = " "


func _make_profile_row(profile: Dictionary) -> Control:
	var row: PanelContainer = PanelContainer.new()
	row.custom_minimum_size = Vector2(0.0, 82.0)
	var style := UI.box(UI.PANEL if profile.get("valid", false) else Color("#402533"), UI.EDGE, 14)
	row.add_theme_stylebox_override("panel", style)

	var row_content: HBoxContainer = HBoxContainer.new()
	row_content.add_theme_constant_override("separation", 5)
	row.add_child(row_content)

	var text: VBoxContainer = VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 3)
	row_content.add_child(text)
	var title: Label = Label.new()
	title.text = (
		"%s  ·  %d 个角色" % [
			profile["profile_name"],
			profile["character_count"],
		]
		if profile.get("valid", false)
		else profile.get("file_name", "档案")
	)
	title.tooltip_text = title.text
	title.mouse_filter = Control.MOUSE_FILTER_PASS
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.add_theme_color_override(
		"font_color",
		COLOR_TEXT if profile.get("valid", false) else COLOR_ERROR
	)
	text.add_child(title)

	var detail: Label = Label.new()
	var read_only: bool = profile.get("read_only", false)
	var editable: bool = _all_profiles_valid and profile.get("valid", false) and not read_only
	detail.text = (
		"修订 %d" % profile["revision"]
		if profile.get("valid", false)
		else profile.get("error", "档案不可用")
	)
	if read_only and profile["valid"]:
		var character: Dictionary = profile["selection"]["character"]
		detail.text = "旧版只读 · %s · %d 条历程" % [
			character["identity"]["name"], character["local_journey"]["events"].size(),
		]
	elif profile.get("valid", false) and profile.get("selection", {}).get("playable", false):
		var char_rec: Dictionary = profile["selection"]["character"]
		var ps: Dictionary = char_rec.get("playable_state", {})
		detail.text = "%s · %s Lv.%d · 修订 %d" % [
			char_rec["identity"]["name"],
			ps.get("class_name_cn", "剑客"),
			int(ps.get("level", 1)),
			profile["revision"],
		]
	detail.add_theme_font_size_override("font_size", 14)
	detail.add_theme_color_override("font_color", COLOR_MUTED)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(detail)

	var is_playable: bool = profile.get("valid", false) and profile.get("selection", {}).get("playable", false)
	var load_label: String = "预览" if read_only else ("进入" if is_playable else "载入")
	var load_button := _make_button(load_label, true)
	load_button.name = "LoadProfileButton"
	load_button.custom_minimum_size = Vector2(60.0, 44.0)
	load_button.disabled = not _all_profiles_valid or not profile.get("valid", false)
	load_button.tooltip_text = (
		"进入泫勃派开始游玩并支持存档"
		if is_playable
		else "应用档案设置并预览泫勃派，不写入游戏进度"
	)
	if profile.get("valid", false):
		load_button.pressed.connect(
			_on_load_pressed.bind(profile["profile_id"], int(profile["revision"]))
		)
	row_content.add_child(load_button)

	var char_button: Button = _make_button("角色", false)
	char_button.name = "CreateCharacterButton"
	char_button.custom_minimum_size = Vector2(60.0, 44.0)
	char_button.disabled = not editable
	char_button.tooltip_text = "创建、切换或删除此档案中的角色"
	if editable:
		char_button.pressed.connect(
			_on_create_character_pressed.bind(
				profile["profile_id"],
				int(profile["revision"])
			)
		)
	row_content.add_child(char_button)

	var rename_button: Button = _make_button("改名", false)
	rename_button.custom_minimum_size = Vector2(60.0, 44.0)
	rename_button.disabled = not editable
	if editable:
		rename_button.pressed.connect(
			_on_rename_pressed.bind(
				profile["profile_id"],
				profile["profile_name"],
				int(profile["revision"])
			)
		)
	row_content.add_child(rename_button)

	var settings_button: Button = _make_button("设置", false)
	settings_button.custom_minimum_size = Vector2(60.0, 44.0)
	settings_button.disabled = not editable
	if editable:
		settings_button.pressed.connect(
			_on_profile_settings_pressed.bind(
				profile["profile_id"],
				profile["profile_name"],
				int(profile["revision"]),
				profile["data"].get("settings", {}).duplicate(true)
			)
		)
	row_content.add_child(settings_button)

	var delete_button: Button = _make_button("删除", false)
	delete_button.custom_minimum_size = Vector2(60.0, 44.0)
	delete_button.disabled = not editable
	if editable:
		delete_button.pressed.connect(
			_on_delete_pressed.bind(
				profile["profile_id"],
				profile["profile_name"],
				int(profile["revision"]),
				int(profile["character_count"])
			)
		)
	row_content.add_child(delete_button)
	return row


func _make_button(label: String, emphasized: bool) -> Button:
	var button: Button = Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(104.0, 48.0)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if emphasized:
		button.add_theme_stylebox_override("normal", UI.box(Color("#ecc38f"), UI.GOLD))
		button.add_theme_stylebox_override("hover", UI.box(Color("#ffe3b2"), UI.TEXT))
		button.add_theme_stylebox_override("pressed", UI.box(Color("#d7a279"), UI.GOLD))
		for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
			button.add_theme_color_override(state, UI.DARK)
	return button


func _on_create_pressed() -> void:
	var settings_to_save: Variant = (
		_confirmed_settings
		if not _confirmed_settings.is_empty()
		else null
	)
	var result: Dictionary = _repository.create_profile(
		_name_input.text,
		settings_to_save
	)
	if not result.get("ok", false):
		_status.text = result.get("error", "档案创建失败")
		_status.add_theme_color_override("font_color", COLOR_ERROR)
		_refresh_profiles(true)
		return

	_status.text = "已创建档案：%s" % result["profile"]["profile_name"]
	_status.add_theme_color_override("font_color", COLOR_ACCENT)
	_name_input.clear()
	_refresh_profiles(true)


func _on_name_submitted(_submitted_text: String) -> void:
	_on_create_pressed()


func _on_load_pressed(profile_id: String, revision: int) -> void:
	var catalog: Dictionary = _repository.list_profiles()
	if not catalog.get("ok", false):
		show_settings_error(catalog["error"])
		return
	if catalog["all_valid"]:
		for profile: Dictionary in catalog["profiles"]:
			if profile["profile_id"] != profile_id or profile["revision"] != revision:
				continue
			if _apply_settings(profile["data"]["settings"]):
				if profile.get("selection", {}).get("playable", false):
					world_requested.emit(
						profile["profile_id"],
						profile["profile_name"],
						int(profile["revision"]),
						profile["selection"]["character"],
						_repository
					)
				else:
					city_requested.emit(profile["profile_name"], profile["selection"])
			return
	show_settings_error("档案已变更或无法验证，请重新选择。")
	_refresh_profiles(true)


func _on_create_character_pressed(profile_id: String, revision: int) -> void:
	_create_char_profile_id = profile_id
	_create_char_profile_revision = revision
	_create_char_name.clear()
	_create_char_class.select(0)
	_on_create_char_class_selected(0)
	_create_char_error.text = ""
	_refresh_existing_characters_box()
	_create_char_dialog.popup_centered(Vector2i(760, 344))
	_create_char_name.grab_focus()


func _on_create_char_class_selected(index: int) -> void:
	var class_id: String = str(_create_char_class.get_item_metadata(index))
	if class_id in ["lu_fenglang", "zhen_fengbai"]:
		_create_char_body.select(0)
		_create_char_body.disabled = true
	elif class_id == "dongling_shennv":
		_create_char_body.select(1)
		_create_char_body.disabled = true
	else:
		_create_char_body.disabled = false
	_set_creation_portrait(_create_char_body.selected)


func _refresh_existing_characters_box() -> void:
	for child: Node in _create_char_existing_box.get_children():
		child.queue_free()
	var catalog: Dictionary = _repository.list_profiles()
	if not catalog.get("ok", false):
		return
	var target: Dictionary = {}
	for profile: Dictionary in catalog.get("profiles", []):
		if profile["profile_id"] == _create_char_profile_id:
			target = profile
			break
	if target.is_empty():
		return
	_create_char_profile_revision = int(target["revision"])
	var chars: Array = target.get("data", {}).get("characters", [])
	_create_char_dialog.get_ok_button().disabled = chars.size() >= 6
	if chars.is_empty():
		return
	var heading := Label.new()
	heading.text = "已有角色（%d / 6）" % chars.size()
	heading.add_theme_color_override("font_color", COLOR_ACCENT)
	_create_char_existing_box.add_child(heading)
	var selected_id: String = str(target.get("data", {}).get("selected_character_id", ""))
	for ch: Variant in chars:
		if not ch is Dictionary:
			continue
		var cid: String = str(ch.get("identity", {}).get("character_id", ""))
		var cname: String = str(ch.get("identity", {}).get("name", ""))
		var ps: Dictionary = ch.get("playable_state", {})
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_create_char_existing_box.add_child(row)
		var lbl := Label.new()
		var mark := "（当前）" if cid == selected_id else ""
		lbl.text = "%s · %s Lv.%d %s" % [cname, ps.get("class_name_cn", "剑客"), int(ps.get("level", 1)), mark]
		lbl.tooltip_text = lbl.text
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lbl.mouse_filter = Control.MOUSE_FILTER_PASS
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)
		var select_btn := _make_button("设为当前", false)
		select_btn.custom_minimum_size = Vector2(84.0, 32.0)
		select_btn.disabled = cid == selected_id
		select_btn.pressed.connect(_on_select_existing_character.bind(cid))
		row.add_child(select_btn)
		var del_btn := _make_button("删除", false)
		del_btn.custom_minimum_size = Vector2(64.0, 32.0)
		del_btn.pressed.connect(_on_delete_existing_character.bind(cid))
		row.add_child(del_btn)


func _on_select_existing_character(character_id: String) -> void:
	var res: Dictionary = _repository.select_playable_character(
		_create_char_profile_id, _create_char_profile_revision, character_id
	)
	if not res.get("ok", false):
		_create_char_error.text = res.get("error", "切换角色失败")
		return
	_create_char_error.text = ""
	_refresh_profiles(true)
	_refresh_existing_characters_box()


func _on_delete_existing_character(character_id: String) -> void:
	var res: Dictionary = _repository.delete_playable_character(
		_create_char_profile_id, _create_char_profile_revision, character_id
	)
	if not res.get("ok", false):
		_create_char_error.text = res.get("error", "删除角色失败")
		return
	_create_char_error.text = ""
	_refresh_profiles(true)
	_refresh_existing_characters_box()


func _on_create_character_confirmed() -> void:
	if _create_char_profile_id.is_empty():
		return
	var class_id: String = str(_create_char_class.get_item_metadata(_create_char_class.selected))
	var body_type: String = str(_create_char_body.get_item_metadata(_create_char_body.selected))
	var result: Dictionary = _repository.create_playable_character(
		_create_char_profile_id,
		_create_char_profile_revision,
		_create_char_name.text,
		class_id,
		body_type
	)
	if not result.get("ok", false):
		_create_char_error.text = result.get("error", "创建角色失败")
		return
	_create_char_dialog.hide()
	var profile: Dictionary = result["profile"]
	var character: Dictionary = result["character"]
	_refresh_profiles(true)
	_status.text = "角色创建成功：%s" % character["identity"]["name"]
	_status.add_theme_color_override("font_color", COLOR_ACCENT)
	if _apply_settings(profile["data"]["settings"]):
		world_requested.emit(
			profile["profile_id"],
			profile["profile_name"],
			int(profile["revision"]),
			character,
			_repository
		)


func _on_rename_pressed(profile_id: String, profile_name: String, revision: int) -> void:
	_rename_profile_id = profile_id
	_rename_expected_name = profile_name
	_rename_expected_revision = revision
	_rename_input.text = profile_name
	_rename_dialog.popup_centered(Vector2i(560, 160))
	_rename_input.grab_focus()
	_rename_input.select_all()


func _on_rename_confirmed() -> void:
	if _rename_profile_id.is_empty():
		return

	var result: Dictionary = _repository.rename_profile(
		_rename_profile_id,
		_rename_expected_name,
		_rename_expected_revision,
		_rename_input.text
	)
	_rename_profile_id = ""
	_rename_expected_name = ""
	_rename_expected_revision = 0
	_refresh_profiles()
	if not result.get("ok", false):
		_status.text = result.get("error", "档案改名失败")
		_status.add_theme_color_override("font_color", COLOR_ERROR)
	elif not str(result.get("warning", "")).is_empty():
		_status.text = result["warning"]
		_status.add_theme_color_override("font_color", COLOR_ERROR)
	elif result.get("changed", false):
		_status.text = "档案名称已更新：%s" % result["profile"]["profile_name"]
		_status.add_theme_color_override("font_color", COLOR_ACCENT)
	else:
		_status.text = "档案名称未变化。"
		_status.add_theme_color_override("font_color", COLOR_MUTED)


func _on_delete_pressed(
		profile_id: String,
		profile_name: String,
		revision: int,
		character_count: int
) -> void:
	_delete_profile_id = profile_id
	_delete_expected_name = profile_name
	_delete_expected_revision = revision
	_delete_summary.text = "档案：%s\nID：%s\n角色数：%d\n该档案中的角色、世界和历史将永久删除。" % [
		profile_name,
		profile_id,
		character_count,
	]
	_delete_input.clear()
	_delete_dialog.get_ok_button().disabled = true
	_delete_dialog.popup_centered(Vector2i(620, 285))
	_delete_input.grab_focus()


func _on_delete_input_changed(value: String) -> void:
	_delete_dialog.get_ok_button().disabled = (
		_delete_profile_id.is_empty()
		or value != _delete_expected_name
	)


func _on_delete_confirmed() -> void:
	if _delete_profile_id.is_empty():
		return

	var profile_id: String = _delete_profile_id
	var profile_name: String = _delete_expected_name
	var profile_revision: int = _delete_expected_revision
	var confirmation_name: String = _delete_input.text
	_clear_delete_confirmation()

	var result: Dictionary = _repository.delete_profile(
		profile_id,
		profile_name,
		profile_revision,
		confirmation_name
	)
	_refresh_profiles()
	if not result.get("ok", false):
		_status.text = result.get("error", "档案删除失败")
		_status.add_theme_color_override("font_color", COLOR_ERROR)
	elif not str(result.get("warning", "")).is_empty():
		_status.text = result["warning"]
		_status.add_theme_color_override("font_color", COLOR_ERROR)
	else:
		_status.text = "档案已永久删除：%s" % profile_name
		_status.add_theme_color_override("font_color", COLOR_ACCENT)


func _clear_delete_confirmation() -> void:
	_delete_profile_id = ""
	_delete_expected_name = ""
	_delete_expected_revision = 0
	_delete_input.clear()
	_delete_dialog.get_ok_button().disabled = true
