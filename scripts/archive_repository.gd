class_name ArchiveRepository
extends RefCounted

const CONFIG_PATH := "res://assets/config/empty_profile.json"
const CANONICAL_JSON := preload("res://scripts/canonical_json.gd")
# Schema v5 fixes all initial values except profile_id, profile_name and settings.
const EMPTY_PROFILE_V5_SHA256 := "d76f82cd47579d67510f6140aa1632248ab4ba2c5ea9f6f2ee86c334bce85aae"
const CONFIG_LOADER := preload("res://scripts/config_loader.gd")
const SETTINGS_CONFIG := preload("res://scripts/settings_config.gd")
const CREATION := preload("res://scripts/character_creation_command.gd")
const PLAYABLE_CHARACTER := preload("res://scripts/gameplay/playable_character.gd")
const RANDOM_STREAM := preload("res://scripts/gameplay/random_stream.gd")
const ARCHIVE_FILE_LEASE: Script = preload("res://scripts/archive_file_lease.gd")
const UNICODE_NORMALIZER: Script = preload("res://scripts/unicode15_normalizer.gd")
const STRICT_JSON: Script = preload("res://scripts/strict_json.gd")
const APP_DATA_DIRECTORY_NAME: String = "SoloRxjh"
const MAX_ARCHIVES: int = 3

var _profiles_directory: String
var _profiles_directory_error: String = ""
var _pending_profile_id: String
var _pending_profile_name: String
var _pending_profile_settings: Dictionary = {}
var _template: Dictionary = CONFIG_LOADER.read_object(CONFIG_PATH, validate_config)


func _init(profiles_directory: String = "") -> void:
	_profiles_directory = profiles_directory
	if not _profiles_directory.is_empty():
		return

	_profiles_directory = default_profiles_directory(OS.get_environment("LOCALAPPDATA"))
	if _profiles_directory.is_empty():
		_profiles_directory_error = "无法确定档案目录：缺少LOCALAPPDATA。"


static func default_profiles_directory(local_app_data: String) -> String:
	if local_app_data.is_empty():
		return ""
	return local_app_data.path_join(APP_DATA_DIRECTORY_NAME).path_join("profiles")


func list_profiles() -> Dictionary:
	var directory_error: String = _ensure_profiles_directory()
	if not directory_error.is_empty():
		return _failure(directory_error)

	var directory_lease: Variant = ARCHIVE_FILE_LEASE.new()
	var lock_result: Dictionary = directory_lease.try_acquire(_profiles_directory)
	if not lock_result.get("ok", false):
		return _failure("无法读取档案目录：%s" % lock_result.get("error", "unknown"))

	var result: Dictionary = _scan_profiles(directory_lease)
	if not directory_lease.release():
		var release_error: String = directory_lease.get_last_error()
		if result.get("ok", false):
			result["warning"] = "档案列表已读取，但目录租约释放失败：%s" % release_error
		else:
			result["error"] = "%s；目录租约释放失败：%s" % [
				result.get("error", "档案读取失败"),
				release_error,
			]
	return result


func rename_profile(
		profile_id: String,
		expected_profile_name: String,
		expected_profile_revision: int,
		raw_name: String
) -> Dictionary:
	if not _is_profile_id(profile_id):
		return _failure("档案ID无效。")
	if expected_profile_revision < 1 or expected_profile_revision > 9007199254740991:
		return _failure("档案修订无效。")
	if not _pending_profile_id.is_empty():
		return _failure("上一笔档案创建结果尚未确认，暂不能改名。")

	var expected_name_result: Dictionary = UNICODE_NORMALIZER.normalize_profile_name(
		expected_profile_name
	)
	if (
		not expected_name_result.get("ok", false)
		or expected_name_result["profile_name"] != expected_profile_name
	):
		return _failure("当前档案名称无效。")
	var name_result: Dictionary = UNICODE_NORMALIZER.normalize_profile_name(raw_name)
	if not name_result.get("ok", false):
		return _failure("档案名称无效：%s" % name_result.get("error", "unknown"))

	var directory_error: String = _ensure_profiles_directory()
	if not directory_error.is_empty():
		return _failure(directory_error)
	var directory_lease: Variant = ARCHIVE_FILE_LEASE.new()
	var lock_result: Dictionary = directory_lease.try_acquire(_profiles_directory)
	if not lock_result.get("ok", false):
		return _failure("无法改名档案：%s" % lock_result.get("error", "unknown"))

	var result: Dictionary = _rename_profile_with_directory_lease(
		directory_lease,
		profile_id,
		expected_profile_name,
		expected_profile_revision,
		name_result["profile_name"],
		name_result["comparison_key"]
	)
	if not directory_lease.release():
		var release_error: String = directory_lease.get_last_error()
		if result.get("ok", false):
			result["warning"] = "档案改名已提交，但目录租约释放失败：%s" % release_error
		else:
			result["error"] = "%s；目录租约释放失败：%s" % [
				result.get("error", "档案改名失败"),
				release_error,
			]
	return result


func save_profile_settings(
	profile_id: String,
	expected_profile_revision: int,
	settings: Variant
) -> Dictionary:
	if not _is_profile_id(profile_id):
		return _failure("档案ID无效。")
	if expected_profile_revision < 1 or expected_profile_revision >= 9007199254740991:
		return _failure("档案修订无效或已达安全整数上限。")
	if not _pending_profile_id.is_empty():
		return _failure("上一笔档案创建结果尚未确认，暂不能保存设置。")
	var directory_error: String = _ensure_profiles_directory()
	if not directory_error.is_empty():
		return _failure(directory_error)
	var directory_lease: Variant = ARCHIVE_FILE_LEASE.new()
	var lock_result: Dictionary = directory_lease.try_acquire(_profiles_directory)
	if not lock_result.get("ok", false):
		return _failure("无法保存档案设置：%s" % lock_result.get("error", "unknown"))
	var result: Dictionary = _save_profile_settings_with_directory_lease(
		directory_lease,
		profile_id,
		expected_profile_revision,
		settings
	)
	if not directory_lease.release():
		var release_error: String = directory_lease.get_last_error()
		if result.get("ok", false):
			result["warning"] = "档案设置已提交，但目录租约释放失败：%s" % release_error
		else:
			result["error"] = "%s；目录租约释放失败：%s" % [
				result.get("error", "档案设置保存失败"),
				release_error,
			]
	return result


func _save_profile_settings_with_directory_lease(
	directory_lease: Variant,
	profile_id: String,
	expected_profile_revision: int,
	settings: Variant
) -> Dictionary:
	var catalog: Dictionary = _scan_profiles(directory_lease)
	if not catalog.get("ok", false):
		return catalog
	if not catalog.get("all_valid", false):
		return _failure("存在无法完整验证的档案，已停止保存设置。")
	var target: Dictionary = {}
	for profile: Dictionary in catalog["profiles"]:
		if profile["profile_id"] == profile_id:
			target = profile
	if target.is_empty():
		return _failure("未找到目标档案。")
	var profile_lease: Variant = ARCHIVE_FILE_LEASE.new()
	var profile_lock: Dictionary = profile_lease.try_acquire(
		_profiles_directory,
		profile_id
	)
	if not profile_lock.get("ok", false):
		profile_lease.release()
		return _failure("无法取得档案设置租约：%s" % profile_lock.get("error", "unknown"))
	var result: Dictionary = _commit_profile_settings(
		directory_lease,
		target,
		expected_profile_revision,
		settings
	)
	if not profile_lease.release():
		var release_error: String = profile_lease.get_last_error()
		if result.get("ok", false):
			result["warning"] = "档案设置已提交，但档案租约释放失败：%s" % release_error
		else:
			result["error"] = "%s；档案租约释放失败：%s" % [
				result.get("error", "档案设置保存失败"),
				release_error,
			]
	return result


