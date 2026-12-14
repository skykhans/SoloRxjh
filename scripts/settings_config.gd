extends RefCounted

const LOADER := preload("res://scripts/config_loader.gd")
const PATH := "res://assets/config/settings.json"
const PRESET_IDS := ["low", "medium", "high"]
const VOLUMES := ["master_volume", "music_volume", "sfx_volume", "ui_volume"]
const FIELDS := VOLUMES + [
	"camera_distance", "window_mode", "window_resolution", "graphics_preset", "vsync_enabled",
]
const MSAA := {
	"disabled": Viewport.MSAA_DISABLED, "2x": Viewport.MSAA_2X, "4x": Viewport.MSAA_4X,
}


static func read() -> Dictionary:
	return LOADER.read_object(PATH, validate_config)


static func validate_config(data: Dictionary) -> String:
	if data.size() != 2 or not data.has_all(["default_settings", "graphics_presets"]):
		return "设置配置字段无效。"
	var error := validate_settings(data["default_settings"])
	if not error.is_empty():
		return "默认设置无效：%s" % error
	var presets: Variant = data["graphics_presets"]
	if not presets is Array or presets.size() != PRESET_IDS.size():
		return "画质预设数量无效。"
	var seen := {}
	for preset: Variant in presets:
		if (
			not preset is Dictionary or preset.size() != 6
			or preset.get("id") not in PRESET_IDS or seen.has(preset["id"])
			or not MSAA.has(preset.get("msaa_3d"))
		):
			return "画质预设或抗锯齿设置无效。"
		seen[preset["id"]] = true
		for key: String in ["positional_shadow_atlas_size", "directional_shadow_atlas_size"]:
			if not preset.get(key) is int or preset[key] <= 0:
				return "阴影贴图尺寸无效：%s" % key
		for key: String in ["directional_shadow_max_distance_m", "mesh_lod_threshold_px"]:
			if not _finite_number(preset.get(key)) or preset[key] <= 0:
				return "画质参数无效：%s" % key
	return ""


static func validate_settings(settings: Variant) -> String:
	if not settings is Dictionary or settings.size() != FIELDS.size() or not settings.has_all(FIELDS):
		return "设置必须完整包含九个字段。"
	for key: String in VOLUMES:
		if not _finite_number(settings[key]) or settings[key] < 0 or settings[key] > 1:
			return key
	var distance: Variant = settings["camera_distance"]
	if not _finite_number(distance) or distance < 3 or distance > 12:
		return "camera_distance"
	if settings["window_mode"] not in ["windowed", "borderless_fullscreen"]:
		return "window_mode"
	var resolution: Variant = settings["window_resolution"]
	if (
		not resolution is Array or resolution.size() != 2
		or not resolution[0] is int or not resolution[1] is int
		or resolution not in [[1280, 720], [1600, 900], [1920, 1080], [2560, 1440]]
	):
		return "window_resolution"
	if settings["graphics_preset"] not in PRESET_IDS:
		return "graphics_preset"
	if not settings["vsync_enabled"] is bool:
		return "vsync_enabled"
	return ""


static func _finite_number(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value))
