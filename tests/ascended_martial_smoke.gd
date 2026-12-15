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


func _failed() -> Dictionary:
	return {"ok": false}


func _character(cid: String) -> PlayableCharacter:
	var result := PlayableCharacter.create_new({
		"character_id": "higher_" + cid, "name": "升天弟子", "class_id": cid,
		"appearance": {"body_type": "female" if cid == "dongling_shennv" else "male", "skin_tone_id": "ivory", "hairstyle_id": "high_knot", "outfit_palette_id": "indigo"},
		"created_at_utc": "2026-12-14T00:00:00Z",
	})
	var pc: PlayableCharacter = result.character
	pc.apply_customization_draft({"level": 180, "rank": 12, "route": "lawful", "silver": 1000000000, "practice": 1000000000})
	return pc


func _resources(pc: PlayableCharacter) -> void:
	_check(not pc.eligible_for_ascension(5, 115, 115) and not pc.eligible_for_ascension(6, 115, 104) and pc.eligible_for_ascension(6, 180, 170), "Eligibility boundary")
	pc.ascension_exp = 9750
	pc.grant_ascension_progress(500)
	_check(pc.ascension_exp == 250 and pc.unclaimed_heavenly_stones == 1, "Wrong progress remainder")
	_check(not pc.exchange_ascension("convert", 1, "", _saved).ok, "Converted pending stone")
	_check(not pc.exchange_ascension("claim", 1, "", _failed).ok and pc.get_item_quantity(pc.STONE) == 0 and pc.unclaimed_heavenly_stones == 1, "Claim rollback")
	_check(pc.exchange_ascension("claim", 1, "", _saved).ok and not pc.discard_item(pc.inventory.size() - 1).ok, "Stone discard")
	pc.deposit_item(pc.inventory.size() - 1)
	_check(not pc.exchange_ascension("convert", 1, "", _saved).ok, "Converted warehouse stone")
	pc.withdraw_item(0)
	_check(not pc.exchange_ascension("convert", 1, "", _failed).ok and pc.ascension_points == 0 and pc.get_item_quantity(pc.STONE) == 1, "Conversion rollback")
	_check(pc.exchange_ascension("convert", 1, "", _saved).ok and pc.ascension_points == 1, "Stone conversion")
	var id := "ascended_sword_righteous_23509d7aa225"
	var book: String = Catalog.ascended[id].book
	var silver := pc.silver
	var practice := pc.practice
	_check(not pc.exchange_ascension("buy", 1, id, _failed).ok and pc.silver == silver and pc.get_item_quantity(book) == 0, "Purchase rollback")
	_check(pc.exchange_ascension("buy", 1, id, _saved).ok, "Purchase")
	var restored: PlayableCharacter = PlayableCharacter.from_profile_record(pc.to_profile_record()).character
	_check(restored.get_item_quantity(book) == 1 and restored.ascension_exp == 250, "Book or progress lost on reload")
	_check(not restored.train_martial(id, 1, _failed).ok and restored.get_item_quantity(book) == 1 and restored.silver == pc.silver and restored.practice == practice, "Reading rollback")
	_check(restored.train_martial(id, 1, _saved).ok and not restored.train_martial(id, 2, _failed).ok and restored.ascension_points == 1 and restored.ascension_invested.is_empty(), "Upgrade rollback")
	_check(restored.train_martial(id, 2, _saved).ok and not restored.train_martial(id, 3, _saved).ok, "Insufficient points")
	var record := restored.to_profile_record()
	record.playable_state.ascension_invested[id] = 7
	_check(not PlayableCharacter.from_profile_record(record).ok, "Invalid invested points accepted")
	_check(not restored.ascension_reset_quote().ok, "Reset without token")
	_check(not restored.exchange_ascension("buy_token", 1, "", _failed).ok and restored.get_item_quantity(pc.RESET_TOKEN) == 0, "Token purchase rollback")
	_check(restored.exchange_ascension("buy_token", 2, "", _saved).ok, "Buy tokens")
	_check(not restored.discard_item(restored.inventory.size() - 1).ok and not restored.sell_item(restored.inventory.size() - 1).ok, "Token sold or discarded")
	var quote := restored.ascension_reset_quote()
	var snapshot := restored.to_profile_record()
	_check(not restored.reset_ascension(quote, _failed).ok and restored.to_profile_record() == snapshot, "Reset rollback")
	restored.inventory.clear()
	restored.add_item(pc.RESET_TOKEN, 2)
	for i in 59:
		restored.inventory.append({"item_id": "material_luck_charm", "quantity": 1})
	_check(not restored.ascension_reset_quote().ok and not restored.reset_ascension(quote, _saved).ok, "Full bag accepted refund")
	restored.remove_item(pc.RESET_TOKEN)
	_check(not restored.reset_ascension(quote, _saved).ok, "Stale quote")
	quote = restored.ascension_reset_quote()
	_check(quote.ok and quote.slots == 0 and restored.reset_ascension(quote, _saved).ok, "Token slot not reused")
	_check(restored.get_item_quantity(pc.STONE) == 1 and restored.trained_phases[id] == 1 and restored.ascension_invested.is_empty(), "Refund missing")
	restored.remove_item(pc.STONE)
	restored.add_item(pc.RESET_TOKEN)
	_check(not restored.reset_ascension(quote, _saved).ok and restored.get_item_quantity(pc.RESET_TOKEN) == 1, "Zero refund consumed token")
	pc.unclaimed_heavenly_stones = 10000
	_check(pc.exchange_ascension("claim", 9999, "", _saved).ok and pc.exchange_ascension("claim", 1, "", _saved).ok and pc.inventory.back().quantity == 1, "Stack split")
	pc.unclaimed_heavenly_stones = 1
	pc.inventory.pop_back()
	for i in 60:
		pc.inventory.append({"item_id": "material_luck_charm", "quantity": 1})
	_check(not pc.exchange_ascension("claim", 1, "", _saved).ok and pc.unclaimed_heavenly_stones == 1, "Full inventory consumed pending stone")