func _commit_profile_settings(
	directory_lease: Variant,
	target: Dictionary,
	expected_profile_revision: int,
	settings: Variant
) -> Dictionary:
	var latest: Dictionary = _read_published_candidate(
		directory_lease,
		target["file_name"]
	)
	if not latest.get("ok", false):
		return latest
	if latest["read_only"]:
		return _failure("旧版角色档案只读，无法保存设置。")
	if (
		latest["profile_id"] != target["profile_id"]
		or int(latest["revision"]) != expected_profile_revision
	):
		return _failure("档案已被其他操作修改，请刷新后重试。")
	if not settings is Dictionary:
		return _failure("设置无效：必须是对象。")
	var candidate_settings: Dictionary = settings.duplicate(true)
	var settings_error := SETTINGS_CONFIG.validate_settings(candidate_settings)
	if not settings_error.is_empty():
		return _failure("设置无效：%s" % settings_error)
	if latest["data"]["settings"] == candidate_settings:
		return {
			"ok": true,
			"profile": latest,
			"changed": false,
		}
	var candidate: Dictionary = latest["data"].duplicate(true)
	candidate["settings"] = candidate_settings
	candidate["revision"] = expected_profile_revision + 1
	var validation: Dictionary = _validate_profile(candidate, target["file_name"])
	if not validation.get("ok", false):
		return _failure("设置候选档案无效：%s" % validation.get("error", "unknown"))
	var serialized: PackedByteArray = (
		JSON.stringify(candidate, "\t", true, true) + "\n"
	).to_utf8_buffer()
	var temporary_name: String = ".%s.settings.tmp" % target["profile_id"]
	var directory: DirAccess = DirAccess.open(_profiles_directory)
	if directory == null:
		return _failure("无法检查档案设置临时文件。")
	if directory.file_exists(temporary_name) or directory.dir_exists(temporary_name):
		return _failure("存在未决档案设置临时文件，正式档案保持不变。")
	var publish_result: Dictionary = directory_lease.publish_bytes(
		_profiles_directory,
		temporary_name,
		target["file_name"],
		serialized,
		true
	)
	var published: Dictionary = _read_published_candidate(
		directory_lease,
		target["file_name"]
	)
	if published.get("ok", false) and published.get("bytes") == serialized:
		return {
			"ok": true,
			"profile": published,
			"changed": true,
			"recovered": not publish_result.get("ok", false),
		}
	if published.get("ok", false) and published.get("bytes") == latest.get("bytes"):
		return _failure(
			"档案设置未提交：%s" % publish_result.get("error", "正式档案保持原值")
		)
	return _failure("档案设置结果无法确认，正式档案内容需要重新验证。")


func delete_profile(
		profile_id: String,
		expected_profile_name: String,
		expected_profile_revision: int,
		confirmation_name: String
) -> Dictionary:
	var validation_error: String = _delete_request_error(
		profile_id,
		expected_profile_name,
		expected_profile_revision,
		confirmation_name
	)
	if not validation_error.is_empty():
		return _failure(validation_error)

	var directory_error: String = _ensure_profiles_directory()
	if not directory_error.is_empty():
		return _failure(directory_error)
	var directory_lease: Variant = ARCHIVE_FILE_LEASE.new()
	var lock_result: Dictionary = directory_lease.try_acquire(_profiles_directory)
	if not lock_result.get("ok", false):
		return _failure("无法删除档案：%s" % lock_result.get("error", "unknown"))

	var result: Dictionary = _delete_profile_with_directory_lease(
		directory_lease,
		profile_id,
		expected_profile_name,
		expected_profile_revision
	)
	if not directory_lease.release():
		var release_error: String = directory_lease.get_last_error()
		if result.get("ok", false):
			result["warning"] = "档案已删除，但目录租约释放失败：%s" % release_error
		else:
			result["error"] = "%s；目录租约释放失败：%s" % [
				result.get("error", "档案删除失败"),
				release_error,
			]
	return result


func _delete_request_error(
		profile_id: String,
		expected_profile_name: String,
		expected_profile_revision: int,
		confirmation_name: String
) -> String:
	if not _is_profile_id(profile_id):
		return "档案ID无效。"
	if expected_profile_revision < 1 or expected_profile_revision > 9007199254740991:
		return "档案修订无效。"
	if confirmation_name != expected_profile_name:
		return "确认名称必须与当前档案名称完全一致。"
	if not _pending_profile_id.is_empty():
		return "上一笔档案创建结果尚未确认，暂不能删除档案。"

	var expected_name_result: Dictionary = UNICODE_NORMALIZER.normalize_profile_name(
		expected_profile_name
	)
	if (
		not expected_name_result.get("ok", false)
		or expected_name_result["profile_name"] != expected_profile_name
	):
		return "当前档案名称无效。"
	return ""


func create_profile(raw_name: String, initial_settings: Variant = null) -> Dictionary:
	var name_result: Dictionary = UNICODE_NORMALIZER.normalize_profile_name(raw_name)
	if not name_result.get("ok", false):
		return _failure("档案名称无效：%s" % name_result.get("error", "unknown"))
	var profile_name: String = name_result["profile_name"]
	var settings_result: Dictionary = _resolve_creation_settings(initial_settings)
	if not settings_result.get("ok", false):
		return _failure(settings_result.get("error", "档案设置无效。"))
	var candidate_settings: Dictionary = settings_result["settings"]
	if not _pending_profile_id.is_empty() and profile_name != _pending_profile_name:
		return _failure("上一笔档案创建结果尚未确认，请使用同一名称重试。")
	if (
		not _pending_profile_id.is_empty()
		and candidate_settings != _pending_profile_settings
	):
		return _failure("上一笔档案创建结果尚未确认，请使用同一设置重试。")

	var directory_error: String = _ensure_profiles_directory()
	if not directory_error.is_empty():
		return _failure(directory_error)

	var directory_lease: Variant = ARCHIVE_FILE_LEASE.new()
	var lock_result: Dictionary = directory_lease.try_acquire(_profiles_directory)
	if not lock_result.get("ok", false):
		return _failure("无法创建档案：%s" % lock_result.get("error", "unknown"))

	if _pending_profile_id.is_empty():
		var catalog: Dictionary = _scan_profiles(directory_lease)
		if not catalog.get("ok", false):
			directory_lease.release()
			return catalog
		if not catalog.get("all_valid", false):
			directory_lease.release()
			return _failure("存在无法完整验证的档案，已停止新建。")
		if catalog["profiles"].size() >= MAX_ARCHIVES:
			directory_lease.release()
			return _failure("档案数量已达上限（%d）。" % MAX_ARCHIVES)
		for profile: Dictionary in catalog["profiles"]:
			if profile["comparison_key"] == name_result["comparison_key"]:
				directory_lease.release()
				return _failure("档案名称已被使用。")

		var random_bytes: PackedByteArray = Crypto.new().generate_random_bytes(16)
		if random_bytes.size() != 16:
			directory_lease.release()
			return _failure("系统随机数生成失败，档案未创建。")
		_pending_profile_id = "profile_" + random_bytes.hex_encode()
		_pending_profile_name = profile_name
		_pending_profile_settings = candidate_settings.duplicate(true)

	var result: Dictionary = _continue_pending_create(
		directory_lease,
		profile_name,
		name_result["comparison_key"],
		candidate_settings
	)
	directory_lease.release()
	if result.get("ok", false):
		_pending_profile_id = ""
		_pending_profile_name = ""
		_pending_profile_settings.clear()
	return result


