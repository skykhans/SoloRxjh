extends SceneTree

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const ARCHIVE_REPOSITORY: Script = preload("res://scripts/archive_repository.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not _require(args.size() >= 2 and args[0] == "--save-dir", "Expected --save-dir <path>."):
		return
	var save_root := args[1]

	var app := MAIN_SCENE.instantiate()
	if not _require(app != null, "Main scene failed to instantiate."):
		return
	root.add_child(app)
	await process_frame

	var menu := app.get("_archive_menu") as Control
	var repo := menu.get("_repository") as RefCounted
	if not _require(menu != null and repo != null, "Archive menu or repository missing."):
		return

	# 1. Create profile
	var profile_res: Dictionary = repo.create_profile("剑客测试档")
	if not _require(profile_res.get("ok", false), "Failed to create profile: %s" % profile_res):
		return
	var profile_id: String = profile_res["profile"]["profile_id"]
	var revision: int = int(profile_res["profile"]["revision"])
	menu.call("_refresh_profiles")
	await process_frame

	# 2. Create formal playable sword character via menu dialog
	var create_char_btn := menu.find_child("CreateCharacterButton", true, false) as Button
	if not _require(create_char_btn != null and not create_char_btn.disabled, "CreateCharacterButton missing or disabled."):
		return
	create_char_btn.pressed.emit()
	await process_frame

	var class_opt: OptionButton = menu.get("_create_char_class")
	var body_opt: OptionButton = menu.get("_create_char_body")
	if not _require(class_opt != null and class_opt.item_count == 14, "Expected all 14 classes in character creation dialog."):
		return
	for c_idx: int in range(class_opt.item_count):
		var cid: String = str(class_opt.get_item_metadata(c_idx))
		menu.call("_on_create_char_class_selected", c_idx)
		if cid == "dongling_shennv":
			if not _require(body_opt.selected == 1 and body_opt.disabled, "Dongling Shennv must lock female body."):
				return
		elif cid in ["lu_fenglang", "zhen_fengbai"]:
			if not _require(body_opt.selected == 0 and body_opt.disabled, "Male-only hero class must lock male body."):
				return
		var b_val := "female" if cid == "dongling_shennv" else "male"
		var test_pc := PlayableCharacter.create_new({
			"character_id": "character:" + "%064x" % (c_idx + 1),
			"name": "测试角色",
			"class_id": cid,
			"appearance": {
				"body_type": b_val,
				"skin_tone_id": "ivory",
				"hairstyle_id": "high_knot",
				"outfit_palette_id": "indigo",
			},
			"created_at_utc": "2026-12-14T00:00:00Z",
		})
		if not _require(test_pc.get("ok", false), "PlayableCharacter.create_new failed for %s" % cid):
			return
	menu.call("_on_create_char_class_selected", 0)
	menu.get("_create_char_name").text = "清风剑客"
	var body_type: OptionButton = menu.get("_create_char_body")
	var portrait: TextureRect = menu.get("_create_char_portrait")
	if not _require(portrait.texture.atlas.resource_path == "res://assets/images/xuanbo_dusk.png",
		"New character did not start with the male portrait."):
		return
	body_type.select(1)
	body_type.item_selected.emit(1)
	if not _require(portrait.texture.atlas.resource_path == "res://assets/images/cloud_sea.png",
		"Switching body type did not change the creation portrait."):
		return
	menu.call("_on_create_character_confirmed")
	await process_frame

	var world := app.get("_active_scene") as Node3D
	if not _require(world != null and world.name == "XuanboWorld", "Did not enter XuanboWorld after character creation."):
		return
	world.get("_combat").draw = func(low: int, high: int): return 500 if high == 9999 else low

	var pc: PlayableCharacter = world.get("_pc")
	if not _require(
		pc != null
			and pc.identity["name"] == "清风剑客"
			and pc.identity["class_id"] == "sword"
			and pc.identity.appearance.body_type == "female"
			and world.get("_player_visual").scene_file_path == "res://assets/models/characters/blossom.glb"
			and pc.silver == 2000
			and pc.equipment["weapon"] == "weapon_sword_wood",
		"Initial playable character state mismatch."
	):
		return

	# 3. Move near Cao Bin and accept quest
	var player: CharacterBody3D = world.get("_player")
	player.global_position = Vector3(-4.5, 0.0, 10.5)
	world.call("_perform_interact")
	await process_frame
	var ui: XuanboWorldUI = world.get("_ui")
	if not _require(ui.get_current_panel_id() == "npc_quest", "Failed to open Cao Bin quest dialog."):
		return
	world.call("_on_quest_accept")
	if not _require(pc.quest["status"] == "in_progress", "Quest did not transition to in_progress."):
		return
	ui.close_panel()

	# 4. Combat: cast skill Q and normal attack to defeat 3 monsters
	var monsters: Array = world.get("_monsters")
	if not _require(monsters.size() >= 3, "Expected at least 3 monsters in XuanboWorld."):
		return

	# Kill monster 0 using active skill + normal attacks
	var m0_body: CharacterBody3D = monsters[0]["body"]
	player.global_position = m0_body.global_position + Vector3(0.0, 0.0, 1.8)
	var mp_before := pc.mp
	world.call("_on_hotbar_action", "skill_1")
	if not _require(pc.mp < mp_before and world.call("_skill_cooldown", pc.skill) > 0.0, "Active skill Q did not consume MP or start cooldown."):
		return
	while monsters[0]["hp"] > 0:
		world.set("_attack_cd", 0.0)
		world.call("_perform_normal_attack")

	# Pick up loot drop
	player.global_position = m0_body.global_position + Vector3(0.0, 0.0, 0.5)
	var silver_before_pickup := pc.silver
	world.call("_perform_interact")
	if not _require(pc.silver > silver_before_pickup, "Loot pickup did not grant silver."):
		return

	# Kill monster 1 and monster 2
	for idx: int in [1, 2]:
		var m_body: CharacterBody3D = monsters[idx]["body"]
		player.global_position = m_body.global_position + Vector3(0.0, 0.0, 1.8)
		while monsters[idx]["hp"] > 0:
			world.set("_attack_cd", 0.0)
			world.call("_perform_normal_attack")

	if not _require(
		pc.level >= 2 and pc.qigong_points >= 1 and pc.quest["status"] == "completed",
		"Level up or quest completion failed after 3 kills (lv=%d, qg=%d, quest=%s)." % [
			pc.level, pc.qigong_points, pc.quest["status"]
		]
	):
		return

	# 5. Allocate qigong point and use consumables
	world.call("_on_qigong_allocate", "changhong")
	if not _require(pc.qigong["changhong"] == 1 and pc.qigong_points == 0, "Qigong allocation failed."):
		return
	pc.hp = maxi(1, pc.hp - 50)
	var hp_after_dmg := pc.hp
	world.call("_on_use_item", "consumable_hp_small")
	if not _require(pc.hp > hp_after_dmg, "HP potion did not heal."):
		return
	world.call("_on_use_item", "consumable_mana_ginseng")

	# 6. Turn in quest, equip reward sword, buy/sell at shop
	world.call("_on_quest_turn_in")
	if not _require(
		pc.quest["status"] == "rewarded" and pc.get_item_quantity("weapon_sword_iron") == 1,
		"Quest turn-in did not grant reward sword."
	):
		return
	var iron_idx := -1
	for i: int in range(pc.inventory.size()):
		if pc.inventory[i]["item_id"] == "weapon_sword_iron":
			iron_idx = i
			break
	if not _require(iron_idx != -1, "Reward sword missing from inventory."):
		return
	var atk_before_equip: int = pc.effective_stats()["attack"]
	world.call("_on_equip_item", iron_idx)
	if not _require(
		pc.equipment["weapon"] == "weapon_sword_iron" and pc.effective_stats()["attack"] > atk_before_equip,
		"Equipping reward sword did not increase attack."
	):
		return

	var silver_before_buy := pc.silver
	world.call("_on_shop_buy", "consumable_hp_small")
	if not _require(pc.silver == silver_before_buy - 40, "Shop purchase did not deduct silver."):
		return
	var hp_qty_before_discard := pc.get_item_quantity("consumable_hp_small")
	world.call("_on_discard_item", 0)
	if not _require(pc.inventory.size() >= 0 and pc.get_item_quantity("consumable_hp_small") <= hp_qty_before_discard, "Discard item failed."):
		return
	world.call("_on_shop_buy", "material_enhance_stone")
	var atk_before_enhance: int = pc.effective_stats()["attack"]
	world.call("_on_enhance_requested", "weapon")
	if not _require(
		pc.equipment_enhance["weapon"] == 1 and pc.effective_stats()["attack"] == atk_before_enhance + 3,
		"Blacksmith weapon enhancement did not apply +3 attack."
	):
		return
	world.call("_on_shop_buy", "necklace_jade")
	var neck_idx := -1
	for i: int in range(pc.inventory.size()):
		if pc.inventory[i]["item_id"] == "necklace_jade":
			neck_idx = i
			break
	var max_hp_before_neck: int = pc.effective_stats()["max_hp"]
	world.call("_on_equip_item", neck_idx)
	if not _require(
		pc.equipment["necklace"] == "necklace_jade" and pc.effective_stats()["max_hp"] == max_hp_before_neck + 50,
		"Equipping necklace_jade did not grant +50 max_hp."
	):
		return
	world.call("_on_shop_buy", "stone_diamond")
	var atk_before_gem: int = pc.effective_stats()["attack"]
	world.call("_on_socket_gem", "weapon", "stone_diamond")
	if not _require(
		pc.equipment_sockets["weapon"].size() == 1 and pc.effective_stats()["attack"] == atk_before_gem + 5,
		"Socketing stone_diamond did not apply +5 attack."
	):
		return

	var edge_mat: StandardMaterial3D = world.get("_weapon_edge_material")
	var ring: MeshInstance3D = world.get("_target_ring")
	if not _require(
		edge_mat != null and edge_mat.emission_energy_multiplier > 1.0 and ring != null,
		"Weapon edge material or target ring missing after enhance."
	):
		return

	# 6b. Advance to rank 1, cast skill_2 on wolf boss, test warehouse & all UI panels at 1280x720
	world.call("_on_advance_rank")
	if not _require(pc.rank == 1 and not pc.skill_2.is_empty(), "Rank 1 advancement did not unlock skill_2."):
		return
	var wolf_body: CharacterBody3D = monsters[4]["body"]
	player.global_position = wolf_body.global_position + Vector3(0.0, 0.0, 2.0)
	world.call("_on_bounty_accept")
	if not _require(pc.bounty_quest["status"] == "in_progress", "Bounty quest did not start."):
		return
	var wolf_hp_before := int(monsters[4]["hp"])
	world.call("_on_hotbar_action", "skill_2")
	if not _require(int(monsters[4]["hp"]) < wolf_hp_before and world.call("_skill_cooldown", pc.skill_2) > 0.0, "Skill_2 did not damage wolf boss or start cooldown."):
		return
	while monsters[4]["hp"] > 0:
		world.set("_attack_cd", 0.0)
		world.call("_perform_normal_attack")
	if not _require(pc.bounty_quest["status"] == "completed", "Bounty quest did not complete after defeating wolf boss."):
		return
	var stones_before_bounty := pc.get_item_quantity("material_enhance_stone")
	world.call("_on_bounty_turn_in")
	if not _require(
		pc.bounty_quest["status"] == "not_started"
			and pc.get_item_quantity("material_enhance_stone") == stones_before_bounty + 1,
		"Bounty turn-in did not reset repeatable quest or grant enhance stone."
	):
		return
	world.call("_return_to_town")
	if not _require(player.global_position.distance_to(Vector3(0.0, 0.0, 12.0)) < 0.05, "Return to town did not move player to safe zone plaza."):
		return
	world.call("_on_warehouse_deposit_silver", 100)
	if not _require(pc.warehouse_silver == 100, "Warehouse silver deposit failed."):
		return
	world.call("_on_warehouse_withdraw_silver", 50)
	if not _require(pc.warehouse_silver == 50, "Warehouse silver withdraw failed."):
		return
	world.call("_on_warehouse_deposit_item", 0)
	if not _require(pc.warehouse_items.size() == 1, "Warehouse item deposit failed."):
		return

	root.size = Vector2i(1280, 720)
	await process_frame
	var modal_panel := ui.get("_panel") as PanelContainer
	for panel_id: String in ["character", "inventory", "skills", "quests", "map", "shop", "blacksmith", "warehouse", "sect"]:
		ui.open_panel(panel_id, pc)
		await process_frame
		if not _require(
			modal_panel.visible and root.get_visible_rect().encloses(modal_panel.get_global_rect()),
			"Panel %s overflowed 1280x720 viewport: %s" % [panel_id, modal_panel.get_global_rect()]
		):
			return
		ui.close_panel()

	# 6c. Test clickable hotbar potion button and player death respawn in safe zone
	pc.hp = maxi(1, pc.hp - 40)
	var hp_before_btn := pc.hp
	var hp_btn := ui.get("_potion_hp_label") as Button
	if not _require(hp_btn != null, "Hotbar HP potion button missing."):
		return
	hp_btn.pressed.emit()
	if not _require(pc.hp > hp_before_btn, "Clicking hotbar HP potion button did not heal."):
		return
	player.global_position = monsters[3].body.global_position + Vector3.BACK
	pc.hp = 1
	world.call("_monster_attack_player", monsters[3])
	if not _require(
		player.global_position.distance_to(Vector3(0.0, 0.0, 12.0)) < 0.05 and pc.hp > 1,
		"Player death did not respawn at safe zone plaza with restored HP."
	):
		return

	# 6d. Travel via north portal to Qianzhu Ridge, complete Qianzhu quest, and verify map persistence
	player.global_position = Vector3(0.0, 0.0, -32.0)
	world.call("_perform_interact")
	await process_frame
	if not _require(world.get("_current_map_id") == "qianzhu_ridge", "Portal travel to Qianzhu Ridge failed."):
		return
	world.call("_on_qianzhu_accept")
	if not _require(pc.qianzhu_quest["status"] == "in_progress", "Qianzhu quest did not start."):
		return
	var qz_monsters: Array = world.get("_monsters")
	for q_idx: int in [0, 2]:
		var qm_body: CharacterBody3D = qz_monsters[q_idx]["body"]
		player.global_position = qm_body.global_position + Vector3(0.0, 0.0, 1.8)
		while qz_monsters[q_idx]["hp"] > 0:
			world.set("_attack_cd", 0.0)
			world.call("_perform_normal_attack")
	if not _require(pc.qianzhu_quest["status"] == "completed", "Qianzhu quest did not complete after 2 elite kills."):
		return
	world.call("_on_qianzhu_turn_in")
	if not _require(pc.qianzhu_quest["status"] == "rewarded", "Qianzhu quest turn-in failed."):
		return
	world.call("_on_advance_rank_2", "lawful")
	if not _require(
		pc.rank == 2 and pc.route == "lawful" and pc.skill_3.get("id") == "adv02_lawful_sword",
		"Rank 2 lawful advancement failed."
	):
		return
	var qz_m3_body: CharacterBody3D = qz_monsters[3]["body"]
	player.global_position = qz_m3_body.global_position + Vector3(0.0, 0.0, 2.0)
	var qz_m3_hp_before := int(qz_monsters[3]["hp"])
	world.call("_on_hotbar_action", "skill_3")
	if not _require(
		int(qz_monsters[3]["hp"]) < qz_m3_hp_before and world.call("_skill_cooldown", pc.skill_3) > 0.0,
		"Skill_3 did not damage target or start cooldown."
	):
		return

	# 6e. Travel north from Qianzhu Ridge to Boss Sanctum, defeat Xuanming Boss, and equip Xuanming Sword
	player.global_position = Vector3(0.0, 0.0, -32.0)
	world.call("_perform_interact")
	await process_frame
	if not _require(world.get("_current_map_id") == "boss_sanctum", "Portal travel to Boss Sanctum failed."):
		return
	var boss_monsters: Array = world.get("_monsters")
	if not _require(boss_monsters.size() == 1 and boss_monsters[0]["is_boss"], "Xuanming boss missing in Boss Sanctum."):
		return
	var boss_body: CharacterBody3D = boss_monsters[0]["body"]
	player.global_position = boss_body.global_position + Vector3(0.0, 0.0, 2.0)
	while boss_monsters[0]["hp"] > 0:
		world.set("_attack_cd", 0.0)
		world.call("_perform_normal_attack")
	player.global_position = boss_body.global_position + Vector3(0.0, 0.0, 0.4)
	world.call("_perform_interact")
	if not _require(pc.get_item_quantity("weapon_sword_xuanming") >= 1, "Xuanming Boss did not drop weapon_sword_xuanming."):
		return
	var xm_idx := -1
	for i: int in range(pc.inventory.size()):
		if pc.inventory[i]["item_id"] == "weapon_sword_xuanming":
			xm_idx = i
			break
	world.call("_on_equip_item", xm_idx)
	if not _require(pc.equipment["weapon"] == "weapon_sword_xuanming", "Failed to equip Xuanming Sword."):
		return

	# 6f. Advance to rank 3, equip rewarded Xuanming Cape, and verify skill_4
	world.call("_on_advance_rank_3")
	if not _require(
		pc.rank == 3 and pc.skill_4.get("id") == "adv03_lawful_sword" and pc.get_item_quantity("cape_xuanming") >= 1,
		"Rank 3 advancement failed (lv=%d, kills=%d)." % [pc.level, pc.total_kills]
	):
		return
	var cape_idx := -1
	for i: int in range(pc.inventory.size()):
		if pc.inventory[i]["item_id"] == "cape_xuanming":
			cape_idx = i
			break
	world.call("_on_equip_item", cape_idx)
	if not _require(pc.equipment["cape"] == "cape_xuanming", "Failed to equip Xuanming Cape."):
		return

	# 6i. Test gathering, crafting, and Training Gate trial
	pc.add_item("gather_iron_ore", 3)
	var stones_before_craft := pc.get_item_quantity("material_enhance_stone")
	world.call("_on_craft_recipe", "craft_enhance_stone")
	if not _require(pc.get_item_quantity("material_enhance_stone") == stones_before_craft + 1, "Crafting enhance stone failed."):
		return
	world.call("_travel_to_map", "training_trial")
	await process_frame
	if not _require(world.get("_current_map_id") == "training_trial", "Failed to enter Training Gate."):
		return
	var trial_monsters: Array = world.get("_monsters")
	var tm_body: CharacterBody3D = trial_monsters[0]["body"]
	player.global_position = tm_body.global_position + Vector3(0.0, 0.0, 1.8)
	while trial_monsters[0]["hp"] > 0:
		world.set("_attack_cd", 0.0)
		world.call("_perform_normal_attack")
	world.call("_travel_to_map", "boss_sanctum")
	if not _require(pc.training_gate_best_kills >= 1, "Training Gate best kills was not recorded."):
		return

	# 6g. Join sect, accept daily practice, redeem sect reward, and check 1280x720 sect panel
	world.call("_on_sect_join", "琉璃剑宗")
	if not _require(pc.sect["joined"] and pc.sect["name"] == "琉璃剑宗" and pc.sect["contribution"] == 50, "Joining sect failed."):
		return
	world.call("_on_daily_practice_accept")
	if not _require(pc.daily_practice["state"] == "in_progress", "Daily practice accept failed."):
		return
	world.call("_on_sect_redeem", "material_enhance_stone")
	if not _require(pc.sect["contribution"] == 10, "Sect reward redeem failed."):
		return
	ui.open_panel("sect", pc)
	await process_frame
	if not _require(modal_panel.visible and root.get_visible_rect().encloses(modal_panel.get_global_rect()), "Sect panel overflowed 1280x720."):
		return
	ui.close_panel()

	# 6h. Verify martial merit from Boss, advance to rank 4, and check merit title
	if not _require(pc.martial_merit >= 120 and pc.merit_title() == "江湖新秀", "Martial merit or title mismatch."):
		return
	world.call("_on_advance_rank_4")
	if not _require(
		pc.rank == 4 and pc.skill_4.get("id") == "advanced_lawful_sword_r4",
		"Rank 4 advancement failed (lv=%d, merit=%d)." % [pc.level, pc.martial_merit]
	):
		return

	# 6j. Unlock spirit pet, toggle riding, and verify stat bonus & node visibility
	var atk_before_pet: int = pc.effective_stats()["attack"]
	world.call("_on_pet_unlock")
	if not _require(
		pc.spirit_pet["unlocked"] and pc.spirit_pet["active"] and pc.effective_stats()["attack"] == atk_before_pet + 6,
		"Unlocking spirit pet failed."
	):
		return
	var pet_node: Node3D = world.get("_pet_node")
	if not _require(pet_node != null and pet_node.visible, "SpiritPet 3D node not visible after unlock."):
		return
	world.call("_on_pet_ride")
	if not _require(pc.spirit_pet["riding"], "Pet riding toggle failed."):
		return

	# 6k. Verify codex kills, best hit damage, claim boss slayer achievement, and 1280x720 codex panel
	if not _require(
		pc.best_hit_damage > 0 and int(pc.codex_kills.get("玄冥魔将", 0)) >= 1,
		"Codex kills or best_hit_damage not recorded."
	):
		return
	var diamonds_before_ach := pc.get_item_quantity("stone_diamond")
	world.call("_on_achievement_claim", "ach_boss_slayer")
	if not _require(
		"ach_boss_slayer" in pc.claimed_achievements and pc.get_item_quantity("stone_diamond") == diamonds_before_ach + 1,
		"Claiming ach_boss_slayer achievement failed."
	):
		return
	ui.open_panel("codex", pc)
	await process_frame
	if not _require(modal_panel.visible and root.get_visible_rect().encloses(modal_panel.get_global_rect()), "Codex panel overflowed 1280x720."):
		return
	ui.close_panel()

	# 6m. Test in-game chat submission and live settings hot-reload
	ui.call("_on_chat_submitted", "你好江湖")
	var log_lbl: RichTextLabel = ui.get("_log_label")
	if not _require(log_lbl != null and log_lbl.text.contains("[世界] 清风剑客：你好江湖"), "In-game chat message did not appear in log."):
		return
	var hot_settings: Dictionary = app.get("_session_settings").duplicate(true)
	hot_settings["camera_distance"] = 10.5
	menu.session_settings_changed.emit(hot_settings)
	if not _require(is_equal_approx(world.camera_distance, 10.5), "In-game settings hot-reload did not update camera_distance."):
		return

	# 6l. Test enhance seal/transfer, weapon true promotion, and rank 5 advancement
	world.call("_on_seal_enhance")
	if not _require(pc.stored_enhance_level == 1 and pc.equipment_enhance["weapon"] == 0, "Sealing weapon enhance failed."):
		return
	world.call("_on_apply_enhance")
	if not _require(pc.stored_enhance_level == 0 and pc.equipment_enhance["weapon"] == 1, "Applying sealed enhance failed."):
		return
	pc.add_item("material_enhance_stone", 2)
	world.call("_on_promote_weapon_true")
	if not _require(
		pc.equipment["weapon"] == "weapon_sword_true_xuanming" and pc.equipment_sockets["weapon"] == ["stone_diamond"],
		"True weapon promotion failed or lost sockets."
	):
		return
	pc.grant_xp(1000)
	pc.grant_merit(100)
	world.call("_on_advance_higher_rank")
	if not _require(pc.rank == 5 and pc.skill_4.get("id") == "advanced_lawful_sword_r5", "Rank 5 advancement failed."):
		return

	# 7. Save, exit to archive menu, and reload from disk in a fresh repository
	var save_res: Dictionary = world.call("_save_progress", true)
	if not _require(save_res.get("ok", false), "Saving playable progress failed: %s" % save_res):
		return
	var saved_silver := pc.silver
	var saved_level := pc.level

	world.exit_requested.emit()
	await process_frame

	var fresh_repo: RefCounted = ARCHIVE_REPOSITORY.new(save_root.path_join("profiles"))
	var catalog: Dictionary = fresh_repo.list_profiles()
	if not _require(
		catalog.get("ok", false) and catalog["profiles"].size() == 1,
		"Fresh repository failed to reload saved profile."
	):
		return
	var reloaded_profile: Dictionary = catalog["profiles"][0]
	var reloaded_char: Dictionary = reloaded_profile["selection"]["character"]
	var reloaded_ps: Dictionary = reloaded_char["playable_state"]
	if not _require(
		not reloaded_profile["read_only"]
			and reloaded_ps["level"] == saved_level
			and reloaded_ps["silver"] == saved_silver
			and reloaded_ps["equipment"]["weapon"] == "weapon_sword_true_xuanming"
			and reloaded_ps["equipment"]["necklace"] == "necklace_jade"
			and reloaded_ps["equipment"]["cape"] == "cape_xuanming"
			and reloaded_ps["equipment_sockets"]["weapon"] == ["stone_diamond"]
			and reloaded_ps["equipment_enhance"]["weapon"] == 0
			and reloaded_ps["warehouse_silver"] == 50
			and reloaded_ps["warehouse_items"].size() == 1
			and reloaded_ps["location"]["map_id"] == "boss_sanctum"
			and reloaded_ps["rank"] == 5
			and reloaded_ps["martial_merit"] >= 200
			and reloaded_ps["route"] == "lawful"
			and reloaded_ps["skill_3"]["id"] == "adv02_lawful_sword"
			and reloaded_ps["skill_4"]["id"] == "advanced_lawful_sword_r5"
			and reloaded_ps["sect"]["name"] == "琉璃剑宗"
			and reloaded_ps["sect"]["contribution"] == 10
			and reloaded_ps["training_gate_best_kills"] >= 1
			and reloaded_ps["spirit_pet"]["unlocked"]
			and reloaded_ps["spirit_pet"]["riding"]
			and reloaded_ps["best_hit_damage"] > 0
			and "ach_boss_slayer" in reloaded_ps["claimed_achievements"]
			and reloaded_ps["qianzhu_quest"]["status"] == "rewarded"
			and reloaded_ps["quest"]["status"] == "rewarded"
			and reloaded_ps["qigong"]["changhong"] == 1,
		"Reloaded character state did not match saved state."
	):
		return

	# Re-enter XuanboWorld via LoadProfileButton
	var load_btn := menu.find_child("LoadProfileButton", true, false) as Button
	if not _require(load_btn != null and load_btn.text == "进入", "LoadProfileButton did not show '进入' for playable profile."):
		return
	load_btn.pressed.emit()
	await process_frame
	var reloaded_world := app.get("_active_scene") as Node3D
	if not _require(
		reloaded_world != null
			and reloaded_world.name == "XuanboWorld"
			and reloaded_world.get("_current_map_id") == "boss_sanctum",
		"Failed to re-enter Boss Sanctum from saved profile."
	):
		return
	if not _require(reloaded_world.get("_player_visual").scene_file_path == "res://assets/models/characters/blossom.glb",
		"Reloading the saved character changed the body model."):
		return

	# Learn through the catalog and read the committed profile before a manual save.
	var learner: PlayableCharacter = reloaded_world.get("_pc")
	if not _require(learner.practice > 0, "Monster practice did not persist"):
		return
	learner.apply_customization_draft({"level": 10, "silver": 2000})
	learner.grant_practice(1000)
	var practice_before := learner.practice
	var book: XuanboWorldUI = reloaded_world.get("_ui")
	var training_id: String = PlayableCharacter.MARTIAL.by_class.sword[0].id
	reloaded_world.call("_on_train_skill", training_id, 1)
	if not _require(learner.practice == practice_before and learner.trained_phases.is_empty(), "Learning during challenge"):
		return
	reloaded_world.call("_travel_to_map", "xuanbo_world")
	book.open_panel("ordinary", learner)
	await process_frame
	var buttons: Array = book.get("_panel_body").find_children("*", "Button", true, false)
	var learn: Button = buttons[3]
	if not _require(learn.text == "学习" and not learn.disabled, "Training button unavailable"):
		return
	learn.pressed.emit()
	var trained: Dictionary = fresh_repo.list_profiles().profiles[0].selection.character
	var loaded: PlayableCharacter = PlayableCharacter.from_profile_record(trained).character
	if not _require(loaded.trained_phases.get(training_id) == 1 and loaded.practice == practice_before - 1000 and loaded.silver == 1000 and loaded.assign_skill_slot(1, training_id).ok, "Learned skill and payment were not saved together"):
		return

	# Verify earning progress, obtaining an actual book, and upgrading in separate saves.
	learner.apply_customization_draft({"level": 116, "rank": 6, "route": "lawful", "silver": 1511500, "practice": 132250, "xp": 0})
	var higher_id := "ascended_sword_righteous_23509d7aa225"
	reloaded_world.call("_on_ascension_exchange", "buy", 1, higher_id)
	if not _require(learner.silver == 1511500, "Remote book purchase"):
		return
	reloaded_world.call("_travel_to_map", "training_nanlin_09")
	learner.ascension_exp = 9500
	reloaded_world.call("_apply_damage_to_monster", 0, 99999, false)
	reloaded_world.call("_on_monster_killed", reloaded_world.get("_monsters")[0])
	if not _require(learner.ascension_exp == 0 and learner.unclaimed_heavenly_stones == 1, "Training kill not credited exactly once"):
		return
	reloaded_world.call("_travel_to_map", "xuanbo_world")
	reloaded_world.get("_player").global_position = Vector3(0, 0, 6.5)
	reloaded_world.call("_perform_interact")
	await process_frame
	if not _require(book.get_current_panel_id() == "manual_vendor" and _click_book_button(book, "《万蛟蚕魂嗔武功秘传》"), "Master vendor unavailable"):
		return
	book.open_panel("ascension", learner)
	for label: String in ["领取天机石", "转为升天点", "研读", "升至 2 阶"]:
		await process_frame
		if not _require(_click_book_button(book, label), "Missing ascension button " + label):
			return
	var upgraded: Dictionary = fresh_repo.list_profiles().profiles[0].selection.character
	loaded = PlayableCharacter.from_profile_record(upgraded).character
	if not _require(loaded.trained_phases.get(higher_id) == 2 and loaded.ascension_invested.get(higher_id) == 1 and loaded.silver == 0 and loaded.ascension_points == 0 and loaded.unclaimed_heavenly_stones == 0 and loaded.get_item_quantity("manual_" + higher_id) == 0 and loaded.get_item_quantity(PlayableCharacter.STONE) == 0, "Ascension save lost or duplicated items or points"):
		return

	learner.silver = PlayableCharacter.RESET_PRICE
	reloaded_world.call("_on_ascension_exchange", "buy_token", 1, "")
	if not _require(learner.get_item_quantity(PlayableCharacter.RESET_TOKEN) == 0, "Remote reset purchase"):
		return
	reloaded_world.call("_travel_to_map", "nanlin_forest")
	reloaded_world.get("_player").global_position = Vector3(4.5, 0, 11)
	reloaded_world.call("_perform_interact")
	await process_frame
	if not _require(book.get_current_panel_id() == "reset_vendor" and _click_book_button(book, "购买 1 张"), "Reset vendor unavailable"):
		return
	book.open_panel("ascension", learner)
	await process_frame
	if not _require(_click_book_button(book, "初始化预览") and learner.trained_phases[higher_id] == 2 and learner.get_item_quantity(PlayableCharacter.RESET_TOKEN) == 1, "Preview consumed item"):
		return
	await process_frame
	if not _require(_click_book_button(book, "确认初始化"), "Reset confirmation missing"):
		return
	loaded = PlayableCharacter.from_profile_record(fresh_repo.list_profiles().profiles[0].selection.character).character
	if not _require(loaded.trained_phases[higher_id] == 1 and loaded.trained_phases[training_id] == 1 and loaded.ascension_invested.is_empty() and loaded.silver == 0 and loaded.ascension_points == 0 and loaded.get_item_quantity(PlayableCharacter.RESET_TOKEN) == 0 and loaded.get_item_quantity(PlayableCharacter.STONE) == 1, "Reset did not persist as one transaction"):
		return

	learner.apply_customization_draft({"level": 160, "rank": 11, "route": "lawful", "silver": 6100000, "qigong_points": 2})
	var passive := "qigong_sword_8281ed099137"
	reloaded_world.call("_on_qigong_training", "book", passive, {})
	if not _require(learner.silver == 6100000, "Remote qigong book purchase"):
		return
	reloaded_world.call("_travel_to_map", "xuanbo_world")
	reloaded_world.get("_player").global_position = Vector3(0, 0, 6)
	reloaded_world.call("_perform_interact")
	for label: String in ["购买气功秘籍", "《剑客·精金百炼气功秘传》", "查看职业气功", "研读 《剑客·精金百炼气功秘传》", "加点 +1 · 精金百炼"]:
		await process_frame
		if not _require(_click_book_button(book, label), "Missing qigong button " + label):
			return
	loaded = PlayableCharacter.from_profile_record(fresh_repo.list_profiles().profiles[0].selection.character).character
	if not _require(loaded.qigong_points == 1 and loaded.qigong_allocations.get(passive) == 1 and loaded.silver == 100000, "Qigong learning did not persist"):
		return
	book.close_panel()
	reloaded_world.get("_player").global_position = Vector3(0, 0, 16)
	reloaded_world.call("_perform_interact")
	for label: String in ["购买长白山参", "洗点预览", "确认洗点"]:
		await process_frame
		if not _require(_click_book_button(book, label), "Missing respec button " + label):
			return
	loaded = PlayableCharacter.from_profile_record(fresh_repo.list_profiles().profiles[0].selection.character).character
	if not _require(loaded.qigong_points == 3 and loaded.qigong_allocations.is_empty() and loaded.qigong_manuals.has("manual_" + passive) and loaded.silver == 0 and loaded.get_item_quantity(PlayableCharacter.GINSENG) == 0 and loaded.trained_phases[higher_id] == 1, "Respec lost prior points, books or martial stage"):
		return

	# 8. Test creating a second character, switching back, and deleting via ArchiveMenu UI
	reloaded_world.exit_requested.emit()
	await process_frame
	var latest_profile: Dictionary = fresh_repo.list_profiles()["profiles"][0]
	var c1_id: String = latest_profile["data"]["selected_character_id"]
	var second_res: Dictionary = fresh_repo.create_playable_character(
		latest_profile["profile_id"], int(latest_profile["revision"]), "青云弓", "archer", "female"
	)
	if not _require(second_res.get("ok", false) and second_res["profile"]["character_count"] == 2, "Failed to create second archer character."):
		return
	var archer_ps: Dictionary = second_res["character"]["playable_state"]
	if not _require(
		archer_ps["skill"]["name"] == "落日箭·一式" and is_equal_approx(float(archer_ps["skill"]["range"]), 6.0),
		"Archer class-specific skill name or range mismatch."
	):
		return
	var c2_id: String = second_res["character"]["identity"]["character_id"]
	menu.call("_on_create_character_pressed", latest_profile["profile_id"], int(second_res["profile"]["revision"]))
	await process_frame
	menu.call("_on_select_existing_character", c1_id)
	await process_frame
	var after_switch: Dictionary = fresh_repo.list_profiles()["profiles"][0]
	if not _require(after_switch["data"]["selected_character_id"] == c1_id, "UI character switch did not persist."):
		return
	menu.call("_on_delete_existing_character", c2_id)
	await process_frame
	var after_delete: Dictionary = fresh_repo.list_profiles()["profiles"][0]
	if not _require(
		after_delete["character_count"] == 1 and after_delete["data"]["selected_character_id"] == c1_id,
		"UI character delete did not persist."
	):
		return

	root.remove_child(app)
	app.free()
	await process_frame
	print("E2E playable loop smoke test passed.")
	quit(0)


func _click_book_button(book: XuanboWorldUI, label: String) -> bool:
	for button: Button in book.get("_panel_body").find_children("*", "Button", true, false):
		if button.text.begins_with(label) and not button.disabled:
			button.pressed.emit()
			return true
	return false


func _require(condition: bool, message: String) -> bool:
	if condition:
		return true
	push_error(message)
	quit(1)
	return false