func _check_buff(world: World, pc: PlayableCharacter, target: Dictionary) -> void:
	var sk := pc.skill
	_check(pc.ascension_buff.id == sk.id and pc.ascension_buff.remaining == sk.effect.duration_steps, "Activation " + sk.id)
	var loaded: PlayableCharacter = PlayableCharacter.from_profile_record(pc.to_profile_record()).character
	_check(loaded.ascension_buff == pc.ascension_buff and loaded.skill_cooldowns == pc.skill_cooldowns, "Buff reload")
	loaded.add_item(pc.RESET_TOKEN)
	var quote := loaded.ascension_reset_quote()
	var points := loaded.ascension_points
	_check(not loaded.reset_ascension(quote, _failed).ok and loaded.ascension_buff == pc.ascension_buff and loaded.skill == sk, "Reset lost active effect on failure")
	_check(loaded.reset_ascension(quote, _saved).ok and loaded.skill.phase == 1 and loaded.skill.id == sk.id and loaded.ascension_buff.is_empty() and loaded.skill_cooldowns == pc.skill_cooldowns, "Reset changed cooldown or slot")
	_check(loaded.ascension_points == points and loaded.get_item_quantity(pc.STONE) == quote.refund and loaded.unclaimed_heavenly_stones == 0, "Refund duplicated points")
	for id: String in quote.entries:
		_check(loaded.trained_phases[id] == 1, "Inactive route not reset")
	if sk.effect.has("block_chance_bp"):
		_check(sk.effect.block_chance_bp == 5800, "Guard chance")
		var original := world._combat.draw
		var rolls := [5799, 5800, 0]
		world._combat.draw = func(_low: int, _high: int): return rolls.pop_front()
		world._dodge_timer = 0.1
		var hp := pc.hp
		world._monster_attack_player(target)
		_check(pc.hp == hp and rolls.size() == 3, "Dodge before guard")
		world._dodge_timer = 0
		world._monster_attack_player(target)
		_check(pc.hp == hp and rolls.size() == 2, "Guard before hit")
		world._monster_attack_player(target)
		_check(pc.hp == hp - target.attack * 100 / (100 + pc.effective_stats().defense) and rolls.is_empty(), "Guard damage")
		world._combat.draw = original
		pc.ascension_buff.remaining = 1
		world._tick_ascension_effects()
		_check(pc.ascension_buff.is_empty(), "Guard expiry")
		return
	var other: Dictionary = world._monsters[1]
	var home: Vector3 = other.body.global_position
	var bow: bool = sk.effect.has("secondary_attack_multiplier_bp")
	if bow:
		other.body.global_position = target.body.global_position + Vector3(1.5, 0, 0)
		other.hp = 100000
	world._attack_cd = 0
	pc.mp = sk.effect.normal_extra_mana - 1
	world._perform_normal_attack()
	_check(world._attack_cd == 0 and target.hp == 100000 and world._cast.is_empty(), "Low mana triggered attack")
	pc.mp = 100
	world._perform_normal_attack()
	_check(pc.mp == 100 - sk.effect.normal_extra_mana, "Normal attack mana")
	var stats := pc.effective_stats()
	if bow:
		_check(world._cast.arrows.size() == 2 and other.hp == 100000, "Secondary arrow not queued")
		var arrow: Dictionary = world._cast.arrows[0]
		_check(arrow.stats == stats, "Bow attack snapshot")
		for step in 18:
			world._tick_martial()
		_check(world._projectiles.is_empty(), "Arrow fired early")
		world._tick_martial()
		_check(world._projectiles.size() == 2, "Arrow launch")
		for step in 70:
			world._tick_martial()
		_check(other.hp == 100000 - stats.attack_low * 95 / 100 * 100 / 102 and target.hp == 100000 - stats.attack_low * 100 / 102, "Secondary hit")
		var original := world._combat.draw
		var rolls := [9999, 0, stats.attack_high]
		world._combat.draw = func(_low: int, _high: int): return rolls.pop_front()
		world._attack_cd = 0
		target.hp = 100000
		other.hp = 100000
		world._perform_normal_attack()
		_check(rolls.size() == 3, "Bow rolled before contact")
		for step in 70:
			world._tick_martial()
		_check(rolls.is_empty() and target.hp == 100000 and other.hp == 100000 - stats.attack_high * 95 / 100 * 100 / 102, "Independent arrow hits or secondary crit")
		world._combat.draw = original
		other.body.global_position = home
		world._attack_cd = 0
		var spent := pc.mp
		world._perform_normal_attack()
		_check(world._cast.arrows.size() == 1 and pc.mp == spent, "Paid without second target")
		for step in 70:
			world._tick_martial()
	else:
		var base: int = stats.attack_low + sk.effect.normal_flat_power
		_check(100000 - target.hp == base * 100 / 102, "Flat power")
	world._attack_cd = 0
	world._action_anim_timer = 0
	world._perform_skill(sk)
	_check(pc.ascension_buff.is_empty() and world._skill_cooldown(sk) == 1, "Free toggle reset cooldown")
	var pos: Vector3 = world._player.global_position
	world._player.global_position = Vector3(0, 0, 30)
	world._selected_monster_index = -1
	pc.ascension_buff = {"id": sk.id, "phase": sk.phase, "remaining": 1}
	var mana := pc.mp
	world._perform_normal_attack()
	_check(pc.mp == mana and world._cast.is_empty(), "Empty attack spent mana")
	world._tick_ascension_effects()
	world._player.global_position = pos
	world._selected_monster_index = 0