func _continue_pending_create(
		directory_lease: Variant,
		profile_name: String,
		comparison_key: String,
		initial_settings: Dictionary
) -> Dictionary:
	var catalog: Dictionary = _scan_profiles(directory_lease)
	if not catalog.get("ok", false):
		return catalog
	if not catalog.get("all_valid", false):
		return _failure("存在无法完整验证的档案，已停止新建。")

	var candidate: Dictionary = _build_empty_profile(
		_pending_profile_id,
		profile_name,
		initial_settings
	)
	if not candidate.get("ok", false):
		return _failure(candidate["error"])
	var candidate_bytes: PackedByteArray = (
		JSON.stringify(candidate["data"], "\t", true, true) + "\n"
	).to_utf8_buffer()
	var target_name: String = "%s.json" % _pending_profile_id

	for profile: Dictionary in catalog["profiles"]:
		if profile["file_name"].nocasecmp_to(target_name) == 0:
			if profile["file_name"] == target_name and profile.get("bytes") == candidate_bytes:
				return {
					"ok": true,
					"profile": profile,
					"recovered": true,
				}
			return _failure("档案ID发生冲突，原文件已保留。")
		if profile["comparison_key"] == comparison_key:
			return _failure("档案名称已被使用。")

	if catalog["profiles"].size() >= MAX_ARCHIVES:
		return _failure("档案数量已达上限（%d）。" % MAX_ARCHIVES)

	var profile_lease: Variant = ARCHIVE_FILE_LEASE.new()
	var profile_lock: Dictionary = profile_lease.try_acquire(_profiles_directory, _pending_profile_id)
	if not profile_lock.get("ok", false):
		profile_lease.release()
		return _failure("无法取得新档案租约：%s" % profile_lock.get("error", "unknown"))

	var publish_result: Dictionary = directory_lease.publish_bytes(
		_profiles_directory,
		".%s.create.tmp" % _pending_profile_id,
		target_name,
		candidate_bytes,
		false
	)
	profile_lease.release()

	if not publish_result.get("ok", false):
		var after_publish: Dictionary = _read_published_candidate(directory_lease, target_name)
		if after_publish.get("ok", false) and after_publish.get("bytes") == candidate_bytes:
			return {
				"ok": true,
				"profile": after_publish,
				"recovered": true,
			}
		return _failure("档案发布失败，保留同次创建ID：%s" % publish_result.get("error", "unknown"))

	var published: Dictionary = _read_published_candidate(directory_lease, target_name)
	if not published.get("ok", false):
		return _failure("正式档案发布后无法验证：%s" % published.get("error", "unknown"))
	if published.get("bytes") != candidate_bytes:
		return _failure("正式档案内容与候选不一致，未报告成功。")
	return {
		"ok": true,
		"profile": published,
		"recovered": false,
	}


func _delete_profile_with_directory_lease(
		directory_lease: Variant,
		profile_id: String,
		expected_profile_name: String,
		expected_profile_revision: int
) -> Dictionary:
	var catalog: Dictionary = _scan_profiles(directory_lease)
	if not catalog.get("ok", false):
		return catalog
	if not catalog.get("all_valid", false):
		return _failure("存在无法完整验证的档案，已停止删除。")

	var target: Dictionary = {}
	for profile: Dictionary in catalog["profiles"]:
		if profile["profile_id"] == profile_id:
			target = profile
	if target.is_empty():
		return _failure("未找到目标档案。")
	if not _is_empty_profile(target):
		return _failure("当前仅允许删除没有角色、世界或未决记录的空档案。")

	var profile_lease: Variant = ARCHIVE_FILE_LEASE.new()
	var profile_lock: Dictionary = profile_lease.try_acquire(
		_profiles_directory,
		profile_id
	)
	if not profile_lock.get("ok", false):
		profile_lease.release()
		return _failure("无法删除档案：%s" % profile_lock.get("error", "unknown"))

	var result: Dictionary = _commit_profile_delete(
		directory_lease,
		target,
		expected_profile_name,
		expected_profile_revision
	)
	if not profile_lease.release():
		var release_error: String = profile_lease.get_last_error()
		if result.get("ok", false):
			result["warning"] = "档案已删除，但档案租约释放失败：%s" % release_error
		else:
			result["error"] = "%s；档案租约释放失败：%s" % [
				result.get("error", "档案删除失败"),
				release_error,
			]
	return result


func _commit_profile_delete(
		directory_lease: Variant,
		target: Dictionary,
		expected_profile_name: String,
		expected_profile_revision: int
) -> Dictionary:
	var latest: Dictionary = _read_published_candidate(
		directory_lease,
		target["file_name"]
	)
	if not latest.get("ok", false):
		return latest
	if (
		latest["profile_id"] != target["profile_id"]
		or latest["profile_name"] != expected_profile_name
		or int(latest["revision"]) != expected_profile_revision
		or not _is_empty_profile(latest)
	):
		return _failure("档案已被其他操作修改，请刷新后重试。")

	var target_path: String = _profiles_directory.path_join(target["file_name"])
	var remove_error: Error = DirAccess.remove_absolute(target_path)
	var after_delete_catalog: Dictionary = directory_lease.enumerate_profile_candidates(
		_profiles_directory
	)
	if not after_delete_catalog.get("ok", false):
		return _failure(
			"档案删除结果无法确认：%s" % after_delete_catalog.get("error", "目录读取失败")
		)
	var target_still_exists: bool = false
	for entry: Dictionary in after_delete_catalog.get("entries", []):
		if entry.get("name") == target["file_name"]:
			target_still_exists = true
			break
	if not target_still_exists:
		return {
			"ok": true,
			"deleted": true,
			"profile_id": target["profile_id"],
			"profile_name": expected_profile_name,
		}

	var after_delete: Dictionary = _read_published_candidate(
		directory_lease,
		target["file_name"]
	)
	if after_delete.get("ok", false) and after_delete.get("data") == latest["data"]:
		return _failure(
			"档案未删除，原文件仍完整保留：%s" % error_string(remove_error)
		)
	return _failure("档案删除结果无法确认，目标路径内容需要重新验证。")


func _rename_profile_with_directory_lease(
		directory_lease: Variant,
		profile_id: String,
		expected_profile_name: String,
		expected_profile_revision: int,
		profile_name: String,
		comparison_key: String
) -> Dictionary:
	var catalog: Dictionary = _scan_profiles(directory_lease)
	if not catalog.get("ok", false):
		return catalog
	if not catalog.get("all_valid", false):
		return _failure("存在无法完整验证的档案，已停止改名。")

	var target: Dictionary = {}
	for profile: Dictionary in catalog["profiles"]:
		if profile["profile_id"] == profile_id:
			target = profile
		elif profile["comparison_key"] == comparison_key:
			return _failure("档案名称已被使用。")
	if target.is_empty():
		return _failure("未找到目标档案。")

	var profile_lease: Variant = ARCHIVE_FILE_LEASE.new()
	var profile_lock: Dictionary = profile_lease.try_acquire(
		_profiles_directory,
		profile_id
	)
	if not profile_lock.get("ok", false):
		profile_lease.release()
		return _failure("无法改名档案：%s" % profile_lock.get("error", "unknown"))

	var result: Dictionary = _commit_profile_rename(
		directory_lease,
		target,
		expected_profile_name,
		expected_profile_revision,
		profile_name
	)
	if not profile_lease.release():
		var release_error: String = profile_lease.get_last_error()
		if result.get("ok", false):
			result["warning"] = "档案改名已提交，但档案租约释放失败：%s" % release_error
		else:
			result["error"] = "%s；档案租约释放失败：%s" % [
				result.get("error", "档案改名失败"),
				release_error,
			]
	return result


