extends SceneTree

const World := preload("res://scripts/gameplay/xuanbo_world.gd")
const Catalog := preload("res://scripts/gameplay/martial_catalog.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> bool:
	if not condition:
		failures += 1
		push_error(message)
	return condition


func _saved() -> Dictionary:
	return {"ok": true}


func _character(cid: String) -> PlayableCharacter:
	var result := PlayableCharacter.create_new({
		"character_id": "martial_" + cid, "name": "修习弟子", "class_id": cid,
		"appearance": {"body_type": "female" if cid == "dongling_shennv" else "male", "skin_tone_id": "ivory", "hairstyle_id": "high_knot", "outfit_palette_id": "indigo"},
		"created_at_utc": "2026-12-14T00:00:00Z",
	})
	return result.character


func _run() -> void:
	var sword := _character("sword")
	var id: String = Catalog.by_class.sword[0].id
	var maximum := PlayableCharacter.PRACTICE_LIMIT
	sword.grant_practice(maximum - 1)
	var reward := sword.grant_practice(3)
	_check(reward.credited == 1 and reward.overflow == 2 and sword.practice == maximum, "Practice overflow")
	_check(not sword.train_martial(id, 1, _saved).ok, "Level/rank check")
	sword.apply_customization_draft({"level": 10, "rank": 1})
	sword.practice = 999
	_check(not sword.train_martial(id, 1, _saved).ok, "One practice short")
	sword.practice = 1000
	sword.silver = 999
	_check(not sword.train_martial(id, 1, _saved).ok, "One silver short")
	sword.silver = 1000
	var failed := sword.train_martial(id, 1, func(): return {"ok": false})
	_check(not failed.ok and sword.silver == 1000 and sword.practice == 1000 and not sword.trained_phases.has(id), "Failed save charged resources")
	_check(sword.train_martial(id, 1, _saved).ok and sword.practice == 0 and sword.silver == 0 and sword.skill.id != id, "First learning or implicit binding")
	_check(sword.assign_skill_slot(1, id).ok, "Assign learned skill")
	var record := sword.to_profile_record()
	var restored: PlayableCharacter = PlayableCharacter.from_profile_record(record).character
	_check(restored.skill.id == id and restored.skill.power == 40, "Restored binding")
	restored.apply_customization_draft({"level": 9})
	_check(restored.trained_phases.has(id) and not restored.assign_skill_slot(1, id).ok and restored.skill.id != id, "Lower level lost ownership or retained binding")
	restored.apply_customization_draft({"class_id": "blade", "level": 10})
	_check(restored.equipment.weapon == "weapon_blade_straight" and not restored.assign_skill_slot(1, id).ok, "Class change allowed sword skill or retained placeholder weapon")
	restored.apply_customization_draft({"class_id": "sword"})
	_check(restored.assign_skill_slot(1, id).ok, "Returning to class lost learned ability")
	record.playable_state.trained_phases[id] = 2
	_check(not PlayableCharacter.from_profile_record(record).ok, "Invalid phase accepted")
	var world := World.new()
	world._combat.draw = func(low: int, high: int): return 500 if high == 9999 else low
	world._pc = sword
	root.add_child(world)
	await process_frame
	world.set_physics_process(false)
	var target: Dictionary = world._monsters[0]
	world._player.global_position = target.body.global_position + Vector3(0, 0, 1.5)
	world._selected_monster_index = 0
	_check(not Catalog._valid_action({"handler": "unknown"}), "Unknown handler")
	var bad_combo: Dictionary = Catalog.ordinary[id].action.duplicate()
	bad_combo.merge({"handler": "melee_combo", "hit_offsets_in_active_steps": [0, 6, 6]}, true)
	_check(not Catalog._valid_action(bad_combo), "Duplicate hit step")
	target.hp = 100000
	sword.mp = sword.skill.mp_cost - 1
	world._perform_skill(sword.skill)
	_check(world._cast.is_empty() and world._skill_cooldowns.is_empty(), "Low mana started cast")
	sword.mp = 500
	world._player.velocity = Vector3.RIGHT
	world._perform_skill(sword.skill)
	world._on_customization_apply({"class_id": "blade"})
	world._begin_dodge()
	world._has_move_destination = true
	world._move_destination = world._player.global_position + Vector3.RIGHT
	_check(world._player.velocity.is_zero_approx() and world._compute_move_direction().is_zero_approx() and world._dodge_timer == 0 and sword.identity.class_id == "sword", "Windup movement or class change")
	for tick in 12:
		world._tick_martial()
	_check(target.hp == 100000, "First strike too early")
	world._tick_martial()
	_check(target.hp < 100000 and not world._cast.is_empty(), "Missing strike or recovery")
	var mana := sword.mp
	world._perform_skill(sword.skill_2)
	_check(sword.mp == mana, "Swapping skills bypassed recovery")
	for tick in 23:
		world._tick_martial()
	_check(world._cast.is_empty() and not world._compute_move_direction().is_zero_approx(), "Recovery did not end")
	var count := 0
	var stages := 0
	for cid: String in Catalog.by_class:
		var pc := _character(cid)
		world._pc = pc
		pc.apply_customization_draft({"level": 180, "rank": 12, "route": "lawful"})
		pc.silver = 1000000000
		pc.practice = 1000000000
		for row: Dictionary in Catalog.by_class[cid]:
			if row.has("manual"):
				continue
			count += 1
			if row.route != "any" and row.route != pc.route:
				_check(not pc.train_martial(row.id, 1, _saved).ok, "Wrong route " + row.id)
				pc.apply_customization_draft({"route": row.route})
			var definition: Dictionary = Catalog.ordinary[row.id]
			for phase in range(1, row.phases + 1):
				stages += 1
				var stage: Dictionary = definition.stages[phase - 1]
				var before := [pc.practice, pc.silver]
				if phase == 1 and row.get("initial", false):
					_check(pc.trained_phases[row.id] == 1, "Missing initial skill")
				elif not _check(pc.train_martial(row.id, phase, _saved).ok, "Cannot learn " + row.id):
					break
				_check(not pc.train_martial(row.id, phase, _saved).ok, "Duplicate training")
				_check(pc.practice == before[0] - stage.practice and pc.silver == before[1] - stage.silver, "Training fee mismatch " + row.id)
			if not _check(pc.assign_skill_slot(1, row.id).ok and pc.skill.phase == row.phases, "Binding failed " + row.id):
				continue
			world._skill_cooldowns.clear()
			pc.mp = 5000
			var hp: int = pc.effective_stats().max_hp
			pc.hp = hp
			target.hp = 100000
			if pc.skill.recovery:
				pc.barrier = pc.max_barrier()
				world._perform_skill(pc.skill)
				_check(world._cast.is_empty() and pc.mp == 5000, "Full barrier charged")
				pc.barrier = 0
			if cid == "zhen_fengbai":
				pc.hp = ceili(hp * 0.03)
				world._perform_skill(pc.skill)
				_check(world._cast.is_empty() and pc.mp == 5000, "Blood cost would kill caster")
				pc.hp = hp
			world._perform_skill(pc.skill)
			if row.get("duel", false):
				_check(world._cast.is_empty() and pc.mp == 5000, "Duel skill used outside duel")
				continue
			if not _check(not world._cast.is_empty(), "Not cast " + row.id):
				continue
			var expected := 0
			if not pc.skill.recovery:
				var raw: int = (pc.effective_stats().attack_low + pc.skill.power) * definition.action.attack_multiplier_per_hit_bp / 10000
				expected = raw * 100 / (100 + target.defense) * definition.action.hit_offsets_in_active_steps.size()
			for tick in 180:
				if world._cast.is_empty() and world._projectiles.is_empty():
					break
				world._tick_martial()
			_check(world._cast.is_empty() and pc.mp == 5000 - pc.skill.mp_cost, "Root mana cost " + row.id)
			if pc.skill.recovery:
				_check(pc.barrier == mini(pc.max_barrier(), pc.skill.power) and target.hp == 100000 and world._skill_cooldowns.has("barrier_recovery"), "Barrier recovery")
			else:
				_check(target.hp == 100000 - expected, "Hit count " + row.id)
			if cid == "zhen_fengbai":
				_check(pc.hp == hp - ceili(hp * 0.03), "Blood cost")
		var loaded: PlayableCharacter = PlayableCharacter.from_profile_record(pc.to_profile_record()).character
		_check(loaded.trained_phases == pc.trained_phases and loaded.skill == pc.skill, "Reload " + cid)
		if cid == "spear":
			var secondary: Dictionary = world._monsters[1]
			var third: Dictionary = world._monsters[2]
			var second_home: Vector3 = secondary.body.global_position
			var third_home: Vector3 = third.body.global_position
			secondary.body.global_position = world._player.global_position + Vector3.FORWARD * 2.0
			third.body.global_position = world._player.global_position + Vector3.FORWARD * 2.8
			target.hp = 100000
			secondary.hp = 100000
			third.hp = 100000
			world._skill_cooldowns.clear()
			world._perform_skill(pc.skill)
			var damage: int = (pc.effective_stats().attack_low + pc.skill.power) * world._cast.action.attack_multiplier_per_hit_bp / 10000
			for tick in 60:
				world._tick_martial()
			_check(target.hp == 100000 - damage * 100 / 102 and secondary.hp == 100000 - damage / 2 * 100 / 102 and third.hp == 100000, "Spear target limit or secondary damage")
			var original := world._combat.draw
			var rolls := [9999, 0, 500]
			world._combat.draw = func(low: int, high: int): return rolls.pop_front() if high == 9999 else low
			target.hp = 100000
			secondary.hp = 100000
			world._skill_cooldowns.clear()
			world._perform_skill(pc.skill)
			for tick in 60:
				world._tick_martial()
			_check(rolls.is_empty() and target.hp == 100000 and secondary.hp == 100000 - damage / 2 * 100 / 102 and third.hp == 100000, "Primary miss changed secondary multiplier or target limit")
			world._combat.draw = original
			secondary.body.global_position = second_home
			third.body.global_position = third_home
		if cid == "archer":
			var position: Vector3 = target.body.global_position
			target.body.global_position = world._player.global_position + Vector3.FORWARD * 12.0
			target.hp = 100000
			world._skill_cooldowns.clear()
			world._perform_skill(pc.skill)
			for tick in 42:
				world._tick_martial()
			_check(world._cast.is_empty() and world._projectiles.size() == 1 and target.hp == 100000, "Projectile lifetime tied to recovery")
			for tick in 48:
				world._tick_martial()
			_check(world._projectiles.is_empty() and target.hp < 100000, "Long-range shot lost after recovery")
			var blocker: Dictionary = world._monsters[1]
			var home: Vector3 = blocker.body.global_position
			blocker.body.global_position = world._player.global_position + Vector3.FORWARD * 4.0
			blocker.hp = 100000
			target.hp = 100000
			world._skill_cooldowns.clear()
			world._perform_skill(pc.skill)
			for tick in 90:
				world._tick_martial()
			_check(blocker.hp < 100000 and target.hp == 100000 and world._projectiles.is_empty(), "Intercepted shot hit the original target")
			blocker.body.global_position = home
			target.body.global_position = position
	var mei := _character("mei_liuzhen")
	var capacity := mei.max_barrier()
	_check(mei.barrier == capacity and mei.absorb_damage(21) == 19 and mei.barrier == capacity - 2, "Barrier absorption rounding")
	mei.barrier = 0
	for tick in 60:
		mei.tick_barrier()
	_check(mei.barrier == floori(capacity * 0.01), "Barrier regeneration")
	var saved_mei: PlayableCharacter = PlayableCharacter.from_profile_record(mei.to_profile_record()).character
	_check(saved_mei.barrier == mei.barrier and saved_mei.barrier_remainder == mei.barrier_remainder, "Barrier reload")
	world.queue_free()
	await process_frame
	_check(count == 414 and stages == 1511, "Coverage mismatch %d / %d" % [count, stages])
	if failures == 0:
		print("PASS ordinary_martial_smoke.gd")
	quit(0 if failures == 0 else 1)
