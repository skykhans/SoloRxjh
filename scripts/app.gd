extends Node

const REQUIRED_ENGINE_HASH: String = "ed1daf0bf001b61586d9930840f2f1394092c079"
const CONFIG_DIRECTORY: String = "res://assets/config"
const RESOURCE_MANIFEST_PATH: String = "res://assets/config/resources.json"
const CONFIG_LOADER: Script = preload("res://scripts/config_loader.gd")
const RULES_MANIFEST := preload("res://scripts/rules_manifest.gd")
const CHARACTER_CATALOG := preload("res://scripts/character_template_catalog.gd")
const MARTIAL_CATALOG := preload("res://scripts/gameplay/martial_catalog.gd")
const SETTINGS_CONFIG := preload("res://scripts/settings_config.gd")
const ARCHIVE_REPOSITORY := preload("res://scripts/archive_repository.gd")
const ARCHIVE_MENU: Script = preload("res://scripts/archive_menu.gd")
const UI := preload("res://scripts/dusk_theme.gd")
const SETTINGS_RUNTIME: Script = preload("res://scripts/settings_runtime.gd")
const XUANBO_CITY: PackedScene = preload("res://scenes/xuanbo_city.tscn")
const XUANBO_WORLD: PackedScene = preload("res://scenes/xuanbo_world.tscn")
const TRAINING_YARD: PackedScene = preload("res://scenes/training_yard.tscn")

var app_state: AppState = AppState.LOADING
var _archive_menu: Control
var _active_scene: Node
var _pause_dialog: ConfirmationDialog
var _settings_runtime: RefCounted
var _session_settings: Dictionary = {}
var _editor_rules: Dictionary

enum AppState {
	LOADING,
	MAIN_MENU,
	IN_GAME,
	LOAD_ERROR,
}


func _ready() -> void:
	var arguments_result: Dictionary = parse_startup_arguments(OS.get_cmdline_user_args())
	if not arguments_result.get("ok", false):
		_fail(arguments_result.get("error", "启动参数无效。"))
		return

	var engine_error: String = validate_engine_version()
	if not engine_error.is_empty():
		_fail(engine_error)
		return

	if OS.has_feature("editor"):
		var inventory := RULES_MANIFEST.editor_inventory()
		if not inventory["ok"]:
			_fail(inventory["error"])
			return
		_editor_rules = inventory["payload"]

	var config_error: String = validate_runtime_config()
	if not config_error.is_empty():
		_fail(config_error)
		return

	var resource_error: String = validate_resource_manifest()
	if not resource_error.is_empty():
		_fail(resource_error)
		return

	_settings_runtime = SETTINGS_RUNTIME.new()
	_session_settings = SETTINGS_RUNTIME.default_settings()
	if _session_settings.is_empty():
		_fail("无法读取本次会话设置默认值。")
		return
	_archive_menu = ARCHIVE_MENU.new(arguments_result["profiles_directory"]) as Control
	if _archive_menu == null:
		_fail("无法创建本地档案界面。")
		return
	_archive_menu.connect("city_requested", _enter_xuanbo_city)
	_archive_menu.connect("world_requested", _enter_xuanbo_world)
	_archive_menu.connect("practice_requested", _enter_training_yard)
	_archive_menu.connect("quit_requested", _quit_application)
	_archive_menu.connect("session_settings_changed", _apply_session_settings)
	add_child(_archive_menu)
	_pause_dialog = ConfirmationDialog.new()
	_pause_dialog.title = "游戏已暂停"
	_pause_dialog.dialog_text = "返回档案将结束本次预览或演练，进度不会保存。"
	_pause_dialog.get_ok_button().text = "返回档案"
	_pause_dialog.get_cancel_button().text = "继续游戏"
	_pause_dialog.theme = _archive_menu.theme
	_pause_dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	_pause_dialog.confirmed.connect(_return_to_archive_menu)
	_pause_dialog.visibility_changed.connect(_on_pause_visibility_changed)
	add_child(_pause_dialog)
	_apply_session_settings(_session_settings)
	app_state = AppState.MAIN_MENU