func _commit_profile_rename(
		directory_lease: Variant,
		target: Dictionary,
		expected_profile_name: String,
		expected_profile_revision: int,
		profile_name: String
) -> Dictionary:
	var latest: Dictionary = _read_published_candidate(
		directory_lease,
		target["file_name"]
	)
	if not latest.get("ok", false):
		return latest
	if latest["read_only"]:
		return _failure("旧版角色档案只读，无法改名。")
	if (
		latest["profile_id"] != target["profile_id"]
		or latest["profile_name"] != expected_profile_name
		or int(latest["revision"]) != expected_profile_revision
	):
		if (
			latest["profile_id"] == target["profile_id"]
			and profile_name != expected_profile_name
			and latest["profile_name"] == profile_name
			and int(latest["revision"]) == expected_profile_revision + 1
		):
			return {
				"ok": true,
				"profile": latest,
				"changed": true,
				"recovered": true,
			}
		return _failure("档案已被其他操作修改，请刷新后重试。")

	if profile_name == expected_profile_name:
		return {
			"ok": true,
			"profile": latest,
			"changed": false,
			"recovered": false,
		}
	if expected_profile_revision >= 9007199254740991:
		return _failure("档案修订已达安全整数上限，不能改名。")

	var original_data: Dictionary = latest["data"]
	var candidate: Dictionary = original_data.duplicate(true)
	candidate["profile_name"] = profile_name
	candidate["revision"] = expected_profile_revision + 1
	var validation: Dictionary = _validate_profile(candidate, target["file_name"])
	if not validation.get("ok", false):
		return _failure("档案改名候选无效：%s" % validation.get("error", "unknown"))

	var serialized: PackedByteArray = (
		JSON.stringify(candidate, "\t", true, true) + "\n"
	).to_utf8_buffer()
	var temporary_name: String = ".%s.rename.tmp" % target["profile_id"]
	var temporary_result: Dictionary = _remove_matching_rename_temporary(
		temporary_name,
		serialized
	)
	if not temporary_result.get("ok", false):
		return temporary_result

	var publish_result: Dictionary = directory_lease.publish_bytes(
		_profiles_directory,
		temporary_name,
		target["file_name"],
		serialized,
		true
	)
	var published: Dictionary = _read_published_candidate(
		directory_lease,
		target["file_name"]
	)
	if published.get("ok", false) and published.get("bytes") == serialized:
		return {
			"ok": true,
			"profile": published,
			"changed": true,
			"recovered": not publish_result.get("ok", false),
		}
	if published.get("ok", false) and published.get("bytes") == latest.get("bytes"):
		return _failure(
			"档案改名未提交：%s" % publish_result.get("error", "正式档案保持原值")
		)
	var mismatch_reason: String = str(published.get("error", ""))
	if mismatch_reason.is_empty():
		mismatch_reason = str(publish_result.get("error", ""))
	if mismatch_reason.is_empty():
		mismatch_reason = "正式档案内容与候选及原档案均不匹配"
	return _failure(
		"档案改名结果无法确认，正式档案已保留：%s" % mismatch_reason
	)


func _remove_matching_rename_temporary(
		temporary_name: String,
		expected_contents: PackedByteArray
) -> Dictionary:
	var directory: DirAccess = DirAccess.open(_profiles_directory)
	if directory == null:
		return _failure("无法检查档案改名临时文件。")
	if directory.is_link(temporary_name) or directory.dir_exists(temporary_name):
		return _failure("档案改名临时路径类型无效，原档案已保留。")
	if not directory.file_exists(temporary_name):
		return {
			"ok": true,
		}

	var temporary_path: String = _profiles_directory.path_join(temporary_name)
	var file: FileAccess = FileAccess.open(temporary_path, FileAccess.READ)
	if file == null:
		return _failure("无法读取档案改名临时文件。")
	var file_length: int = file.get_length()
	if file_length < 0:
		file.close()
		return _failure("档案改名临时文件长度无效。")
	var contents: PackedByteArray = file.get_buffer(file_length)
	var read_error: Error = file.get_error()
	file.close()
	if read_error != OK or contents.size() != file_length:
		return _failure("档案改名临时文件读取不完整。")
	if contents != expected_contents:
		return _failure("存在其他未决档案改名临时文件，原档案已保留。")
	var remove_error: Error = DirAccess.remove_absolute(temporary_path)
	if remove_error != OK or FileAccess.file_exists(temporary_path):
		return _failure("无法清理本次档案改名临时文件。")
	return {
		"ok": true,
	}


func _scan_profiles(directory_lease: Variant) -> Dictionary:
	var enumeration: Dictionary = directory_lease.enumerate_profile_candidates(_profiles_directory)
	if not enumeration.get("ok", false):
		return _failure("无法枚举档案目录：%s" % enumeration.get("error", "unknown"))

	var profiles: Array[Dictionary] = []
	for entry: Dictionary in enumeration.get("entries", []):
		var file_name: String = entry.get("name", "")
		var profile: Dictionary = {
			"file_name": file_name,
			"valid": false,
			"error": "",
		}
		if entry.get("is_directory", false) or entry.get("is_reparse_point", false):
			profile["error"] = "候选不是普通档案文件"
		else:
			var read_result: Dictionary = directory_lease.read_profile_candidate(
				_profiles_directory,
				file_name
			)
			if not read_result.get("ok", false):
				profile["error"] = "档案不可读：%s" % read_result.get("error", "unknown")
			else:
				profile.merge(_decode_profile(read_result["bytes"], file_name), true)
		profiles.push_back(profile)

	var names: Dictionary = {}
	for index: int in range(profiles.size()):
		var profile: Dictionary = profiles[index]
		if not profile.get("valid", false):
			continue
		var comparison_key: String = profile["comparison_key"]
		if names.has(comparison_key):
			profiles[index]["valid"] = false
			profiles[index]["error"] = "档案名称重复"
			profiles[names[comparison_key]]["valid"] = false
			profiles[names[comparison_key]]["error"] = "档案名称重复"
		else:
			names[comparison_key] = index

	var all_valid: bool = true
	for profile: Dictionary in profiles:
		all_valid = all_valid and profile.get("valid", false)
	return {
		"ok": true,
		"profiles": profiles,
		"all_valid": all_valid,
		"can_create": all_valid and profiles.size() < MAX_ARCHIVES,
	}


func _decode_profile(bytes: PackedByteArray, file_name: String) -> Dictionary:
	var parsed: Dictionary = STRICT_JSON.parse(bytes.get_string_from_utf8())
	if not parsed["ok"]:
		return parsed
	if not parsed["data"] is Dictionary:
		return _failure("档案根节点必须是对象")
	var validation := _validate_profile(parsed["data"], file_name)
	if validation["ok"]:
		validation["bytes"] = bytes
	return validation


static func validate_config(data: Dictionary) -> String:
	var result: Dictionary = CANONICAL_JSON.sha256(data)
	if not result["ok"] or result["digest"] != EMPTY_PROFILE_V5_SHA256:
		return "空档案配置与第 5 版规定的 72 项初值不一致。"
	return ""