func _check_wounds(world: World, target: Dictionary, sk: Dictionary) -> void:
	var original := world._combat.draw
	var rolls := [9999]
	world._combat.draw = func(_low: int, _high: int): return rolls.pop_front()
	_check(target.hp == 100000 and world._fractured_stat(target, 100) == 85, "Fracture without upfront damage")
	for tick in 59:
		world._tick_ascension_effects()
	_check(target.hp == 100000, "Early bleed")
	world._apply_fracture(target, sk, 1500)
	for tick in 241:
		world._tick_ascension_effects()
	_check(target.hp == 100000 - 5 * sk.effect.bleed_per_tick and world._fractured_stat(target, 100) == 85, "Shared bleed phase")
	for tick in 329:
		world._tick_ascension_effects()
	_check(not target.has("wounds") and target.hp == 100000 - 5 * sk.effect.bleed_per_tick, "Fracture expiry")
	world._apply_fracture(target, sk, 1500)
	for tick in 330:
		world._tick_ascension_effects()
	_check(target.has("wounds") and not target.has("bleed_timer"), "Bleed timer survived its last source")
	world._apply_fracture(target, sk, 1500)
	for tick in 60:
		world._tick_ascension_effects()
	_check(target.hp == 100000 - 11 * sk.effect.bleed_per_tick, "New bleed inherited expired timer")
	for tick in 510:
		world._tick_ascension_effects()
	_check(rolls.size() == 1, "Bleed consumed combat draw")
	world._skill_cooldowns.clear()
	world._perform_skill(sk)
	for tick in 150:
		world._tick_martial()
	_check(rolls.is_empty() and not target.has("wounds") and not target.has("bleed_timer"), "Miss applied fracture or bleed")
	world._combat.draw = original


