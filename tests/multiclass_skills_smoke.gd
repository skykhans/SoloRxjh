extends SceneTree

const PLAYABLE_CHARACTER: Script = preload("res://scripts/gameplay/playable_character.gd")
const XUANBO_WORLD_SCRIPT: Script = preload("res://scripts/gameplay/xuanbo_world.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not _all_classes():
		return
	var cases := [
		["sword", "剑客甲", "清风剑法·一式", "长虹贯日·二式", "太极剑气·正", "天外飞仙·正", "lawful"],
		["blade", "刀客乙", "力劈华山·一式", "狂风刀法·二式", "血魔狂刀·邪", "修罗灭世斩·邪", "evil"],
		["spear", "枪客丙", "金蛇狂舞·一式", "追魂夺命枪·二式", "盘龙七探·正", "百鸟朝凤·正", "lawful"],
		["physician", "医师丁", "回春术·一式", "妙手仁心·二式", "太极回生诀·正", "九转还魂阵·正", "lawful"],
	]
	var pcs := {}
	for c: Array in cases:
		var class_id: String = c[0]
		var identity := {
			"character_id": "char_%s_01" % class_id,
			"name": c[1],
			"class_id": class_id,
			"appearance": {
				"body_type": "male",
				"skin_tone_id": "ivory",
				"hairstyle_id": "high_knot",
				"outfit_palette_id": "indigo",
			},
			"created_at_utc": "2026-04-12T12:00:00Z",
		}
		var res: Dictionary = PLAYABLE_CHARACTER.create_new(identity)
		if not _require(res.get("ok", false), "create_new failed for %s: %s" % [class_id, res.get("error", "")]):
			return
		var pc = res["character"]
		if not _require(pc.skill.get("name", "") == c[2], "%s skill_1 mismatch: %s" % [class_id, pc.skill.get("name", "")]):
			return

		pc.apply_customization_draft({"level": 4})
		pc.total_kills = 6
		pc.quest["status"] = "rewarded"
		pc.qianzhu_quest["status"] = "rewarded"

		var r1: Dictionary = pc.advance_rank()
		if not _require(r1.get("ok", false) and pc.skill_2.get("name", "") == c[3], "%s skill_2 mismatch: %s" % [class_id, pc.skill_2.get("name", "")]):
			return
		var r2: Dictionary = pc.advance_rank_2(c[6])
		if not _require(r2.get("ok", false) and pc.skill_3.get("name", "") == c[4], "%s skill_3 mismatch: %s" % [class_id, pc.skill_3.get("name", "")]):
			return
		var r3: Dictionary = pc.advance_rank_3()
		if not _require(r3.get("ok", false) and pc.skill_4.get("name", "") == c[5], "%s skill_4 mismatch: %s" % [class_id, pc.skill_4.get("name", "")]):
			return
		pc.apply_customization_draft({"level": 6})
		pc.martial_merit = 200
		var r4: Dictionary = pc.advance_rank_4()
		if not _require(r4.get("ok", false) and str(pc.skill_4.get("name", "")).ends_with("·四转"), "%s rank 4 mismatch" % class_id):
			return
		var r5: Dictionary = pc.advance_higher_rank()
		if not _require(r5.get("ok", false) and str(pc.skill_4.get("name", "")).ends_with("·五转"), "%s rank 5 mismatch: %s" % [class_id, pc.skill_4.get("name", "")]):
			return
		pc.apply_customization_draft({"level": 170})
		pc.martial_merit = 900
		if not _require(not pc.allocate_qigong("anti_qigong").ok, "Early ascension qigong"):
			return
		for stage in range(1, 8):
			var req: Dictionary = pc.next_higher_rank_req()
			var result: Dictionary = pc.advance_higher_rank()
			if not _require(result.ok and req.ascension_stage == stage and pc.rank == stage + 5 and pc.skill_4.name.ends_with("升天%s式" % "一二三四五六七"[stage - 1]), "Wrong ascension stage %d" % stage):
				return
		if not _require(not pc.advance_higher_rank().ok and pc.allocate_qigong("anti_qigong").ok, "Rank cap or qigong gate failed"):
			return
		pcs[class_id] = pc

	# Verify distinct ascension names across classes
	if not _require(
		str(pcs["blade"].skill_4.get("name", "")).begins_with("修罗血海斩")
		and str(pcs["spear"].skill_4.get("name", "")).begins_with("苍龙破军枪")
		and str(pcs["physician"].skill_4.get("name", "")).begins_with("九转济世诀"),
		"ascension skill names should differ by class"
	):
		return

	# Verify class-exclusive passive qigong allocation, isolation, and bonuses
	var sword_pc = pcs["sword"]
	sword_pc.qigong_points = 2
	var bad_qg: Dictionary = sword_pc.allocate_qigong("miao_shou")
	if not _require(not bad_qg.get("ok", true), "sword should not allocate physician qigong"):
		return
	var sword_atk_before: int = int(sword_pc.effective_stats()["attack"])
	var ok_qg: Dictionary = sword_pc.allocate_qigong("jian_xin")
	if not _require(ok_qg.get("ok", false) and int(sword_pc.effective_stats()["attack"]) == sword_atk_before + 2 and sword_pc.qigong_crit_bonus() > 0.02, "jian_xin should boost sword atk & crit"):
		return

	var blade_pc = pcs["blade"]
	blade_pc.qigong_points = 1
	var blade_def_before: int = int(blade_pc.effective_stats()["defense"])
	if not _require(blade_pc.allocate_qigong("kuang_dao").get("ok", false) and int(blade_pc.effective_stats()["defense"]) == blade_def_before + 3, "kuang_dao should boost blade def"):
		return

	var spear_pc = pcs["spear"]
	spear_pc.qigong_points = 1
	var spear_atk_before: int = int(spear_pc.effective_stats()["attack"])
	if not _require(spear_pc.allocate_qigong("po_jun").get("ok", false) and int(spear_pc.effective_stats()["attack"]) == spear_atk_before + 3, "po_jun should boost spear atk"):
		return

	# Verify blade AoE cleave on Q and physician healing on Q/R in XuanboWorld
	if not _require(float(blade_pc.skill.get("aoe_radius", 0.0)) >= 2.0, "blade Q should have AoE radius"):
		return
	var physician_pc = pcs["physician"]
	physician_pc.qigong_points = 1
	var phys_mp_before: int = int(physician_pc.effective_stats()["max_mp"])
	if not _require(physician_pc.allocate_qigong("miao_shou").get("ok", false) and int(physician_pc.effective_stats()["max_mp"]) == phys_mp_before + 18 and physician_pc.qigong_heal_bonus() == 5, "miao_shou should boost mp & heal"):
		return
	if not _require(int(physician_pc.skill.get("heal_hp", 0)) == 25 and int(physician_pc.skill_2.get("heal_hp", 0)) == 45, "physician Q/R heal_hp mismatch"):
		return

	var world: Node3D = XUANBO_WORLD_SCRIPT.new()
	world.set("_pc", physician_pc)
	root.add_child(world)
	await process_frame

	var monsters: Array = world.get("_monsters")
	if not _require(monsters.size() >= 2, "expected monsters spawned"):
		return
	var player: Node3D = world.get("_player")
	var m0_pos: Vector3 = monsters[0]["body"].global_position
	player.global_position = m0_pos + Vector3(0.0, 0.0, 2.0)
	monsters[0].hp = 10000
	world.set("_selected_monster_index", 0)
	physician_pc.hp = 50
	var hp_before: int = physician_pc.hp
	world.call("_on_hotbar_action", "skill_1")
	if not _require(physician_pc.hp > hp_before, "physician Q skill should heal HP"):
		return

	var ui = world.get("_ui")
	ui.open_panel("skills", physician_pc)
	var buttons: Array = ui.get("_panel_body").find_children("*", "Button", true, false)
	if not _require(buttons.size() == 55 and buttons[3].disabled and buttons[4].text == "R", "Missing skill book bindings"):
		return
	buttons[4].pressed.emit()
	var mp_before: int = physician_pc.mp
	world.call("_on_hotbar_action", "skill_2")
	if not _require(physician_pc.skill_2.id == "teaching_physician_first" and physician_pc.mp == mp_before, "Changing slots bypassed cooldown"):
		return
	var moved_hp: int = physician_pc.hp
	world.call("_on_hotbar_action", "skill_1")
	if not _require(physician_pc.mp == mp_before - 20 and physician_pc.hp == moved_hp + 50, "Swapped skill lost its healing or cost"):
		return
	if not _require(physician_pc.assign_skill_slot(2, "advanced_lawful_physician_r4").ok and physician_pc.assign_skill_slot(2, "teaching_physician_first").ok and world.call("_skill_cooldown", physician_pc.skill_2) > 0, "Unequipping reset cooldown"):
		return
	await process_frame
	buttons = ui.get("_panel_body").find_children("*", "Button", true, false)
	buttons[1].pressed.emit()
	if not _require(ui.get("_panel_title").text.ends_with("普通武功（39）"), "Wrong physician catalog"):
		return
	await process_frame
	buttons = ui.get("_panel_body").find_children("*", "Button", true, false)
	buttons[2].pressed.emit()
	if not _require(ui.get("_panel_title").text.ends_with("升天武功（22）"), "Wrong ascension catalog"):
		return
	if not _check_book(sword_pc):
		return
	world.queue_free()
	await process_frame
	print("PASS multiclass_skills_smoke.gd")
	quit(0)


func _require(cond: bool, msg: String) -> bool:
	if cond:
		return true
	push_error("multiclass_skills_smoke failed: %s" % msg)
	quit(1)
	return false


func _check_book(pc: PlayableCharacter) -> bool:
	if not _require(pc.learned_skills.size() == 13 and pc.assign_skill_slot(4, "advanced_lawful_sword_r4").ok, "Prior promotion lost"):
		return false
	var record := pc.to_profile_record()
	record.playable_state.skill_4.mp_cost = -100
	record.playable_state.skill_3 = record.playable_state.skill_2
	var restored: PlayableCharacter = PlayableCharacter.from_profile_record(record).character
	if not _require(restored.skill_4 == pc.skill_4 and restored.skill_3 == pc.skill_3, "Stored skill attributes or duplicate bindings trusted"):
		return false
	if not _require(restored.apply_customization_draft({"rank": 5}).ok and restored.skill_4.id == pc.skill_4.id and not restored.assign_skill_slot(1, pc.learned_skills.back().id).ok, "Lowering rank failed to keep only eligible bindings"):
		return false
	restored.martial_merit = 900
	var promoted := restored.advance_higher_rank()
	if not _require(promoted.ok and promoted.skill_name.ends_with("升天一式") and restored.skill_4.id == pc.skill_4.id, "Promotion replaced a custom binding"):
		return false
	if not _require(restored.apply_customization_draft({"route": "evil"}).ok and not restored.assign_skill_slot(4, pc.skill_4.id).ok and not restored.assign_skill_slot(2, "teaching_blade_first").ok, "Other class or route accepted"):
		return false
	return _require(restored.apply_customization_draft({"rank": 0}).ok and not restored.assign_skill_slot(2, restored.skill.id).ok, "Locked slot accepted")


func _all_classes() -> bool:
	var ids := PlayableCharacter.IDENTITY_VALIDATOR.CLASS_IDS
	if not _require(ids.size() == 14 and PlayableCharacter.CLASS_QIGONG_MAP.size() == ids.size(), "Class and specialty sets differ"):
		return false
	var seen := {}
	for cid: String in ids:
		var result := PlayableCharacter.create_new({
			"character_id": "class_" + cid, "name": "试练弟子", "class_id": cid,
			"appearance": {"body_type": "female" if cid == "dongling_shennv" else "male", "skin_tone_id": "ivory", "hairstyle_id": "high_knot", "outfit_palette_id": "indigo"},
			"created_at_utc": "2026-12-14T00:00:00Z",
		})
		if not _require(result.ok, "Failed to create " + cid):
			return false
		var pc: PlayableCharacter = result.character
		var spec: Dictionary = PlayableCharacter.CLASS_QIGONG_MAP[cid]
		var before := pc.calculated_stats()
		pc.qigong_points = 2
		if not _require(pc.allocate_qigong(spec.id).ok and not seen.has(spec.id), "Missing specialty for " + cid):
			return false
		seen[spec.id] = true
		var after := pc.calculated_stats()
		for stat: String in before:
			var bonus_key := "attack" if stat in ["attack_low", "attack_high"] else stat
			if not _require(after[stat] == before[stat] + spec.bonuses.get(bonus_key, 0), "Specialty bonus mismatch " + cid + stat):
				return false
		for side: String in ["lawful", "evil"]:
			for job_rank in range(2, 13):
				if not _require(pc.apply_customization_draft({"route": side, "rank": job_rank}).ok, "Cannot set rank"):
					return false
				var slot := pc.skill_3 if job_rank == 2 else pc.skill_4
				if not _require(cid in slot.id and side in slot.id and not seen.has(slot.id), "Invalid skill identity " + slot.id):
					return false
				seen[slot.id] = true
				var restored: PlayableCharacter = PlayableCharacter.from_profile_record(pc.to_profile_record()).character
				if not _require(restored.qigong[spec.id] == 1 and restored.skill_4 == pc.skill_4 and restored.skill_3 == pc.skill_3, "Skill reload failed " + cid):
					return false
		if not _require(pc.apply_customization_draft({"rank": 0}).ok and pc.skill_2.is_empty() and pc.skill_3.is_empty() and pc.skill_4.is_empty(), "Lower rank retained locked skills"):
			return false
	return true