func _validate_profile(profile: Dictionary, file_name: String) -> Dictionary:
	if not _template["ok"]:
		return _failure(_template["error"])
	if profile.size() != 75 or not profile.has_all(["profile_id", "profile_name", "settings", "revision"]):
		return _failure("档案不符合正式schema：必须包含完整的75个字段。")
	var defaults: Dictionary = _template["data"]
	var has_characters: bool = profile.get("characters") is Array and not profile["characters"].is_empty()
	var has_deleted_playable: bool = (
		profile.get("character_deletion_events") is Array
		and not profile["character_deletion_events"].is_empty()
		and profile.get("character_creation_events") is Array
		and not profile["character_creation_events"].is_empty()
	)
	var is_legacy_journey: bool = (
		has_characters
		and profile["characters"][0] is Dictionary
		and profile["characters"][0].has("local_journey")
	)
	var is_playable: bool = (has_characters or has_deleted_playable) and not is_legacy_journey
	for field: String in defaults:
		if not profile.has(field):
			return _failure("档案不符合正式schema：缺少 %s" % field)
		if field == "revision" or ((has_characters or has_deleted_playable) and field in [
			"selected_character_id", "characters", "character_creation_events", "character_deletion_events", "settlement_next_id",
		]):
			continue
		var value: Variant = profile[field]
		var expected: Variant = defaults[field]
		# JSON Schema compares numeric constants by value, including existing 0.0 counters.
		if typeof(value) != typeof(expected) and not (expected is int and value is float):
			return _failure("档案不符合正式schema：%s 类型无效" % field)
		if value != expected:
			return _failure("档案不符合正式schema：%s" % field)

	var profile_id: String = file_name.substr(0, file_name.length() - 5)
	if file_name != "%s.json" % profile_id or not _is_profile_id(profile_id):
		return _failure("档案文件名不符合profile_id")
	if not profile["profile_id"] is String or profile["profile_id"] != profile_id:
		return _failure("profile_id与档案文件名不一致")
	if (
		not profile["revision"] is int
		or profile["revision"] < 1
		or profile["revision"] > 9007199254740991
	):
		return _failure("档案revision无效")

	if not profile["profile_name"] is String:
		return _failure("档案显示名必须是字符串")
	var name_result: Dictionary = UNICODE_NORMALIZER.normalize_profile_name(
		profile["profile_name"]
	)
	if not name_result.get("ok", false) or name_result["profile_name"] != profile["profile_name"]:
		return _failure("档案显示名不是有效规范名")
	var settings_error := SETTINGS_CONFIG.validate_settings(profile.get("settings"))
	if not settings_error.is_empty():
		return _failure("档案settings无效：%s" % settings_error)

	var selected: Dictionary = {}
	if is_legacy_journey:
		var inspection := _inspect_local_journey(profile)
		if not inspection["ok"]:
			return inspection
		selected = inspection["selection"]
	elif is_playable:
		var playable_inspection := _inspect_playable_characters(profile)
		if not playable_inspection["ok"]:
			return playable_inspection
		selected = playable_inspection["selection"]
	return {
		"ok": true,
		"valid": true,
		"read_only": is_legacy_journey,
		"selection": selected,
		"error": "",
		"file_name": file_name,
		"profile_id": profile_id,
		"profile_name": profile["profile_name"],
		"comparison_key": name_result["comparison_key"],
		"revision": profile["revision"],
		"character_count": profile["characters"].size(),
		"data": profile,
	}


func _inspect_local_journey(profile: Dictionary) -> Dictionary:
	var characters: Array = profile["characters"]
	var events: Variant = profile["character_creation_events"]
	if (
		characters.size() > 6 or not events is Array or events.size() != characters.size()
		or not _legacy_integer(profile["settlement_next_id"], events.size())
		or not profile["selected_character_id"] is String
	):
		return _failure("旧版档案的角色与创建记录不匹配。")
	var by_id := {}
	for character: Variant in characters:
		if not character is Dictionary or not character.get("local_journey") is Dictionary:
			return _failure("暂不支持此角色档案格式。")
		var journey: Dictionary = character["local_journey"]
		if (
			not _legacy_integer(journey.get("format_version"), 15) or not journey.get("events") is Array
			or not CREATION._is_lower_hex(journey.get("rules_hash"), 64)
		):
			return _failure("无法识别旧版角色历程。")
		var checked: Dictionary = CREATION.IDENTITY_VALIDATOR.validate(character.get("identity"))
		if not checked["ok"] or by_id.has(checked["identity"]["character_id"]):
			return _failure("旧版角色身份无效或重复。")
		by_id[checked["identity"]["character_id"]] = character
	if not by_id.has(profile["selected_character_id"]):
		return _failure("所选角色不在此档案中。")
	var selection := {}
	for index: int in range(events.size()):
		var event: Variant = events[index]
		if (
			not event is Dictionary or not is_same(event.get("phase"), "committed")
			or not event.get("command") is Dictionary or not event.get("identity") is Dictionary
			or not event.get("plan") is Dictionary or not event["plan"].get("random_state") is Dictionary
		):
			return _failure("旧版角色创建记录不完整。")
		# The old writer emitted whole numbers as floats. Convert only the identity inputs.
		var command: Dictionary = event["command"].duplicate()
		var allocation: Dictionary = event["identity"].duplicate()
		var plan: Dictionary = event["plan"].duplicate(true)
		var revision: Variant = command.get("expected_profile_revision")
		if (
			not (revision is int or revision is float) or revision < 1 or revision != floor(revision)
			or revision + 2 > profile["revision"]
			or not _legacy_integer(allocation.get("allocation_index"), index)
			or not _legacy_integer(plan.get("reservation_profile_revision"), int(revision) + 1)
			or not _legacy_integer(event.get("decision_profile_revision"), int(revision) + 2)
			or not _legacy_integer(plan["random_state"].get("next_block"), 0)
		):
			return _failure("旧版创建记录的编号或修订无效。")
		command["expected_profile_revision"] = int(revision)
		allocation["allocation_index"] = index
		plan["reservation_profile_revision"] = int(revision) + 1
		plan["random_state"]["next_block"] = 0
		var result := CREATION.build_character_identity(command, profile["profile_id"], allocation, plan)
		if (
			not result["ok"] or not by_id.has(plan["character_id"])
			or by_id[plan["character_id"]]["identity"] != result["identity"]
		):
			return _failure("旧版角色与创建记录的身份不一致。")
		if plan["character_id"] == profile["selected_character_id"]:
			selection = {"character": by_id[plan["character_id"]], "creation": event}
		by_id.erase(plan["character_id"])
	return {"ok": true, "selection": selection}


func _inspect_playable_characters(profile: Dictionary) -> Dictionary:
	var characters: Array = profile["characters"]
	var events: Variant = profile["character_creation_events"]
	if (
		characters.size() > 6
		or not events is Array
		or events.size() < characters.size()
		or not profile["settlement_next_id"] is int
		or profile["settlement_next_id"] < events.size()
	):
		return _failure("角色档案数据或创建记录无效。")
	if characters.is_empty():
		if profile["selected_character_id"] != null:
			return _failure("空角色列表的 selected_character_id 必须为 null。")
		return {"ok": true, "selection": {}}
	if not profile["selected_character_id"] is String:
		return _failure("角色档案缺少 selected_character_id。")
	var by_id := {}
	for character: Variant in characters:
		var parsed := PLAYABLE_CHARACTER.from_profile_record(character)
		if not parsed.get("ok", false):
			return _failure("角色数据无效：%s" % parsed.get("error", "unknown"))
		var pc: PlayableCharacter = parsed["character"]
		var cid: String = pc.identity["character_id"]
		if by_id.has(cid):
			return _failure("档案中存在重复的角色ID。")
		by_id[cid] = character
	var selected_id: String = profile["selected_character_id"]
	if not by_id.has(selected_id):
		return _failure("所选角色不在此档案中。")
	return {
		"ok": true,
		"selection": {
			"character": by_id[selected_id],
			"playable": true,
		},
	}


