extends SceneTree

const PLAYABLE_CHARACTER: Script = preload("res://scripts/gameplay/playable_character.gd")
const XUANBO_WORLD_SCRIPT: Script = preload("res://scripts/gameplay/xuanbo_world.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var res: Dictionary = PLAYABLE_CHARACTER.create_new({
		"character_id": "char_cfg_01",
		"name": "配置测试",
		"class_id": "sword",
		"appearance": {
			"body_type": "male",
			"skin_tone_id": "ivory",
			"hairstyle_id": "high_knot",
			"outfit_palette_id": "indigo",
		},
		"created_at_utc": "2026-12-14T00:00:00Z",
	})
	if not _require(res.get("ok", false), "create_new failed"):
		return
	var pc = res["character"]

	# 1. Valid draft with stat overrides & item grant
	var apply_res: Dictionary = pc.apply_customization_draft({
		"level": 80,
		"rank": 4,
		"route": "zheng",
		"silver": 500000,
		"martial_merit": 2500,
		"practice": 3000,
		"explicit": {"attack": 999, "max_hp": 8888},
		"grant_item_id": "material_enhance_stone",
		"grant_item_qty": 10,
	})
	if not _require(apply_res.get("ok", false) and apply_res.get("changed", false) and int(apply_res.get("revision", 0)) == 1, "Expected revision 1 after apply"):
		return
	var eff: Dictionary = pc.effective_stats()
	var calc: Dictionary = pc.calculated_stats()
	if not _require(int(eff["attack"]) == 999 and int(eff["max_hp"]) == 8888 and int(calc["attack"]) < 999, "Stat override should apply on top of calculated_stats"):
		return
	if not _require(pc.get_item_quantity("material_enhance_stone") == 10, "Item grant should add 10 stones"):
		return

	# 2. Invalid inputs must be rejected without mutating state
	var bad_lv: Dictionary = pc.apply_customization_draft({"level": 181})
	if not _require(not bad_lv.get("ok", true), "Level 181 should be rejected"):
		return
	var bad_item: Dictionary = pc.apply_customization_draft({"grant_item_id": "nonexistent_item", "grant_item_qty": 1})
	if not _require(not bad_item.get("ok", true), "Unknown item should be rejected"):
		return

	# 3. Export & Import preset round-trip + reject invalid preset
	var preset: Dictionary = pc.export_customization_preset()
	if not _require(preset.practice == 3000 and not pc.apply_customization_draft({"practice": 1.5}).ok and pc.practice == 3000, "Practice must round-trip as an integer"):
		return
	var bad_preset := preset.duplicate(true)
	bad_preset["character_id"] = "hack"
	if not _require(not pc.import_customization_preset(bad_preset).get("ok", true), "Preset with forbidden character_id must be rejected"):
		return

	# 4. Clear overrides
	var clr: Dictionary = pc.clear_all_stat_overrides()
	if not _require(clr.get("ok", false) and clr.get("changed", false) and int(pc.customization["revision"]) == 2, "Clear overrides should bump revision to 2"):
		return
	if not _require(int(pc.effective_stats()["attack"]) == int(pc.calculated_stats()["attack"]), "Cleared override should match calculated_stats"):
		return

	# 5. Profile record persistence round-trip
	var rec: Dictionary = pc.to_profile_record()
	var restored_res: Dictionary = PLAYABLE_CHARACTER.from_profile_record(rec)
	if not _require(restored_res.get("ok", false), "from_profile_record failed"):
		return
	var pc2 = restored_res["character"]
	if not _require(int(pc2.customization.get("revision", 0)) == 2 and pc2.level == 80 and pc2.rank == 4, "Customization and level/rank must persist"):
		return

	# 6. UI integration in XuanboWorld
	var world: Node3D = XUANBO_WORLD_SCRIPT.new()
	world.set("_pc", pc2)
	root.add_child(world)
	await process_frame
	var ui = world.get("_ui")
	ui.open_panel("config_center", pc2)
	await process_frame
	if not _require(ui.is_panel_open() and ui.get_current_panel_id() == "config_center", "Config center panel should open"):
		return
	ui.close_panel()

	print("PASS config_center_smoke.gd")
	quit(0)


func _require(cond: bool, msg: String) -> bool:
	if not cond:
		push_error(msg)
		quit(1)
		return false
	return true
