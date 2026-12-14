class_name SettingsRuntime
extends RefCounted

const CONFIG := preload("res://scripts/settings_config.gd")
const POSITIONAL_SHADOW_ATLAS_SETTING: String = "rendering/lights_and_shadows/positional_shadow/atlas_size"
const POSITIONAL_SHADOW_ATLAS_BITS_SETTING: String = "rendering/lights_and_shadows/positional_shadow/atlas_16_bits"
const DIRECTIONAL_SHADOW_ATLAS_SETTING: String = "rendering/lights_and_shadows/directional_shadow/size"
const DIRECTIONAL_SHADOW_ATLAS_BITS_SETTING: String = "rendering/lights_and_shadows/directional_shadow/16_bits"
const MESH_LOD_THRESHOLD_SETTING: String = "rendering/mesh_lod/lod_change/threshold_pixels"

var _original_window_mode: int = -1
var _original_window_size: Vector2i
var _original_vsync_mode: DisplayServer.VSyncMode = DisplayServer.VSYNC_ENABLED
var _original_msaa_3d: Viewport.MSAA
var _original_bus_volumes: Dictionary = {}
var _confirmed_window_mode: int = -1
var _confirmed_window_size: Vector2i
var _confirmed_vsync_mode: DisplayServer.VSyncMode = DisplayServer.VSYNC_ENABLED
var _confirmed_msaa_3d: Viewport.MSAA
var _confirmed_bus_volumes: Dictionary = {}
var _original_graphics_state: Dictionary = {}
var _confirmed_graphics_state: Dictionary = {}
var _directional_light_originals: Dictionary = {}
var _scene_tree: SceneTree
var _active_shadow_distance: float = 0.0
var _initialized: bool = false
var _has_confirmed_state: bool = false
var _last_error: String = ""


static func default_settings() -> Dictionary:
	var result := CONFIG.read()
	return result["data"]["default_settings"] if result["ok"] else {}


func apply(
	settings: Dictionary,
	viewport: Viewport,
	validate_display_capability: bool = true
) -> Dictionary:
	var validation_error: String = CONFIG.validate_settings(settings)
	if not validation_error.is_empty():
		return _failure("设置无效：%s" % validation_error)
	if viewport == null:
		return _failure("缺少当前渲染视口。")
	var bus_error: String = _ensure_audio_buses()
	if not bus_error.is_empty():
		return _failure(bus_error)
	if not _initialized:
		_capture_original_state(viewport)

	var display_error: String = (
		_apply_display(settings, validate_display_capability)
	)
	if not display_error.is_empty():
		if _has_confirmed_state:
			_restore_confirmed_state(viewport)
		else:
			_restore_original_state(viewport)
		return _failure(display_error)
	_apply_audio(settings)
	var graphics_error: String = _apply_graphics(settings, viewport)
	if not graphics_error.is_empty():
		if _has_confirmed_state:
			_restore_confirmed_state(viewport)
		else:
			_restore_original_state(viewport)
		return _failure(graphics_error)
	_initialized = true
	_capture_confirmed_state(viewport)
	_last_error = ""
	return {"ok": true, "error": ""}


func get_last_error() -> String:
	return _last_error


func restore(viewport: Viewport) -> void:
	if not _initialized:
		return
	_restore_original_state(viewport)
	_original_window_mode = -1
	_initialized = false
	_has_confirmed_state = false
	_confirmed_bus_volumes.clear()
	_original_graphics_state.clear()
	_confirmed_graphics_state.clear()
	_directional_light_originals.clear()
	_scene_tree = null
	_active_shadow_distance = 0.0


func revert_applied(viewport: Viewport) -> void:
	if not _initialized:
		return
	if _has_confirmed_state:
		_restore_confirmed_state(viewport)
	else:
		_restore_original_state(viewport)


func _ensure_audio_buses() -> String:
	var master_index: int = AudioServer.get_bus_index("Master")
	if master_index < 0:
		return "音频设备缺少Master总线。"
	for bus_name: String in ["Music", "SFX", "UI"]:
		if AudioServer.get_bus_index(bus_name) >= 0:
			continue
		AudioServer.add_bus()
		var bus_index: int = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus_index, bus_name)
		AudioServer.set_bus_send(bus_index, "Master")
	return ""