func create_playable_character(
	profile_id: String,
	expected_profile_revision: int,
	raw_name: String,
	class_id: String,
	body_type: String = "male"
) -> Dictionary:
	if not _is_profile_id(profile_id):
		return _failure("档案ID无效。")
	if expected_profile_revision < 1 or expected_profile_revision >= 9007199254740991:
		return _failure("档案修订无效。")
	if not _pending_profile_id.is_empty():
		return _failure("上一笔档案创建结果尚未确认，暂不能创建角色。")
	var directory_error: String = _ensure_profiles_directory()
	if not directory_error.is_empty():
		return _failure(directory_error)
	var directory_lease: Variant = ARCHIVE_FILE_LEASE.new()
	var lock_result: Dictionary = directory_lease.try_acquire(_profiles_directory)
	if not lock_result.get("ok", false):
		return _failure("无法创建角色：%s" % lock_result.get("error", "unknown"))
	var result: Dictionary = _create_playable_character_with_lease(
		directory_lease,
		profile_id,
		expected_profile_revision,
		raw_name,
		class_id,
		body_type
	)
	if not directory_lease.release():
		var release_error: String = directory_lease.get_last_error()
		if result.get("ok", false):
			result["warning"] = "角色已创建，但目录租约释放失败：%s" % release_error
		else:
			result["error"] = "%s；目录租约释放失败：%s" % [
				result.get("error", "角色创建失败"),
				release_error,
			]
	return result


func _create_playable_character_with_lease(
	directory_lease: Variant,
	profile_id: String,
	expected_profile_revision: int,
	raw_name: String,
	class_id: String,
	body_type: String
) -> Dictionary:
	var catalog: Dictionary = _scan_profiles(directory_lease)
	if not catalog.get("ok", false):
		return catalog
	if not catalog.get("all_valid", false):
		return _failure("存在无法完整验证的档案，已停止创建角色。")
	var target: Dictionary = {}
	for profile: Dictionary in catalog["profiles"]:
		if profile["profile_id"] == profile_id:
			target = profile
	if target.is_empty():
		return _failure("未找到目标档案。")
	var profile_lease: Variant = ARCHIVE_FILE_LEASE.new()
	var profile_lock: Dictionary = profile_lease.try_acquire(_profiles_directory, profile_id)
	if not profile_lock.get("ok", false):
		profile_lease.release()
		return _failure("无法取得档案租约：%s" % profile_lock.get("error", "unknown"))
	var result := _commit_playable_character(
		directory_lease,
		target,
		expected_profile_revision,
		raw_name,
		class_id,
		body_type
	)
	if not profile_lease.release():
		var release_error: String = profile_lease.get_last_error()
		if result.get("ok", false):
			result["warning"] = "角色已创建，但档案租约释放失败：%s" % release_error
		else:
			result["error"] = "%s；档案租约释放失败：%s" % [
				result.get("error", "角色创建失败"),
				release_error,
			]
	return result


func _commit_playable_character(
	directory_lease: Variant,
	target: Dictionary,
	expected_profile_revision: int,
	raw_name: String,
	class_id: String,
	body_type: String
) -> Dictionary:
	var latest: Dictionary = _read_published_candidate(directory_lease, target["file_name"])
	if not latest.get("ok", false):
		return latest
	if latest["read_only"]:
		return _failure("旧版角色档案只读，无法创建新角色。")
	if latest["profile_id"] != target["profile_id"] or int(latest["revision"]) != expected_profile_revision:
		return _failure("档案已被其他操作修改，请刷新后重试。")
	var candidate: Dictionary = latest["data"].duplicate(true)
	var existing_characters: Array = candidate.get("characters", [])
	if existing_characters.size() >= 6:
		return _failure("该档案角色数量已达上限（6 个）。")

	var name_res: Dictionary = UNICODE_NORMALIZER.normalize_character_name(raw_name)
	if not name_res.get("ok", false):
		return _failure("角色姓名无效：%s" % name_res.get("error", "unknown"))
	var normalized_name: String = name_res["character_name"]
	var command_id := Crypto.new().generate_random_bytes(16).hex_encode()
	var command := {
		"command_id": command_id,
		"expected_profile_revision": expected_profile_revision,
		"name": normalized_name,
		"class_id": class_id,
		"appearance": {
			"body_type": body_type,
			"skin_tone_id": "ivory",
			"hairstyle_id": "high_knot",
			"outfit_palette_id": "indigo",
		},
	}
	var alloc := CREATION.allocation_candidate(command, target["profile_id"], int(candidate["settlement_next_id"]))
	if not alloc.get("ok", false):
		return _failure("角色参数无效：%s" % alloc.get("error", "unknown"))
	var seed_bytes := Crypto.new().generate_random_bytes(32)
	var random_state := {
		"algorithm": RANDOM_STREAM.ALGORITHM,
		"seed_hex": seed_bytes.hex_encode(),
		"next_block": 0,
	}
	var created_at := Time.get_datetime_string_from_system(true) + "Z"
	var id_res := CREATION.initial_identity(
		command,
		target["profile_id"],
		alloc["identity"],
		created_at,
		random_state
	)
	if not id_res.get("ok", false):
		return _failure("角色身份生成失败：%s" % id_res.get("error", "unknown"))
	var new_name_key := str(id_res["identity"]["name"]).to_lower()
	for existing: Variant in existing_characters:
		if existing is Dictionary and str(existing.get("identity", {}).get("name", "")).to_lower() == new_name_key:
			return _failure("该档案中已存在同名角色。")
	var pc_res := PLAYABLE_CHARACTER.create_new(id_res["identity"])
	if not pc_res.get("ok", false):
		return pc_res
	var pc: PlayableCharacter = pc_res["character"]
	var record := pc.to_profile_record()
	candidate["characters"].append(record)
	candidate["character_creation_events"].append({
		"phase": "committed",
		"identity": alloc["identity"],
		"command": command,
		"created_at_utc": created_at,
	})
	candidate["settlement_next_id"] = int(candidate["settlement_next_id"]) + 1
	candidate["selected_character_id"] = pc.identity["character_id"]
	candidate["revision"] = expected_profile_revision + 1

	var validation := _validate_profile(candidate, target["file_name"])
	if not validation.get("ok", false):
		return _failure("创建角色后档案校验失败：%s" % validation.get("error", "unknown"))
	var serialized: PackedByteArray = (JSON.stringify(candidate, "\t", true, true) + "\n").to_utf8_buffer()
	var temporary_name := ".%s.create_char.tmp" % target["profile_id"]
	var directory := DirAccess.open(_profiles_directory)
	if directory == null:
		return _failure("无法检查档案临时文件。")
	if directory.file_exists(temporary_name) or directory.dir_exists(temporary_name):
		return _failure("存在未决档案临时文件，正式档案保持不变。")
	var publish_result: Dictionary = directory_lease.publish_bytes(
		_profiles_directory, temporary_name, target["file_name"], serialized, true
	)
	var published := _read_published_candidate(directory_lease, target["file_name"])
	if published.get("ok", false) and published.get("bytes") == serialized:
		return {
			"ok": true,
			"profile": published,
			"character": record,
			"recovered": not publish_result.get("ok", false),
		}
	return _failure("角色创建未提交：%s" % publish_result.get("error", "正式档案保持原值"))


