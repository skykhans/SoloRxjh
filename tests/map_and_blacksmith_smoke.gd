extends SceneTree

const PLAYABLE_CHARACTER: Script = preload("res://scripts/gameplay/playable_character.gd")
const XUANBO_WORLD_SCRIPT: Script = preload("res://scripts/gameplay/xuanbo_world.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var res: Dictionary = PLAYABLE_CHARACTER.create_new({
		"character_id": "char_blacksmith_01",
		"name": "铁匠测试",
		"class_id": "sword",
		"appearance": {
			"body_type": "male",
			"skin_tone_id": "ivory",
			"hairstyle_id": "high_knot",
			"outfit_palette_id": "indigo",
		},
		"created_at_utc": "2026-04-12T12:00:00Z",
	})
	if not _require(res.get("ok", false), "create_new failed"):
		return
	var pc = res["character"]
	pc.silver = 10000
	pc.add_item("material_enhance_stone", 10)
	pc.add_item("material_luck_charm", 2)
	pc.add_item("stone_diamond", 2)

	var base_atk: int = int(pc.effective_stats()["attack"])
	# +1 to +3 are 100% success
	for _i: int in range(3):
		var er: Dictionary = pc.enhance_equipped("weapon")
		if not _require(er.get("ok", false) and er.get("success", false), "expected 100% enhance +1..+3"):
			return
	if not _require(int(pc.equipment_enhance["weapon"]) == 3, "expected weapon +3"):
		return

	# +4 deterministic fail (roll 95 >= 85) should keep level 3
	var fail_r: Dictionary = pc.enhance_equipped("weapon", false, 95.0)
	if not _require(fail_r.get("ok", false) and not fail_r.get("success", true) and int(pc.equipment_enhance["weapon"]) == 3, "failed enhance should not downgrade"):
		return

	# +4 with charm (85+20=100%) and roll 95 should succeed
	var charm_r: Dictionary = pc.enhance_equipped("weapon", true, 95.0)
	if not _require(charm_r.get("ok", false) and charm_r.get("success", false) and int(pc.equipment_enhance["weapon"]) == 4, "charm should boost +4 to 100%"):
		return

	# +5 deterministic success triggers +3 resonance attack bonus (5*3 + 3 = +18 total)
	var r5: Dictionary = pc.enhance_equipped("weapon", false, 10.0)
	if not _require(r5.get("ok", false) and r5.get("success", false) and int(pc.effective_stats()["attack"]) == base_atk + 18, "expected +18 atk at weapon +5"):
		return

	# Socket and unsocket diamond
	var sr: Dictionary = pc.socket_gem("weapon", "stone_diamond")
	if not _require(sr.get("ok", false) and int(pc.effective_stats()["attack"]) == base_atk + 23, "expected +5 atk from diamond"):
		return
	var ur: Dictionary = pc.unsocket_gems("weapon")
	if not _require(ur.get("ok", false) and int(ur.get("returned", 0)) == 1 and pc.get_item_quantity("stone_diamond") == 2, "unsocket should return diamond"):
		return

	# Travel to liuzheng_pass in XuanboWorld
	var world: Node3D = XUANBO_WORLD_SCRIPT.new()
	world.set("_pc", pc)
	root.add_child(world)
	await process_frame

	world.call("_travel_to_map", "liuzheng_pass")
	await process_frame
	if not _require(world.get("_current_map_id") == "liuzheng_pass", "expected current map liuzheng_pass"):
		return
	var monsters: Array = world.get("_monsters")
	var portals: Array = world.get("_portals")
	var npcs: Array = world.get("_npcs")
	if not _require(monsters.size() >= 4 and portals.size() >= 3 and npcs.size() >= 2, "expected high-tier monsters, 2 NPCs, and 3 portals in liuzheng_pass"):
		return

	# Verify LiuZheng exclusive quest & high-tier set gear bonuses
	if not _require(pc.accept_liuzheng_quest().get("ok", false), "accept_liuzheng_quest failed"):
		return
	pc.record_monster_kill("血狼妖")
	pc.record_monster_kill("铁甲竹魔")
	var q_done: Dictionary = pc.record_monster_kill("柳正镇关兽")
	if not _require(q_done.get("liuzheng_completed", false), "expected liuzheng_quest completed after 3 kills"):
		return
	var turn_res: Dictionary = pc.turn_in_liuzheng_quest()
	if not _require(turn_res.get("ok", false) and pc.get_item_quantity("necklace_liuzheng_jade") == 1, "expected necklace_liuzheng_jade reward"):
		return
	pc.add_item("ring_liuzheng_blood", 1)
	var atk_before_ring: int = int(pc.effective_stats()["attack"])
	for idx: int in range(pc.inventory.size()):
		if pc.inventory[idx]["item_id"] == "ring_liuzheng_blood":
			pc.equip_from_inventory(idx)
			break
	if not _require(int(pc.effective_stats()["attack"]) == atk_before_ring + 10, "expected +10 atk from ring_liuzheng_blood"):
		return

	# Verify LiuZheng Guardian and Codex Master achievements
	if not _require(pc.is_achievement_unlocked("ach_liuzheng_guardian"), "expected ach_liuzheng_guardian unlocked"):
		return
	var charm_before: int = pc.get_item_quantity("material_luck_charm")
	var ach_lz: Dictionary = pc.claim_achievement("ach_liuzheng_guardian")
	if not _require(ach_lz.get("ok", false) and pc.get_item_quantity("material_luck_charm") == charm_before + 2, "expected 2 luck charms from ach_liuzheng_guardian"):
		return
	if not _require(not pc.is_achievement_unlocked("ach_codex_master"), "ach_codex_master should be locked until all 11 monsters"):
		return
	for m_name: String in PLAYABLE_CHARACTER.CODEX_MONSTERS:
		pc.record_monster_kill(m_name)
	var ach_cm: Dictionary = pc.claim_achievement("ach_codex_master")
	if not _require(ach_cm.get("ok", false), "expected ach_codex_master claimable after all 11 monsters"):
		return

	# Verify boss phase-2 enrage when HP <= 50%
	var boss: Dictionary = monsters[3]
	var base_boss_atk: int = int(boss["attack"])
	boss["hp"] = int(boss["max_hp"]) / 2
	world.call("_update_boss_telegraph", boss, 0.1, Vector3.ZERO)
	if not _require(bool(boss.get("enraged", false)) and int(boss["attack"]) > base_boss_atk, "boss should enrage at <=50% HP"):
		return

	world.queue_free()
	await process_frame
	print("PASS map_and_blacksmith_smoke.gd")
	quit(0)


func _require(cond: bool, msg: String) -> bool:
	if cond:
		return true
	push_error("map_and_blacksmith_smoke failed: %s" % msg)
	quit(1)
	return false