func _capture_original_state(viewport: Viewport) -> void:
	_original_window_mode = DisplayServer.window_get_mode()
	_original_window_size = DisplayServer.window_get_size()
	_original_vsync_mode = DisplayServer.window_get_vsync_mode()
	_original_msaa_3d = int(ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d", 0)) as Viewport.MSAA
	_original_graphics_state = _capture_graphics_state(viewport)
	_original_bus_volumes.clear()
	for bus_name: String in ["Master", "Music", "SFX", "UI"]:
		var bus_index: int = AudioServer.get_bus_index(bus_name)
		_original_bus_volumes[bus_name] = AudioServer.get_bus_volume_linear(bus_index)
	_scene_tree = viewport.get_tree()
	if _scene_tree != null:
		if not _scene_tree.node_added.is_connected(_on_scene_node_added):
			_scene_tree.node_added.connect(_on_scene_node_added)
		for node: Node in _scene_tree.root.find_children("*", "DirectionalLight3D", true, false):
			if node is DirectionalLight3D:
				_track_directional_light(node, false)


func _capture_confirmed_state(viewport: Viewport) -> void:
	_confirmed_window_mode = DisplayServer.window_get_mode()
	_confirmed_window_size = DisplayServer.window_get_size()
	_confirmed_vsync_mode = DisplayServer.window_get_vsync_mode()
	_confirmed_msaa_3d = viewport.msaa_3d
	_confirmed_graphics_state = _capture_graphics_state(viewport)
	_confirmed_graphics_state["directional_shadow_max_distance"] = _active_shadow_distance
	_confirmed_bus_volumes.clear()
	for bus_name: String in ["Master", "Music", "SFX", "UI"]:
		var bus_index: int = AudioServer.get_bus_index(bus_name)
		_confirmed_bus_volumes[bus_name] = AudioServer.get_bus_volume_linear(bus_index)
	_has_confirmed_state = true


func _apply_display(settings: Dictionary, validate_display_capability: bool) -> String:
	var resolution: Array = settings["window_resolution"]
	if settings["window_mode"] == "windowed":
		var screen: int = DisplayServer.window_get_current_screen()
		var screen_size: Vector2i = DisplayServer.screen_get_size(screen)
		var requested_size: Vector2i = Vector2i(int(resolution[0]), int(resolution[1]))
		if validate_display_capability and (
			requested_size.x > screen_size.x or requested_size.y > screen_size.y
		):
			return "当前显示器无法容纳所选窗口分辨率。"
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(requested_size)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		var screen: int = DisplayServer.window_get_current_screen()
		var native_size: Vector2i = DisplayServer.screen_get_size(screen)
		if validate_display_capability and (
			DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_FULLSCREEN
			or DisplayServer.window_get_size() != native_size
		):
			return "当前显示器未能应用无边框全屏尺寸。"
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if settings["vsync_enabled"] else DisplayServer.VSYNC_DISABLED
	)
	return ""


func _apply_audio(settings: Dictionary) -> void:
	AudioServer.set_bus_volume_linear(
		AudioServer.get_bus_index("Master"),
		float(settings["master_volume"])
	)
	for pair: Array in [
		["Music", "music_volume"],
		["SFX", "sfx_volume"],
		["UI", "ui_volume"],
	]:
		AudioServer.set_bus_volume_linear(
			AudioServer.get_bus_index(pair[0]),
			float(settings[pair[1]])
		)


func _apply_graphics(settings: Dictionary, viewport: Viewport) -> String:
	var result := CONFIG.read()
	if not result["ok"]:
		return result["error"]
	for preset: Dictionary in result["data"]["graphics_presets"]:
		if preset["id"] != settings["graphics_preset"]:
			continue
		var state := _capture_graphics_state(viewport)
		state["msaa_3d"] = CONFIG.MSAA[preset["msaa_3d"]]
		state["positional_shadow_atlas_size"] = preset["positional_shadow_atlas_size"]
		state["positional_shadow_project_size"] = preset["positional_shadow_atlas_size"]
		state["directional_shadow_atlas_size"] = preset["directional_shadow_atlas_size"]
		state["directional_shadow_max_distance"] = float(preset["directional_shadow_max_distance_m"])
		state["mesh_lod_threshold"] = float(preset["mesh_lod_threshold_px"])
		state["mesh_lod_project_threshold"] = state["mesh_lod_threshold"]
		_apply_graphics_state(state, viewport)
		return ""
	return "画质预设未登记：%s" % settings["graphics_preset"]


func _capture_graphics_state(viewport: Viewport) -> Dictionary:
	return {
		"msaa_3d": viewport.msaa_3d,
		"positional_shadow_atlas_size": viewport.positional_shadow_atlas_size,
		"positional_shadow_atlas_16_bits": viewport.positional_shadow_atlas_16_bits,
		"directional_shadow_atlas_size": int(
			ProjectSettings.get_setting(DIRECTIONAL_SHADOW_ATLAS_SETTING, 4096)
		),
		"directional_shadow_atlas_16_bits": bool(
			ProjectSettings.get_setting(DIRECTIONAL_SHADOW_ATLAS_BITS_SETTING, true)
		),
		"mesh_lod_threshold": viewport.mesh_lod_threshold,
		"positional_shadow_project_size": int(
			ProjectSettings.get_setting(POSITIONAL_SHADOW_ATLAS_SETTING, 4096)
		),
		"positional_shadow_project_16_bits": bool(
			ProjectSettings.get_setting(POSITIONAL_SHADOW_ATLAS_BITS_SETTING, true)
		),
		"mesh_lod_project_threshold": float(
			ProjectSettings.get_setting(MESH_LOD_THRESHOLD_SETTING, 1.0)
		),
	}


