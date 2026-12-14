extends SceneTree

const PLAYABLE_CHARACTER: Script = preload("res://scripts/gameplay/playable_character.gd")
const LAN_MANAGER: Script = preload("res://scripts/gameplay/lan_session_manager.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var pc_a: PlayableCharacter = PLAYABLE_CHARACTER.create_new({
		"character_id": "char_lan_a",
		"name": "甲侠士",
		"class_id": "sword",
		"appearance": {"body_type": "male", "skin_tone_id": "ivory", "hairstyle_id": "high_knot", "outfit_palette_id": "indigo"},
		"created_at_utc": "2026-12-14T00:00:00Z",
	})["character"]
	var pc_b: PlayableCharacter = PLAYABLE_CHARACTER.create_new({
		"character_id": "char_lan_b",
		"name": "乙侠士",
		"class_id": "blade",
		"appearance": {"body_type": "male", "skin_tone_id": "ivory", "hairstyle_id": "high_knot", "outfit_palette_id": "indigo"},
		"created_at_utc": "2026-12-14T00:00:00Z",
	})["character"]

	# 1. LAN host & member validation
	var lan: LanSessionManager = LAN_MANAGER.new()
	root.add_child(lan)
	var host_res: Dictionary = lan.host_room("测试房间", 24579, "secret", "hash_v1", true, false)
	if not _require(host_res.get("ok", false), "host_room failed: %s" % host_res):
		return
	if not _require(not lan.register_member(2, {"character_id": "char_lan_b"}, "wrong", "hash_v1").get("ok", true), "Wrong password must be rejected"):
		return
	if not _require(not lan.register_member(2, {"character_id": "char_lan_b"}, "secret", "bad_hash").get("ok", true), "Mismatched rules hash must be rejected"):
		return
	if not _require(lan.register_member(1, {"character_id": "char_lan_a", "name": "甲侠士", "level": 10}, "secret", "hash_v1").get("ok", false), "Register A failed"):
		return
	if not _require(lan.register_member(2, {"character_id": "char_lan_b", "name": "乙侠士", "level": 10}, "secret", "hash_v1").get("ok", false), "Register B failed"):
		return
	if not _require(not lan.register_member(3, {"character_id": "char_lan_a"}, "secret", "hash_v1").get("ok", true), "Duplicate character_id must be rejected"):
		return

	# 2. Party & Contract 19 Shared XP (100 base -> 105 pool -> 53 / 52)
	lan.create_party({"character_id": "char_lan_a", "name": "甲侠士", "level": 10, "peer_id": 1})
	lan.add_party_member({"character_id": "char_lan_b", "name": "乙侠士", "level": 10, "peer_id": 2})
	var xp_members: Array[Dictionary] = [
		{"character_id": "char_lan_a", "level": 10},
		{"character_id": "char_lan_b", "level": 10},
	]
	var dist: Dictionary = LAN_MANAGER.compute_shared_xp_distribution(100, xp_members)
	if not _require(int(dist["pool"]) == 105 and int(dist["shares"]["char_lan_a"]) == 53 and int(dist["shares"]["char_lan_b"]) == 52, "Contract 19 shared XP mismatch: %s" % dist):
		return

	# 3. Chat throttling & length cap
	if not _require(lan.send_chat_message("char_lan_a", "甲侠士", "world", "大家好", 10.0).get("ok", false), "First world chat should succeed"):
		return
	if not _require(not lan.send_chat_message("char_lan_a", "甲侠士", "world", "刷屏", 11.0).get("ok", true), "World chat within 3s must be throttled"):
		return
	if not _require(lan.send_chat_message("char_lan_a", "甲侠士", "party", "队内集合", 11.0).get("ok", false), "Party chat should succeed"):
		return

	# 4. Contract 71 2-Player Trade
	pc_a.silver = 1000
	pc_b.silver = 500
	pc_a.add_item("material_enhance_stone", 2)
	if not _require(lan.start_trade("char_lan_a", "char_lan_b").get("ok", false), "start_trade failed"):
		return
	if not _require(lan.accept_trade("char_lan_b").get("ok", false), "accept_trade failed"):
		return
	var offer_a_items: Array[Dictionary] = [{"item_id": "material_enhance_stone", "quantity": 2}]
	if not _require(lan.set_trade_offer("char_lan_a", offer_a_items, 100).get("ok", false), "set_trade_offer A failed"):
		return
	var offer_b_items: Array[Dictionary] = []
	if not _require(lan.set_trade_offer("char_lan_b", offer_b_items, 300).get("ok", false), "set_trade_offer B failed"):
		return
	lan.lock_trade_offer("char_lan_a")
	lan.lock_trade_offer("char_lan_b")
	lan.confirm_and_commit_trade("char_lan_a", pc_a, pc_b)
	var commit_res: Dictionary = lan.confirm_and_commit_trade("char_lan_b", pc_a, pc_b)
	if not _require(commit_res.get("ok", false) and not commit_res.get("waiting_other", true), "Trade commit failed"):
		return
	if not _require(pc_a.silver == 1200 and pc_b.silver == 300 and pc_b.get_item_quantity("material_enhance_stone") == 2, "Trade balances/items mismatch"):
		return

	# 5. Disconnect grace pruning (120s)
	lan.mark_member_disconnected(2, 100.0)
	var pruned_early: Array[int] = lan.prune_expired_seats(219.0)
	if not _require(pruned_early.is_empty(), "Should not prune before 120s"):
		return
	var pruned_late: Array[int] = lan.prune_expired_seats(220.0)
	if not _require(pruned_late.size() == 1 and pruned_late[0] == 2, "Should prune peer 2 at 120s"):
		return
	lan.leave_room()

	# 6. Tulingfu, Repurchase, and Pouch
	pc_a.save_tuling_slot("liuzheng_pass", "柳正关", [0.0, 0.0, 12.0], 0.0)
	pc_a.add_item("material_fire_stone", 1)
	var idx := pc_a.inventory.size() - 1
	pc_a.sell_item(idx)
	if not _require(pc_a.repurchase_history.size() == 1 and pc_a.repurchase_item(0).get("ok", false), "Shop repurchase failed"):
		return
	pc_a.move_to_pouch(pc_a.inventory.size() - 1)
	if not _require(pc_a.pouch_items.size() == 1 and pc_a.move_from_pouch(0).get("ok", false), "Pouch move failed"):
		return

	print("PASS lan_party_trade_smoke.gd")
	quit(0)


func _require(cond: bool, msg: String) -> bool:
	if not cond:
		push_error(msg)
		quit(1)
		return false
	return true