static func parse_startup_arguments(
		arguments: PackedStringArray,
		current_directory: String = ""
) -> Dictionary:
	if arguments.is_empty():
		return {
			"ok": true,
			"profiles_directory": "",
		}

	var save_dir_count: int = 0
	for argument: String in arguments:
		if argument == "--save-dir":
			save_dir_count += 1
	if save_dir_count > 1:
		return {
			"ok": false,
			"error": "启动参数重复：--save-dir。",
		}
	if arguments[0] != "--save-dir":
		return {
			"ok": false,
			"error": "不支持的启动参数：%s" % arguments[0],
		}
	if arguments.size() < 2:
		return {
			"ok": false,
			"error": "--save-dir 缺少存档根路径。",
		}
	if arguments.size() > 2:
		return {
			"ok": false,
			"error": "不支持的启动参数：%s" % arguments[2],
		}

	var save_root: String = arguments[1]
	if save_root.is_empty() or save_root.begins_with("--"):
		return {
			"ok": false,
			"error": "--save-dir 缺少有效的存档根路径。",
		}

	var base_directory: String = current_directory
	if base_directory.is_empty():
		var current_directory_access: DirAccess = DirAccess.open(".")
		if current_directory_access == null:
			return {
				"ok": false,
				"error": "无法解析存档路径：不能读取当前工作目录。",
			}
		base_directory = current_directory_access.get_current_dir()
	if not base_directory.is_absolute_path():
		return {
			"ok": false,
			"error": "无法解析存档路径：当前工作目录不是绝对路径。",
		}
	var absolute_root: String = (
		save_root.simplify_path()
		if save_root.is_absolute_path()
		else base_directory.path_join(save_root).simplify_path()
	)
	if not absolute_root.is_absolute_path():
		return {
			"ok": false,
			"error": "--save-dir 必须能解析为绝对路径。",
		}
	return {
		"ok": true,
		"profiles_directory": absolute_root.path_join("profiles"),
	}


static func validate_engine_version() -> String:
	var version: Dictionary = Engine.get_version_info()
	var is_required_version: bool = (
		version.get("major") == 4
		and version.get("minor") == 7
		and version.get("patch") == 2
		and version.get("status") == "stable"
		and version.get("build") == "official"
		and version.get("hash") == REQUIRED_ENGINE_HASH
	)
	if is_required_version:
		return ""

	return "需要 Godot 4.7.2 官方稳定版（%s），当前版本为 %s。" % [
		REQUIRED_ENGINE_HASH,
		version.get("string", "未知"),
	]


static func validate_runtime_config(config_dir: String = CONFIG_DIRECTORY) -> String:
	var directory: DirAccess = DirAccess.open(config_dir)
	if directory == null:
		return "缺少正式 JSON 配置目录：%s" % config_dir

	var config_paths: Array[String] = []
	_collect_json_paths(config_dir, config_paths)
	config_paths.sort()
	if config_paths.is_empty():
		return "没有正式 JSON 配置文件：%s" % config_dir

	var validators := {
		ARCHIVE_REPOSITORY.CONFIG_PATH: ARCHIVE_REPOSITORY.validate_config,
		CHARACTER_CATALOG.CONFIG_PATH: CHARACTER_CATALOG.validate_config,
		CHARACTER_CATALOG.TEMPLATE_PATH: CHARACTER_CATALOG.validate_templates,
		CHARACTER_CATALOG.STORY_PATH: CHARACTER_CATALOG.validate_story,
		CHARACTER_CATALOG.MAP_NAMES_PATH: CHARACTER_CATALOG.validate_map_names,
		SETTINGS_CONFIG.PATH: SETTINGS_CONFIG.validate_config,
		MARTIAL_CATALOG.PATH: MARTIAL_CATALOG.validate,
		MARTIAL_CATALOG.ORDINARY_PATH: MARTIAL_CATALOG.validate_ordinary,
	}
	if config_dir == CONFIG_DIRECTORY:
		for path: String in validators:
			if not config_paths.has(path):
				return "缺少正式 JSON 配置：%s" % path
	for config_path: String in config_paths:
		var result: Dictionary = CONFIG_LOADER.read_object(
			config_path, validators.get(config_path, Callable())
		)
		if not result["ok"]:
			return result["error"]

	return ""


static func validate_resource_manifest(manifest_path: String = RESOURCE_MANIFEST_PATH) -> String:
	return CONFIG_LOADER.validate_manifest_file(manifest_path)


func _fail(message: String) -> void:
	app_state = AppState.LOAD_ERROR
	if DisplayServer.get_name() == "headless":
		push_error(message)
		get_tree().quit(1)
		return

	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	var background: ColorRect = ColorRect.new()
	background.color = UI.DARK
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(background)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)

	var panel: PanelContainer = PanelContainer.new()
	panel.theme = UI.make(18)
	panel.custom_minimum_size = Vector2(720.0, 220.0)
	center.add_child(panel)

	var content: VBoxContainer = VBoxContainer.new()
	content.add_theme_constant_override("separation", 18)
	panel.add_child(content)

	var title: Label = Label.new()
	title.text = "启动失败"
	title.add_theme_color_override("font_color", UI.ROSE)
	title.add_theme_font_size_override("font_size", 28)
	content.add_child(title)

	var detail: Label = Label.new()
	detail.text = message
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(detail)

	var close_button: Button = Button.new()
	close_button.text = "退出"
	close_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	close_button.pressed.connect(_exit_failed_startup)
	content.add_child(close_button)


