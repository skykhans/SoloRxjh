extends SceneTree

const Catalog := preload("res://scripts/gameplay/qigong_catalog.gd")
const World := preload("res://scripts/gameplay/xuanbo_world.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _save() -> Dictionary:
	return {"ok": true}


func _fail() -> Dictionary:
	return {"ok": false}


func _character(cid: String) -> PlayableCharacter:
	var result := PlayableCharacter.create_new({
		"character_id": "passive_" + cid, "name": "气功弟子", "class_id": cid,
		"appearance": {"body_type": "female" if cid == "dongling_shennv" else "male", "skin_tone_id": "ivory", "hairstyle_id": "high_knot", "outfit_palette_id": "indigo"},
		"created_at_utc": "2026-12-14T00:00:00Z",
	})
	var pc: PlayableCharacter = result.character
	pc.apply_customization_draft({"level": 180, "rank": 12, "route": "lawful", "silver": 100000000, "qigong_points": 500})
	return pc


func _run() -> void:
	var world := World.new()
	world._pc = _character("sword")
	root.add_child(world)
	await process_frame
	world.set_physics_process(false)
	var learned := 0
	var enabled := 0
	var count := 0
	for cid: String in Catalog.by_class:
		var pc := _character(cid)
		world._pc = pc
		var initial := pc.effective_stats()
		var allocated := 0
		for row: Dictionary in Catalog.by_class[cid]:
			count += 1
			var id: String = row.id
			if row.has("book"):
				var silver := pc.silver
				_check(not pc.train_qigong("allocate", id, _save).ok, "Allocated without book")
				_check(not pc.train_qigong("book", id, _fail).ok and pc.silver == silver and pc.get_item_quantity(row.book) == 0, "Book rollback")
				_check(pc.train_qigong("book", id, _save).ok and pc.silver == silver - row.price, "Book price " + id)
				pc.deposit_item(pc.inventory.size() - 1)
				_check(not pc.train_qigong("read", id, _save).ok, "Warehouse access")
				pc.withdraw_item(0)
				_check(not pc.train_qigong("read", id, _fail).ok and pc.get_item_quantity(row.book) == 1 and not pc.qigong_manuals.has(row.book), "Reading rollback")
				_check(pc.train_qigong("read", id, _save).ok and pc.get_item_quantity(row.book) == 0, "Reading " + id)
				pc.add_item(row.book)
				_check(not pc.train_qigong("read", id, _save).ok and pc.get_item_quantity(row.book) == 1, "Duplicate reading")
				pc.remove_item(row.book)
				learned += 1
			if not row.has("effect"):
				_check(not pc.train_qigong("allocate", id, _save).ok, "Unavailable effect charged points")
				continue
			_check(not pc.train_qigong("allocate", id, _fail).ok and not pc.qigong_allocations.has(id), "Allocation rollback")
			for grade in row.cap:
				_check(pc.train_qigong("allocate", id, _save).ok, "Allocation " + id)
			_check(not pc.train_qigong("allocate", id, _save).ok and pc.active_qigong()[row.effect] == 20, "Cap " + id)
			allocated += row.cap
			enabled += 1
		_check(pc.qigong_points == 500 - allocated, "Pool " + cid)
		var stats := pc.effective_stats()
		_check(stats.accuracy == initial.accuracy + (40 if cid in ["blade", "archer", "han_feiguan"] else 0), "Accuracy " + cid)
		_check(stats.evasion == initial.evasion + (40 if cid in ["sword", "assassin", "han_feiguan", "tan_hualing", "mei_liuzhen", "zhen_fengbai"] else 0), "Evasion " + cid)
		_check(stats.attack == initial.attack + (100 if cid == "mei_liuzhen" else 80) and stats.gangqi == (140 if cid == "musician" else 80), "Pair formula " + cid)
		if cid == "physician":
			var modified := pc.martial_with_qigong({"mp_cost": 21, "heal_hp": 100, "power": 100, "targets": 1, "range": 1.0, "damage_multiplier": 1.0})
			_check(modified.mp_cost == 17 and modified.heal_hp == 130 and modified.power == 140, "Healing and mana reduction")
			pc.mp = 0
			pc.use_consumable("consumable_mana_ginseng")
			_check(pc.mp == 72, "Mana potion gain")
		var record := pc.to_profile_record()
		var restored: PlayableCharacter = PlayableCharacter.from_profile_record(record).character
		_check(restored.active_qigong() == pc.active_qigong() and restored.qigong_manuals == pc.qigong_manuals, "Reload " + cid)
		record.playable_state.qigong_manuals.clear()
		_check(not PlayableCharacter.from_profile_record(record).ok, "Accepted missing manual")
		restored.apply_customization_draft({"level": 1, "rank": 0, "route": "unselected"})
		_check(not restored.active_qigong().has("paired_attack") and restored.qigong_allocations == pc.qigong_allocations, "Lost historical points or still active")
		_check(pc.train_qigong("ginseng", "", _save).ok and not pc.discard_item(pc.inventory.size() - 1).ok, "Ginseng")
		world._ui.open_panel("qigong", pc)
		world._ui.open_panel("qigong_reset", pc)
		world._ui.close_panel()
		var quote := pc.qigong_reset_quote()
		var before := pc.to_profile_record()
		_check(not pc.train_qigong("reset", "", _fail, quote).ok and pc.to_profile_record() == before, "Reset rollback")
		_check(pc.train_qigong("reset", "", _save, quote).ok and pc.effective_stats() == initial and pc.qigong_points == 500 and pc.get_item_quantity(pc.GINSENG) == 0, "Refund " + cid)
		_check(not pc.train_qigong("reset", "", _save, quote).ok and pc.qigong_manuals == restored.qigong_manuals, "Duplicate refund or lost books")
	_check(count == 308 and learned == 140 and enabled == 84, "Coverage")
	world.queue_free()
	await process_frame
	if failures == 0:
		print("PASS qigong_smoke.gd")
	quit(0 if failures == 0 else 1)