func _run() -> void:
	var sword := _character("sword")
	_resources(sword)
	var world := World.new()
	world._combat.draw = func(low: int, high: int): return 500 if high == 9999 else low
	world._pc = _character("sword")
	root.add_child(world)
	await process_frame
	world.set_physics_process(false)
	var target: Dictionary = world._monsters[0]
	world._player.global_position = target.body.global_position + Vector3(0, 0, 1.5)
	world._selected_monster_index = 0
	var count := 0
	var stages := 0
	var cast_count := 0
	for cid: String in Catalog.by_class:
		var pc := _character(cid)
		world._pc = pc
		pc.ascension_points = 5000
		for dependencies in [false, true]:
			for row: Dictionary in Catalog.by_class[cid]:
				if not row.has("manual"):
					continue
				var definition: Dictionary = Catalog.ascended[row.id]
				if definition.has("dependency") != dependencies:
					continue
				count += 1
				if row.route != "any" and row.route != pc.route:
					_check(not pc.exchange_ascension("buy", 1, row.id, _saved).ok, "Wrong route")
					pc.apply_customization_draft({"route": row.route})
				var silver := pc.silver
				var practice := pc.practice
				_check(not pc.train_martial(row.id, 1, _saved).ok, "Learned without book")
				_check(pc.exchange_ascension("buy", 1, row.id, _saved).ok and not pc.trained_phases.has(row.id), "Book " + row.id)
				var points := pc.ascension_points
				for phase in range(1, row.phases + 1):
					stages += 1
					if not _check(pc.train_martial(row.id, phase, _saved).ok, "Phase " + row.id):
						break
					_check(not pc.train_martial(row.id, phase, _saved).ok, "Duplicate stage")
					points -= phase - 1
					_check(pc.ascension_points == points and pc.silver == silver - row.price - 100 * row.level and pc.practice == practice - 10 * row.level * row.level and pc.get_item_quantity(definition.book) == 0, "Costs " + row.id)
				cast_count += 1
				_check(pc.assign_skill_slot(1, row.id).ok, "Cannot equip " + row.id)
				pc.hp = pc.effective_stats().max_hp
				pc.mp = 5000
				pc.barrier = 0
				target.hp = 100000
				world._skill_cooldowns.clear()
				world._perform_skill(pc.skill)
				if not _check(not world._cast.is_empty(), "Cannot cast " + row.id):
					continue
				var damage := 0
				if pc.skill.has("damage_multiplier"):
					damage = (pc.effective_stats().attack_low + pc.skill.power) * definition.action.attack_multiplier_per_hit_bp / 10000
					damage = damage * 100 / (100 + target.defense)
				for tick in 150:
					if world._cast.is_empty() and world._projectiles.is_empty():
						break
					world._tick_martial()
				_check(pc.mp == 5000 - pc.skill.mp_cost, "Mana " + row.id)
				if pc.skill.recovery:
					_check(pc.barrier > 0 and target.hp == 100000 and world._skill_cooldowns.get("ascended_barrier_recovery") == 240.0, "Barrier recovery")
				elif definition.has("dependency"):
					_check_wounds(world, target, pc.skill)
				elif pc.skill.has("effect"):
					_check_buff(world, pc, target)
				else:
					_check(target.hp == 100000 - damage, "Damage " + row.id)
		world._ui.open_panel("skills", pc)
		world._ui.close_panel()
		var loaded: PlayableCharacter = PlayableCharacter.from_profile_record(pc.to_profile_record()).character
		_check(loaded.ascension_invested == pc.ascension_invested and loaded.trained_phases == pc.trained_phases and loaded.skill == pc.skill, "Reload " + cid)
	world._travel_to_map("anmi_village")
	world._apply_damage_to_monster(2, 99999, false)
	_check(world._pc.level == 180 and world._pc.ascension_exp == 6000, "Max level boss progress")
	world.queue_free()
	await process_frame
	_check(count == 302 and stages == 3019 and cast_count == 302, "Coverage %d / %d / %d" % [count, stages, cast_count])
	if failures == 0:
		print("PASS ascended_martial_smoke.gd")
	quit(0 if failures == 0 else 1)
