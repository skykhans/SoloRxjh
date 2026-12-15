extends SceneTree

const World := preload("res://scripts/gameplay/xuanbo_world.gd")
const Catalog := preload("res://scripts/gameplay/martial_catalog.gd")
const Rules := preload("res://scripts/gameplay/combat_rules.gd")
var failures := 0
var rolls := []


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _draw(low: int, high: int) -> int:
	var result: int = rolls.pop_front()
	_check(result >= low and result <= high, "Wrong draw domain or order")
	return result


func _character(cid: String) -> PlayableCharacter:
	return PlayableCharacter.create_new({
		"character_id": "combat_" + cid, "name": "演武弟子", "class_id": cid,
		"appearance": {"body_type": "male", "skin_tone_id": "ivory", "hairstyle_id": "high_knot", "outfit_palette_id": "indigo"},
		"created_at_utc": "2026-12-14T00:00:00Z",
	}).character


func _run() -> void:
	var rules := Rules.new()
	rules.draw = _draw
	rolls = [499, 500, 9899, 9900, 8999, 9000, 9019, 9020]
	for pair in [[0, 1000], [1000, 0], [5, 5], [7, 5]]:
		_check(rules.hits(pair[0], pair[1]) and not rules.hits(pair[0], pair[1]), "Hit boundary " + str(pair))
	_check(rolls.is_empty(), "Hit roll count")
	var fixed := {"attack_low": 101, "attack_high": 101}
	rolls = [499, 500, 2499, 2500]
	_check(rules.strike(fixed, 0, 10000) == {"damage": 151, "critical": true}, "Basic crit")
	_check(rules.strike(fixed, 0, 10000) == {"damage": 101, "critical": false}, "Crit boundary")
	var mei_bonus := {"critical_grade": 20, "mei_critical": 20}
	_check(rules.strike(fixed, 99, 10000, mei_bonus).damage == 320, "Mei critical multiplier")
	_check(rules.strike(fixed, 99, 10000, mei_bonus).damage == 200 and rolls.is_empty(), "Single attack draw or crit threshold")
	rolls = [9500]
	_check(not rules.strike(fixed, 0, 10000, {"crit_bonus_bp": 9500}).critical, "Martial crit cap")
	_check(Rules.mitigate(200, 144) == 81 and Rules.mitigate(200, 144, 100) == 40 and Rules.mitigate(1, 1) == 0, "Mitigation")

	var world := World.new()
	world._combat = rules
	var pc := _character("assassin")
	world._pc = pc
	root.add_child(world)
	await process_frame
	world.set_physics_process(false)
	var target: Dictionary = world._monsters[0]
	_check(target.accuracy == 5 and target.evasion == 2 and target.defense == 2, "Field monster ratings")
	world._player.global_position = target.body.global_position + Vector3.BACK * 1.5
	world._selected_monster_index = 0
	pc.apply_customization_draft({"level": 180, "rank": 12, "route": "lawful"})
	var stats := pc.effective_stats()
	_check(stats.accuracy == 380 and stats.evasion == 382, "Assassin growth and rank soul")
	var id := "martial_assassin_d6c72413af75"
	var skill := Catalog.skill(Catalog.ordinary[id], 1)
	pc.trained_phases[id] = 1
	pc.mp = 100
	target.hp = 10000
	rolls = [9999, 0, stats.attack_high, 499]
	world._perform_skill(skill)
	_check(rolls.size() == 4 and pc.mp == 94 and world._skill_cooldown(skill) > 0, "Windup rolled or cost missing")
	pc.customization.explicit = {"attack": 1}
	for step in 13:
		world._tick_martial()
	_check(target.hp == 10000 and rolls.size() == 3 and pc.mp == 94 and world._skill_cooldown(skill) > 0, "Miss drew attack or refunded action")
	for step in 24:
		world._tick_martial()
	var damage: int = (stats.attack_high + 40) * 55 / 100 * 15 / 10 * 100 / 102
	_check(rolls.is_empty() and target.hp == 10000 - damage, "Second hit snapshot or independent crit")

	pc = _character("mei_liuzhen")
	world._pc = pc
	pc.customization.explicit = {"defense": 0}
	var hp := pc.hp
	var barrier := pc.barrier
	target.attack = 1
	rolls = [9999, 0]
	world._monster_attack_player(target)
	_check(pc.hp == hp and pc.barrier == barrier, "Miss spent barrier")
	world._monster_attack_player(target)
	_check(pc.hp == hp and pc.barrier == barrier - 1, "Full absorption")
	world._player.global_position = Vector3.BACK * 12
	world._monster_attack_player(target)
	_check(rolls.is_empty() and pc.barrier == barrier - 1, "Safe zone consumed draw")
	target.hp = 3
	world._apply_damage_to_monster(0, 1000, false)
	_check(pc.best_hit_damage == 3, "Overkill credited")
	world._travel_to_map("training_beihai_01")
	var training: Dictionary = world._monsters[0]
	_check(training.defense == 180 and training.accuracy == 300 and training.evasion == 120 and training.attack_min == 70 and training.attack == 140, "Training stats")
	world.queue_free()
	await process_frame
	if failures == 0:
		print("PASS combat_rules_smoke.gd")
	quit(0 if failures == 0 else 1)