static func _collect_json_paths(directory_path: String, output: Array[String]) -> void:
	var directory: DirAccess = DirAccess.open(directory_path)
	if directory == null:
		return

	var file_names: PackedStringArray = directory.get_files()
	file_names.sort()
	for file_name: String in file_names:
		if file_name.get_extension().to_lower() == "json":
			output.append(directory_path.path_join(file_name))

	var child_directories: PackedStringArray = directory.get_directories()
	child_directories.sort()
	for child_directory: String in child_directories:
		_collect_json_paths(directory_path.path_join(child_directory), output)


func _unhandled_input(event: InputEvent) -> void:
	if app_state == AppState.IN_GAME and event.is_action_pressed("close_or_pause"):
		get_viewport().set_input_as_handled()
		_pause_dialog.popup_centered()
		_pause_dialog.get_cancel_button().grab_focus()


func _on_pause_visibility_changed() -> void:
	get_tree().paused = _pause_dialog.visible


func _enter_xuanbo_city(profile_name: String, selection: Dictionary) -> void:
	if app_state != AppState.MAIN_MENU:
		return
	_pause_dialog.dialog_text = "返回档案将结束本次预览或演练，进度不会保存。"
	var city := XUANBO_CITY.instantiate()
	city.profile_name = profile_name
	city.saved_selection = selection
	city.settings_requested.connect(_open_world_settings)
	_enter_scene(city)


func _enter_xuanbo_world(
	profile_id: String,
	profile_name: String,
	revision: int,
	character_record: Dictionary,
	repository: RefCounted
) -> void:
	if app_state != AppState.MAIN_MENU:
		return
	_pause_dialog.dialog_text = "返回档案将自动保存当前角色进度。"
	var world := XUANBO_WORLD.instantiate()
	world.setup_session(
		profile_id,
		profile_name,
		revision,
		character_record,
		repository,
		float(_session_settings.get("camera_distance", 7.0))
	)
	world.settings_requested.connect(_open_world_settings)
	_enter_scene(world)


func _enter_training_yard() -> void:
	if app_state != AppState.MAIN_MENU:
		return
	var yard := TRAINING_YARD.instantiate()
	yard.camera_distance = _session_settings["camera_distance"]
	_enter_scene(yard)


func _enter_scene(scene: Node) -> void:
	if OS.has_feature("editor"):
		var error := RULES_MANIFEST.check_editor_files(_editor_rules)
		if not error.is_empty():
			scene.free()
			_archive_menu.hide()
			_fail(error)
			return
	_active_scene = scene
	scene.exit_requested.connect(_return_to_archive_menu)
	_archive_menu.hide()
	app_state = AppState.IN_GAME
	add_child(scene)


func _return_to_archive_menu() -> void:
	if app_state != AppState.IN_GAME:
		return
	var should_refresh: bool = _active_scene != null and _active_scene.has_method("save_before_exit")
	if should_refresh:
		_active_scene.call("save_before_exit")
	_active_scene.queue_free()
	_active_scene = null
	_archive_menu.show()
	if should_refresh:
		_archive_menu.call("_refresh_profiles", true)
	app_state = AppState.MAIN_MENU


func _open_world_settings() -> void:
	if app_state != AppState.IN_GAME or _archive_menu == null:
		return
	_archive_menu.call("_on_settings_pressed")


func _quit_application() -> void:
	get_tree().quit()


func _apply_session_settings(settings: Dictionary) -> void:
	if _settings_runtime == null:
		return
	var result: Dictionary = _settings_runtime.apply(
		settings,
		get_viewport(),
		DisplayServer.get_name() != "headless"
	)
	if not result.get("ok", false):
		_archive_menu.call("show_settings_error", result.get("error", "设置应用失败。"))
		return
	_session_settings = settings.duplicate(true)
	_archive_menu.call("set_confirmed_session_settings", _session_settings)
	if _active_scene != null and _active_scene.has_method("apply_runtime_settings"):
		_active_scene.call("apply_runtime_settings", _session_settings)


func _exit_tree() -> void:
	if _settings_runtime != null:
		_settings_runtime.restore(get_viewport())


func _exit_failed_startup() -> void:
	get_tree().quit(1)