func _apply_graphics_state(state: Dictionary, viewport: Viewport) -> void:
	ProjectSettings.set_setting("rendering/anti_aliasing/quality/msaa_3d", state["msaa_3d"])
	viewport.msaa_3d = state["msaa_3d"]
	ProjectSettings.set_setting(
		POSITIONAL_SHADOW_ATLAS_SETTING,
		state.get("positional_shadow_project_size", state["positional_shadow_atlas_size"])
	)
	ProjectSettings.set_setting(
		POSITIONAL_SHADOW_ATLAS_BITS_SETTING,
		state.get("positional_shadow_project_16_bits", state["positional_shadow_atlas_16_bits"])
	)
	viewport.positional_shadow_atlas_size = state["positional_shadow_atlas_size"]
	viewport.positional_shadow_atlas_16_bits = state["positional_shadow_atlas_16_bits"]
	ProjectSettings.set_setting(
		DIRECTIONAL_SHADOW_ATLAS_SETTING,
		state["directional_shadow_atlas_size"]
	)
	ProjectSettings.set_setting(
		DIRECTIONAL_SHADOW_ATLAS_BITS_SETTING,
		state["directional_shadow_atlas_16_bits"]
	)
	RenderingServer.directional_shadow_atlas_set_size(
		state["directional_shadow_atlas_size"],
		state["directional_shadow_atlas_16_bits"]
	)
	ProjectSettings.set_setting(
		MESH_LOD_THRESHOLD_SETTING,
		state.get("mesh_lod_project_threshold", state["mesh_lod_threshold"])
	)
	viewport.mesh_lod_threshold = state["mesh_lod_threshold"]
	_active_shadow_distance = float(
		state.get("directional_shadow_max_distance", _active_shadow_distance)
	)
	if _scene_tree != null:
		for node: Node in _scene_tree.root.find_children("*", "DirectionalLight3D", true, false):
			if node is DirectionalLight3D:
				_track_directional_light(node, true)


func _track_directional_light(light: DirectionalLight3D, apply_active: bool) -> void:
	var light_id: int = light.get_instance_id()
	if not _directional_light_originals.has(light_id):
		_directional_light_originals[light_id] = {
			"light": weakref(light),
			"directional_shadow_max_distance": light.directional_shadow_max_distance,
		}
	if apply_active and _active_shadow_distance > 0.0:
		light.directional_shadow_max_distance = _active_shadow_distance


func _on_scene_node_added(node: Node) -> void:
	if node is DirectionalLight3D:
		_track_directional_light(node, true)


func _restore_graphics_state(state: Dictionary, viewport: Viewport) -> void:
	if state.is_empty():
		return
	_active_shadow_distance = float(state.get("directional_shadow_max_distance", 0.0))
	_apply_graphics_state(state, viewport)


func _restore_original_graphics_state(viewport: Viewport) -> void:
	if not _original_graphics_state.is_empty():
		_apply_graphics_state(_original_graphics_state, viewport)
	for light_state: Dictionary in _directional_light_originals.values():
		var light_reference: WeakRef = light_state["light"]
		var light: Variant = light_reference.get_ref()
		if is_instance_valid(light):
			light.directional_shadow_max_distance = light_state[
				"directional_shadow_max_distance"
			]
	if _scene_tree != null and _scene_tree.node_added.is_connected(_on_scene_node_added):
		_scene_tree.node_added.disconnect(_on_scene_node_added)


func _restore_original_state(viewport: Viewport = null) -> void:
	if _original_window_mode >= 0:
		DisplayServer.window_set_mode(_original_window_mode as DisplayServer.WindowMode)
		DisplayServer.window_set_size(_original_window_size)
		DisplayServer.window_set_vsync_mode(_original_vsync_mode)
	for bus_name: String in _original_bus_volumes:
		var bus_index: int = AudioServer.get_bus_index(bus_name)
		if bus_index >= 0:
			AudioServer.set_bus_volume_linear(bus_index, float(_original_bus_volumes[bus_name]))
	if viewport != null:
		_restore_original_graphics_state(viewport)


func _restore_confirmed_state(viewport: Viewport) -> void:
	DisplayServer.window_set_mode(
		_confirmed_window_mode as DisplayServer.WindowMode
	)
	DisplayServer.window_set_size(_confirmed_window_size)
	DisplayServer.window_set_vsync_mode(_confirmed_vsync_mode)
	for bus_name: String in _confirmed_bus_volumes:
		var bus_index: int = AudioServer.get_bus_index(bus_name)
		if bus_index >= 0:
			AudioServer.set_bus_volume_linear(
				bus_index,
				float(_confirmed_bus_volumes[bus_name])
			)
	if viewport != null:
		viewport.msaa_3d = _confirmed_msaa_3d
		_restore_graphics_state(_confirmed_graphics_state, viewport)


func _failure(message: String) -> Dictionary:
	_last_error = message
	return {"ok": false, "error": message}
