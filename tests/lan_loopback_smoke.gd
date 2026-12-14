extends SceneTree

const LAN_MANAGER_SCRIPT: Script = preload("res://scripts/gameplay/lan_session_manager.gd")
const WORLD_UI_SCRIPT: Script = preload("res://scripts/gameplay/xuanbo_world_ui.gd")
const PLAYABLE_CHARACTER: Script = preload("res://scripts/gameplay/playable_character.gd")
const TEST_PORT: int = 24581


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var host_branch := Node.new()
	host_branch.name = "HostBranch"
	root.add_child(host_branch)
	var host_mp := SceneMultiplayer.new()
	host_mp.root_path = host_branch.get_path()
	set_multiplayer(host_mp, host_branch.get_path())

	var client_branch := Node.new()
	client_branch.name = "ClientBranch"
	root.add_child(client_branch)
	var client_mp := SceneMultiplayer.new()
	client_mp.root_path = client_branch.get_path()
	set_multiplayer(client_mp, client_branch.get_path())

	var host_mgr: LanSessionManager = LAN_MANAGER_SCRIPT.new()
	host_mgr.name = "LanSessionManager"
	host_branch.add_child(host_mgr)
	var client_mgr: LanSessionManager = LAN_MANAGER_SCRIPT.new()
	client_mgr.name = "LanSessionManager"
	client_branch.add_child(client_mgr)
	await process_frame

	var host_info := {
		"character_id": "char_host_01",
		"name": "房主剑客",
		"class_id": "sword",
		"level": 3,
		"map_id": "xuanbo_world",
	}
	host_mgr.set_local_character(host_info)
	var hr: Dictionary = host_mgr.host_room("测试房间", TEST_PORT, "rxjh")
	if not _require(hr.get("ok", false), "host_room failed: %s" % hr):
		return
	var reg_host: Dictionary = host_mgr.register_member(1, host_info, "rxjh")
	if not _require(reg_host.get("ok", false), "host self-register failed"):
		return

	var host_chats: Array = []
	var client_chats: Array = []
	host_mgr.chat_received.connect(func(ch: String, sender: String, txt: String, _npc: bool):
		host_chats.append([ch, sender, txt])
	)
	client_mgr.chat_received.connect(func(ch: String, sender: String, txt: String, _npc: bool):
		client_chats.append([ch, sender, txt])
	)

	var client_info := {
		"character_id": "char_client_02",
		"name": "客端刀客",
		"class_id": "blade",
		"level": 2,
		"map_id": "xuanbo_world",
	}
	client_mgr.set_local_character(client_info)
	var jr: Dictionary = client_mgr.join_room("127.0.0.1", TEST_PORT, "rxjh")
	if not _require(jr.get("ok", false), "join_room failed: %s" % jr):
		return

	for _i: int in range(60):
		await process_frame
		if host_mgr.members.size() >= 2 and client_mgr.members.size() >= 2:
			break
	if not _require(host_mgr.members.size() == 2 and client_mgr.members.size() == 2, "expected 2 members synced"):
		return

	# Verify client position sync to host
	client_mgr.sync_local_state("liuzheng_pass", Vector3(3.5, 0.0, -4.0), 1.2, 115, 6)
	var client_pid := 0
	for pid: Variant in host_mgr.members:
		if int(pid) > 1:
			client_pid = int(pid)
			break
	if not _require(client_pid > 1, "expected client peer id > 1"):
		return
	for _i: int in range(30):
		await process_frame
		if str(host_mgr.members[client_pid].get("map_id", "")) == "liuzheng_pass":
			break
	if not _require(str(host_mgr.members[client_pid].get("map_id", "")) == "liuzheng_pass", "client map_id did not sync to host"):
		return

	# Verify chat broadcast from client -> host -> client
	var cr: Dictionary = client_mgr.send_lan_chat("world", "大家好，一起刷柳正关！", 10.0)
	if not _require(cr.get("ok", false), "client send_lan_chat failed"):
		return
	for _i: int in range(30):
		await process_frame
		if host_chats.size() >= 1 and client_chats.size() >= 1:
			break
	if not _require(host_chats.size() >= 1 and client_chats.size() >= 1, "chat did not broadcast to both peers"):
		return
	if not _require(host_chats[0][2] == "大家好，一起刷柳正关！" and client_chats[0][2] == "大家好，一起刷柳正关！", "chat text mismatch"):
		return

	# Verify authoritative monster sync, client attack intent, and party shared XP
	var host_attacks: Array = []
	var client_monsters: Array = []
	var client_xp_awards: Array = []
	host_mgr.attack_intent_received.connect(func(pid: int, idx: int, dmg: int, is_sk: bool, sk_name: String):
		host_attacks.append([pid, idx, dmg, is_sk, sk_name])
	)
	client_mgr.monster_states_received.connect(func(map_id: String, states: Array):
		client_monsters.append([map_id, states])
	)
	client_mgr.shared_rewards_awarded.connect(func(xp: int, practice: int, progress: int, m_name: String):
		client_xp_awards.append([xp, practice, progress, m_name])
	)

	client_mgr.send_attack_intent(0, 45, true, "狂风刀法·二式")
	host_mgr.sync_local_state("liuzheng_pass", Vector3(2.0, 0.0, -4.0), 0.0, 115, 5)
	host_mgr.sync_monster_states("liuzheng_pass", [{"hp": 55, "max_hp": 100, "pos": [1.0, 0.0, -5.0], "enraged": false}])
	for _i: int in range(30):
		await process_frame
		if host_attacks.size() >= 1 and client_monsters.size() >= 1:
			break
	if not _require(host_attacks.size() == 1 and host_attacks[0][2] == 45 and host_attacks[0][4] == "狂风刀法·二式", "host did not receive attack intent"):
		return
	if not _require(client_monsters.size() >= 1 and client_monsters[0][0] == "liuzheng_pass" and int(client_monsters[0][1][0]["hp"]) == 55, "client did not receive monster state"):
		return

	host_mgr.create_party({"character_id": "char_host_01", "name": "房主剑客", "level": 3, "peer_id": 1})
	host_mgr.add_party_member({"character_id": "char_client_02", "name": "客端刀客", "level": 3, "peer_id": client_pid})
	var host_share := host_mgr.broadcast_party_rewards(100, 125, "修炼怪", "liuzheng_pass", Vector3(2.0, 0.0, -4.0), 105, 500, 115, 5)
	for _i: int in range(30):
		await process_frame
		if client_xp_awards.size() >= 1:
			break
	if not _require(client_xp_awards.size() == 1 and host_share.xp + int(client_xp_awards[0][0]) == 105 and host_share.practice + int(client_xp_awards[0][1]) == 131, "Party XP and practice pools must independently sum to 105 and 131"):
		return
	if not _require(host_share.progress == 0 and client_xp_awards[0][2] == 500, "Ineligible host diluted ascension progress"):
		return
	host_share = host_mgr.broadcast_party_rewards(100, 125, "修炼怪", "liuzheng_pass", Vector3(2.0, 0.0, -4.0), 105, 500, 115, 6)
	for _i in 30:
		await process_frame
		if client_xp_awards.size() == 2:
			break
	if not _require(client_xp_awards.size() == 2 and host_share.progress + client_xp_awards[1][2] == 525, "Ascension pool bonus"):
		return

	# Verify duplicate character_id and wrong password rejection
	var dup_res: Dictionary = host_mgr.register_member(99, client_info, "rxjh")
	if not _require(not dup_res.get("ok", true), "duplicate character_id must be rejected"):
		return
	var bad_pw: Dictionary = host_mgr.register_member(98, {"character_id": "char_98", "name": "路人"}, "wrong")
	if not _require(not bad_pw.get("ok", true), "wrong password must be rejected"):
		return

	# Verify XuanboWorldUI LAN panel renders members and party roster cleanly
	var ui: XuanboWorldUI = WORLD_UI_SCRIPT.new()
	root.add_child(ui)
	await process_frame
	var pc = PLAYABLE_CHARACTER.create_new({
		"character_id": "char_host_01",
		"name": "房主剑客",
		"class_id": "sword",
		"appearance": {"body_type": "male", "skin_tone_id": "ivory", "hairstyle_id": "high_knot", "outfit_palette_id": "indigo"},
		"created_at_utc": "2026-12-14T00:00:00Z",
	})["character"]
	ui.update_lan_snapshot(host_mgr.mode, host_mgr.room_name, host_mgr.room_port, host_mgr.members, host_mgr.party)
	ui.open_panel("lan", pc)
	if not _require(ui.is_panel_open(), "LAN panel should open"):
		return
	ui.queue_free()

	client_mgr.leave_room()
	host_mgr.leave_room()
	client_branch.queue_free()
	host_branch.queue_free()
	await process_frame
	print("PASS lan_loopback_smoke.gd")
	quit(0)


func _require(cond: bool, msg: String) -> bool:
	if cond:
		return true
	push_error("lan_loopback_smoke failed: %s" % msg)
	quit(1)
	return false
