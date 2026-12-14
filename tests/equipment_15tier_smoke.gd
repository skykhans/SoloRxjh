extends SceneTree

const PLAYABLE_CHARACTER: Script = preload("res://scripts/gameplay/playable_character.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var res: Dictionary = PLAYABLE_CHARACTER.create_new({
		"character_id": "char_equip_15_01",
		"name": "锻造测试",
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
	pc.silver = 100000
	pc.add_item("material_enhance_stone", 30)
	pc.add_item("material_fire_stone", 2)
	pc.add_item("material_awakening_stone", 2)
	pc.add_item("material_jade_qiyu", 1)
	pc.add_item("material_evolution_core", 1)
	pc.add_item("consumable_tianchi_elixir", 5)
	pc.add_item("orb_attack_t4", 1)
	pc.add_item("bracer_iron", 1)
	pc.add_item("cape_shenglong", 1)

	# 1. Equip 14-slot accessories & aux cape
	for idx: int in range(pc.inventory.size() - 1, -1, -1):
		var iid: String = str(pc.inventory[idx]["item_id"])
		if iid in ["bracer_iron", "cape_shenglong"]:
			var er: Dictionary = pc.equip_from_inventory(idx)
			if not _require(er.get("ok", false), "Failed to equip %s" % iid):
				return

	# 2. Enhance weapon to +15 deterministically
	for _i: int in range(15):
		var enh: Dictionary = pc.enhance_equipped("weapon", false, 0.0)
		if not _require(enh.get("ok", false) and enh.get("success", false), "Failed enhance to +15"):
			return
	if not _require(int(pc.equipment_enhance["weapon"]) == 15, "Weapon should be +15"):
		return
	var over_enh: Dictionary = pc.enhance_equipped("weapon", false, 0.0)
	if not _require(not over_enh.get("ok", true), "Cannot enhance past +15"):
		return

	# 3. Element, Awakening, Qiyu Jade, Evolution, Tianchi Elixir
	if not _require(pc.apply_element_stone("weapon", "fire").get("ok", false), "Element stone failed"):
		return
	if not _require(pc.awaken_equipment("weapon", "qinglong").get("ok", false), "Awakening failed"):
		return
	if not _require(pc.socket_qiyu_jade("weapon", "atk").get("ok", false), "Qiyu jade failed"):
		return
	if not _require(pc.evolve_equipment("weapon").get("ok", false), "Evolution failed"):
		return
	for _t: int in range(4):
		if not _require(pc.use_tianchi_elixir().get("ok", false), "Tianchi elixir failed"):
			return
	if not _require(not pc.use_tianchi_elixir().get("ok", true), "Tianchi elixir should cap at 4 stacks"):
		return

	# 4. Orb equip & decompose
	if not _require(pc.equip_orb(0, "orb_attack_t4").get("ok", false), "Equip orb failed"):
		return
	var atk_with_orb := int(pc.effective_stats()["attack"])
	var dec: Dictionary = pc.decompose_orb(0)
	if not _require(dec.get("ok", false) and int(dec["returned_stones"]) == 8, "Decompose t4 orb should return 8 stones"):
		return
	if not _require(int(pc.effective_stats()["attack"]) == atk_with_orb - 32, "Attack should drop by 32 after orb decompose"):
		return

	# 5. Persistence round-trip
	var rec: Dictionary = pc.to_profile_record()
	var pc2_res: Dictionary = PLAYABLE_CHARACTER.from_profile_record(rec)
	if not _require(pc2_res.get("ok", false), "from_profile_record failed"):
		return
	var pc2 = pc2_res["character"]
	if not _require(int(pc2.equipment_enhance["weapon"]) == 15 and pc2.tianchi_stacks == 4, "15-tier enhance and tianchi_stacks must persist"):
		return

	if not _require(pc2.seal_weapon_enhance().ok, "Failed to seal +15"):
		return
	var restored = PLAYABLE_CHARACTER.from_profile_record(pc2.to_profile_record()).character
	if not _require(restored.stored_enhance_level == 15 and restored.apply_sealed_enhance().ok and restored.equipment_enhance.weapon == 15 and restored.stored_enhance_level == 0, "Stored +15 lost across reload or transfer"):
		return
	print("PASS equipment_15tier_smoke.gd")
	quit(0)


func _require(cond: bool, msg: String) -> bool:
	if not cond:
		push_error(msg)
		quit(1)
		return false
	return true