func save_playable_character(
	profile_id: String,
	expected_profile_revision: int,
	character_record: Dictionary
) -> Dictionary:
	if not _is_profile_id(profile_id):
		return _failure("档案ID无效。")
	if expected_profile_revision < 1 or expected_profile_revision >= 9007199254740991:
		return _failure("档案修订无效。")
	var parsed := PLAYABLE_CHARACTER.from_profile_record(character_record)
	if not parsed.get("ok", false):
		return _failure("保存的角色数据无效：%s" % parsed.get("error", "unknown"))
	var directory_error: String = _ensure_profiles_directory()
	if not directory_error.is_empty():
		return _failure(directory_error)
	var directory_lease: Variant = ARCHIVE_FILE_LEASE.new()
	var lock_result: Dictionary = directory_lease.try_acquire(_profiles_directory)
	if not lock_result.get("ok", false):
		return _failure("无法保存进度：%s" % lock_result.get("error", "unknown"))
	var result := _save_playable_character_with_lease(
		directory_lease,
		profile_id,
		expected_profile_revision,
		character_record
	)
	if not directory_lease.release():
		var release_error: String = directory_lease.get_last_error()
		if result.get("ok", false):
			result["warning"] = "进度已保存，但目录租约释放失败：%s" % release_error
		else:
			result["error"] = "%s；目录租约释放失败：%s" % [
				result.get("error", "保存进度失败"),
				release_error,
			]
	return result


func _save_playable_character_with_lease(
	directory_lease: Variant,
	profile_id: String,
	expected_profile_revision: int,
	character_record: Dictionary
) -> Dictionary:
	var catalog: Dictionary = _scan_profiles(directory_lease)
	if not catalog.get("ok", false):
		return catalog
	var target: Dictionary = {}
	for profile: Dictionary in catalog.get("profiles", []):
		if profile["profile_id"] == profile_id:
			target = profile
	if target.is_empty():
		return _failure("未找到目标档案。")
	var profile_lease: Variant = ARCHIVE_FILE_LEASE.new()
	var profile_lock: Dictionary = profile_lease.try_acquire(_profiles_directory, profile_id)
	if not profile_lock.get("ok", false):
		profile_lease.release()
		return _failure("无法取得档案保存租约：%s" % profile_lock.get("error", "unknown"))
	var result := _commit_playable_character_save(
		directory_lease, target, expected_profile_revision, character_record
	)
	if not profile_lease.release():
		var release_error: String = profile_lease.get_last_error()
		if result.get("ok", false):
			result["warning"] = "进度已保存，但档案租约释放失败：%s" % release_error
		else:
			result["error"] = "%s；档案租约释放失败：%s" % [
				result.get("error", "保存进度失败"),
				release_error,
			]
	return result


func _commit_playable_character_save(
	directory_lease: Variant,
	target: Dictionary,
	expected_profile_revision: int,
	character_record: Dictionary
) -> Dictionary:
	var latest: Dictionary = _read_published_candidate(directory_lease, target["file_name"])
	if not latest.get("ok", false):
		return latest
	if latest["read_only"]:
		return _failure("旧版角色档案只读，无法保存。")
	if latest["profile_id"] != target["profile_id"] or int(latest["revision"]) != expected_profile_revision:
		return _failure("档案修订已过期，请重新载入。")
	var candidate: Dictionary = latest["data"].duplicate(true)
	var target_cid: String = character_record["identity"]["character_id"]
	var updated := false
	for idx: int in range(candidate["characters"].size()):
		if candidate["characters"][idx]["identity"]["character_id"] == target_cid:
			candidate["characters"][idx] = character_record.duplicate(true)
			updated = true
			break
	if not updated:
		return _failure("未找到要保存的角色。")
	candidate["selected_character_id"] = target_cid
	candidate["revision"] = expected_profile_revision + 1
	var validation := _validate_profile(candidate, target["file_name"])
	if not validation.get("ok", false):
		return _failure("保存后档案校验失败：%s" % validation.get("error", "unknown"))
	var serialized: PackedByteArray = (JSON.stringify(candidate, "\t", true, true) + "\n").to_utf8_buffer()
	var temporary_name := ".%s.save_char.tmp" % target["profile_id"]
	var directory := DirAccess.open(_profiles_directory)
	if directory == null:
		return _failure("无法检查档案临时文件。")
	if directory.file_exists(temporary_name) or directory.dir_exists(temporary_name):
		return _failure("存在未决保存临时文件，正式档案保持不变。")
	var publish_result: Dictionary = directory_lease.publish_bytes(
		_profiles_directory, temporary_name, target["file_name"], serialized, true
	)
	var published := _read_published_candidate(directory_lease, target["file_name"])
	if published.get("ok", false) and published.get("bytes") == serialized:
		return {
			"ok": true,
			"profile": published,
			"recovered": not publish_result.get("ok", false),
		}
	return _failure("保存进度失败：%s" % publish_result.get("error", "正式档案保持原值"))


func select_playable_character(
	profile_id: String,
	expected_profile_revision: int,
	character_id: String
) -> Dictionary:
	return _mutate_playable_profile(
		profile_id,
		expected_profile_revision,
		"切换角色",
		func(candidate: Dictionary) -> Dictionary:
			var found := false
			for ch: Variant in candidate.get("characters", []):
				if ch is Dictionary and ch.get("identity", {}).get("character_id") == character_id:
					found = true
					break
			if not found:
				return _failure("未找到要切换的角色。")
			candidate["selected_character_id"] = character_id
			return {"ok": true}
	)


func delete_playable_character(
	profile_id: String,
	expected_profile_revision: int,
	character_id: String
) -> Dictionary:
	return _mutate_playable_profile(
		profile_id,
		expected_profile_revision,
		"删除角色",
		func(candidate: Dictionary) -> Dictionary:
			var chars: Array = candidate.get("characters", [])
			var removed_idx := -1
			for i: int in range(chars.size()):
				if chars[i] is Dictionary and chars[i].get("identity", {}).get("character_id") == character_id:
					removed_idx = i
					break
			if removed_idx == -1:
				return _failure("未找到要删除的角色。")
			var trade: Dictionary = chars[removed_idx].playable_state.get("player_trade", {})
			if not trade.get("pending", {}).is_empty():
				return _failure("请先回到原房间完成待决交易。")
			for entry: Dictionary in trade.get("journal", {}).values():
				if entry.get("acks", []).size() != 2:
					return _failure("仍有玩家未确认交易结果，请先重开原房间完成结算。")
			chars.remove_at(removed_idx)
			candidate["character_deletion_events"].append({
				"character_id": character_id,
				"deleted_at_utc": Time.get_datetime_string_from_system(true) + "Z",
			})
			if candidate.get("selected_character_id") == character_id:
				candidate["selected_character_id"] = (
					chars[0]["identity"]["character_id"] if not chars.is_empty() else null
				)
			return {"ok": true}
	)


func _mutate_playable_profile(
	profile_id: String,
	expected_profile_revision: int,
	action_label: String,
	mutator: Callable
) -> Dictionary:
	if not _is_profile_id(profile_id):
		return _failure("档案ID无效。")
	if expected_profile_revision < 1 or expected_profile_revision >= 9007199254740991:
		return _failure("档案修订无效。")
	var directory_error: String = _ensure_profiles_directory()
	if not directory_error.is_empty():
		return _failure(directory_error)
	var directory_lease: Variant = ARCHIVE_FILE_LEASE.new()
	var lock_result: Dictionary = directory_lease.try_acquire(_profiles_directory)
	if not lock_result.get("ok", false):
		return _failure("无法%s：%s" % [action_label, lock_result.get("error", "unknown")])
	var result := _mutate_playable_profile_with_lease(
		directory_lease, profile_id, expected_profile_revision, action_label, mutator
	)
	if not directory_lease.release():
		var release_error: String = directory_lease.get_last_error()
		if result.get("ok", false):
			result["warning"] = "%s已提交，但目录租约释放失败：%s" % [action_label, release_error]
		else:
			result["error"] = "%s；目录租约释放失败：%s" % [result.get("error", "%s失败" % action_label), release_error]
	return result


func _mutate_playable_profile_with_lease(
	directory_lease: Variant,
	profile_id: String,
	expected_profile_revision: int,
	action_label: String,
	mutator: Callable
) -> Dictionary:
	var catalog: Dictionary = _scan_profiles(directory_lease)
	if not catalog.get("ok", false):
		return catalog
	var target: Dictionary = {}
	for profile: Dictionary in catalog.get("profiles", []):
		if profile["profile_id"] == profile_id:
			target = profile
	if target.is_empty():
		return _failure("未找到目标档案。")
	var profile_lease: Variant = ARCHIVE_FILE_LEASE.new()
	var profile_lock: Dictionary = profile_lease.try_acquire(_profiles_directory, profile_id)
	if not profile_lock.get("ok", false):
		profile_lease.release()
		return _failure("无法取得档案租约：%s" % profile_lock.get("error", "unknown"))
	var latest: Dictionary = _read_published_candidate(directory_lease, target["file_name"])
	var result: Dictionary = {}
	if not latest.get("ok", false):
		result = latest
	elif latest["read_only"]:
		result = _failure("旧版角色档案只读，无法%s。" % action_label)
	elif latest["profile_id"] != target["profile_id"] or int(latest["revision"]) != expected_profile_revision:
		result = _failure("档案修订已过期，请刷新后重试。")
	else:
		var candidate: Dictionary = latest["data"].duplicate(true)
		var mutate_res: Dictionary = mutator.call(candidate)
		if not mutate_res.get("ok", false):
			result = mutate_res
		else:
			candidate["revision"] = expected_profile_revision + 1
			var validation := _validate_profile(candidate, target["file_name"])
			if not validation.get("ok", false):
				result = _failure("%s后档案校验失败：%s" % [action_label, validation.get("error", "unknown")])
			else:
				var serialized: PackedByteArray = (JSON.stringify(candidate, "\t", true, true) + "\n").to_utf8_buffer()
				var temporary_name := ".%s.mutate.tmp" % target["profile_id"]
				var publish_result: Dictionary = directory_lease.publish_bytes(
					_profiles_directory, temporary_name, target["file_name"], serialized, true
				)
				var published := _read_published_candidate(directory_lease, target["file_name"])
				if published.get("ok", false) and published.get("bytes") == serialized:
					result = {"ok": true, "profile": published, "recovered": not publish_result.get("ok", false)}
				else:
					result = _failure("%s失败：%s" % [action_label, publish_result.get("error", "正式档案保持原值")])
	if not profile_lease.release():
		var release_error: String = profile_lease.get_last_error()
		if result.get("ok", false):
			result["warning"] = "%s已提交，但档案租约释放失败：%s" % [action_label, release_error]
		else:
			result["error"] = "%s；档案租约释放失败：%s" % [result.get("error", "%s失败" % action_label), release_error]
	return result


static func _legacy_integer(value: Variant, expected: int) -> bool:
	return (value is int or value is float) and value == expected


func _is_empty_profile(profile: Dictionary) -> bool:
	var data: Dictionary = profile.get("data", {})
	return (
		data.get("selected_character_id") == null
		and data.get("characters") is Array
		and data["characters"].is_empty()
		and data.get("worlds") is Dictionary
		and data["worlds"].is_empty()
		and int(data.get("character_session_next_id", -1)) == 0
		and int(data.get("settlement_next_id", -1)) == 0
	)


func _build_empty_profile(
		profile_id: String,
		profile_name: String,
		settings_override: Variant = null
) -> Dictionary:
	if not _template["ok"]:
		return _failure(_template["error"])
	var settings_result := _resolve_creation_settings(settings_override)
	if not settings_result["ok"]:
		return settings_result
	var profile: Dictionary = _template["data"].duplicate(true)
	profile["profile_id"] = profile_id
	profile["profile_name"] = profile_name
	profile["settings"] = settings_result["settings"]
	return {"ok": true, "data": profile}


func _resolve_creation_settings(settings: Variant) -> Dictionary:
	if settings == null:
		var result := SETTINGS_CONFIG.read()
		if not result["ok"]:
			return result
		settings = result["data"]["default_settings"]
	var error := SETTINGS_CONFIG.validate_settings(settings)
	if not error.is_empty():
		return _failure("档案设置无效：%s" % error)
	return {"ok": true, "settings": settings.duplicate(true)}


func _read_published_candidate(
		directory_lease: Variant,
		file_name: String
) -> Dictionary:
	var read_result: Dictionary = directory_lease.read_profile_candidate(
		_profiles_directory,
		file_name
	)
	if not read_result.get("ok", false):
		return _failure(read_result.get("error", "档案回读失败"))
	return _decode_profile(read_result["bytes"], file_name)


func _ensure_profiles_directory() -> String:
	if not _profiles_directory_error.is_empty():
		return _profiles_directory_error
	if DirAccess.dir_exists_absolute(_profiles_directory):
		return ""
	var error: Error = DirAccess.make_dir_recursive_absolute(_profiles_directory)
	if error != OK and not DirAccess.dir_exists_absolute(_profiles_directory):
		return "无法创建档案目录：%s" % error_string(error)
	return ""


func _is_profile_id(profile_id: String) -> bool:
	if profile_id.length() != 40 or not profile_id.begins_with("profile_"):
		return false
	for index: int in range(8, profile_id.length()):
		var codepoint: int = profile_id.unicode_at(index)
		if not (codepoint in range(48, 58) or codepoint in range(97, 103)):
			return false
	return true


func import_legacy_profile(legacy_profile_id: String, new_profile_name: String) -> Dictionary:
	if not _is_profile_id(legacy_profile_id):
		return _failure("旧版档案ID无效。")
	var catalog: Dictionary = list_profiles()
	if not catalog.get("ok", false):
		return catalog
	var legacy_profile: Dictionary = {}
	for p: Dictionary in catalog.get("profiles", []):
		if p["profile_id"] == legacy_profile_id:
			legacy_profile = p
			break
	if legacy_profile.is_empty():
		return _failure("未找到目标旧版档案。")
	if not legacy_profile.get("read_only", false):
		return _failure("该档案已是可游玩档案，无需迁移。")
	var legacy_char: Dictionary = legacy_profile.get("selection", {}).get("character", {})
	if legacy_char.is_empty():
		return _failure("旧版档案缺少角色数据。")
	var legacy_id: Dictionary = legacy_char.get("identity", {})
	var char_name: String = str(legacy_id.get("name", "侠士"))
	var char_class: String = str(legacy_id.get("class_id", "sword"))
	var body_type: String = str(legacy_id.get("appearance", {}).get("body_type", "male"))
	var events_count: int = (legacy_char.get("local_journey", {}).get("events", []) as Array).size()

	var created_profile := create_profile(new_profile_name, legacy_profile["data"]["settings"])
	if not created_profile.get("ok", false):
		return created_profile
	var new_profile: Dictionary = created_profile["profile"]
	var new_pid: String = new_profile["profile_id"]

	var created_char := create_playable_character(
		new_pid,
		int(new_profile["revision"]),
		char_name,
		char_class,
		body_type
	)
	if not created_char.get("ok", false):
		return created_char
	if events_count > 0:
		var parsed := PLAYABLE_CHARACTER.from_profile_record(created_char["character"])
		if parsed.get("ok", false):
			var pc: PlayableCharacter = parsed["character"]
			pc.grant_xp(mini(events_count * 15, 300))
			var saved := save_playable_character(
				new_pid,
				int(created_char["profile"]["revision"]),
				pc.to_profile_record()
			)
			if saved.get("ok", false):
				return {"ok": true, "profile": saved["profile"], "character": pc.to_profile_record()}
	return {"ok": true, "profile": created_char["profile"], "character": created_char["character"]}


func _failure(error: String) -> Dictionary:
	return {
		"ok": false,
		"error": error,
	}
