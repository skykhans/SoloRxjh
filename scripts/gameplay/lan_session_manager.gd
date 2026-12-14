class_name LanSessionManager
extends Node

const DEFAULT_PORT: int = 24572
const MAX_ROOM_CONNECTIONS: int = 30
const MAX_PARTY_SIZE: int = 6
const CHAT_MAX_CHARS: int = 120
const WORLD_CHAT_COOLDOWN_SEC: float = 3.0
const PARTY_CHAT_COOLDOWN_SEC: float = 1.0
const DISCONNECT_ENTITY_GRACE_SEC: float = 10.0
const DISCONNECT_SEAT_GRACE_SEC: float = 120.0

signal room_created(room_info: Dictionary)
signal room_joined(room_info: Dictionary)
signal room_left
signal member_joined(member: Dictionary)
signal member_left(peer_id: int)
signal member_state_updated(peer_id: int, state: Dictionary)
signal monster_states_received(map_id: String, states: Array)
signal attack_intent_received(peer_id: int, monster_index: int, damage: int, is_skill: bool, skill_name: String)
signal shared_rewards_awarded(xp_amount: int, practice: int, progress: int, monster_name: String)
signal chat_received(channel: String, sender_name: String, text: String, is_npc: bool)
signal connection_rejected(reason: String)
signal party_updated(party: Dictionary)
signal trade_updated(trade: Dictionary)

var mode: String = "offline" # "offline", "host", "client"
var room_name: String = ""
var room_port: int = DEFAULT_PORT
var room_password: String = ""
var allow_customization: bool = true
var rules_hash: String = ""

var _local_char_info: Dictionary = {}
var members: Dictionary = {} # peer_id -> {peer_id, character_id, name, class_id, level, map_id, connected, disconnect_at}
var party: Dictionary = {"leader_id": "", "members": []} # members: Array[{character_id, name, level, is_npc, peer_id}]
var _last_chat_time: Dictionary = {} # character_id + ":" + channel -> float (monotonic sec)
var _active_trade: Dictionary = {}
var _next_trade_id: int = 1


func _ready() -> void:
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)


func set_local_character(char_info: Dictionary) -> void:
	_local_char_info = char_info.duplicate(true)


func host_room(p_room_name: String, p_port: int = DEFAULT_PORT, p_password: String = "", p_rules_hash: String = "", p_allow_cust: bool = true, bind_network: bool = true) -> Dictionary:
	if mode != "offline":
		return {"ok": false, "error": "请先离开当前房间。"}
	if p_port < 1024 or p_port > 65535:
		return {"ok": false, "error": "端口号必须在 1024～65535 之间。"}
	if bind_network:
		var peer := ENetMultiplayerPeer.new()
		var err := peer.create_server(p_port, MAX_ROOM_CONNECTIONS)
		if err != OK:
			return {"ok": false, "error": "创建局域网房间失败（端口 %d 可能被占用，错误码 %d）。" % [p_port, err]}
		multiplayer.multiplayer_peer = peer
	mode = "host"
	room_name = p_room_name.strip_edges() if not p_room_name.strip_edges().is_empty() else "江湖侠客房"
	room_port = p_port
	room_password = p_password
	rules_hash = p_rules_hash
	allow_customization = p_allow_cust
	members.clear()
	var info := {"room_name": room_name, "port": room_port, "mode": mode, "allow_customization": allow_customization}
	room_created.emit(info)
	return {"ok": true, "room": info}


func join_room(host_ip: String, p_port: int = DEFAULT_PORT, p_password: String = "") -> Dictionary:
	if host_ip.strip_edges().is_empty():
		return {"ok": false, "error": "请输入房主 IP 地址。"}
	if mode != "offline":
		return {"ok": false, "error": "请先离开当前房间。"}
	if p_port < 1024 or p_port > 65535:
		return {"ok": false, "error": "端口号必须在 1024～65535 之间。"}
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(host_ip.strip_edges(), p_port)
	if err != OK:
		return {"ok": false, "error": "连接局域网房间失败（错误码 %d）。" % err}
	multiplayer.multiplayer_peer = peer
	mode = "client"
	room_port = p_port
	room_password = p_password
	var info := {"host_ip": host_ip.strip_edges(), "port": room_port, "mode": mode}
	room_joined.emit(info)
	return {"ok": true, "room": info}


func leave_room() -> void:
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	mode = "offline"
	room_name = ""
	members.clear()
	party = {"leader_id": "", "members": []}
	room_left.emit()


func register_member(peer_id: int, char_info: Dictionary, p_password: String = "", p_rules_hash: String = "") -> Dictionary:
	if not room_password.is_empty() and p_password != room_password:
		return {"ok": false, "error": "房间口令错误。"}
	if not rules_hash.is_empty() and p_rules_hash != rules_hash:
		return {"ok": false, "error": "内容版本/规则哈希不一致。"}
	if members.has(peer_id):
		return {"ok": false, "error": "该连接已注册角色。"}
	if members.size() >= MAX_ROOM_CONNECTIONS:
		return {"ok": false, "error": "房间人数已满（上限 %d）。" % MAX_ROOM_CONNECTIONS}
	var cid := str(char_info.get("character_id", ""))
	if cid.is_empty():
		return {"ok": false, "error": "缺少角色 ID。"}
	for existing_peer: Variant in members:
		if str(members[existing_peer].get("character_id", "")) == cid and bool(members[existing_peer].get("connected", false)):
			return {"ok": false, "error": "同一角色 ID 不能重复进入房间。"}
	var rec := {
		"peer_id": peer_id,
		"character_id": cid,
		"name": str(char_info.get("name", "侠士")),
		"class_id": str(char_info.get("class_id", "sword")),
		"level": int(char_info.get("level", 1)),
		"map_id": str(char_info.get("map_id", "xuanbo_world")),
		"connected": true,
		"disconnect_at": -1.0,
	}
	members[peer_id] = rec
	member_joined.emit(rec)
	return {"ok": true, "member": rec}


func mark_member_disconnected(peer_id: int, now_sec: float) -> void:
	if members.has(peer_id):
		members[peer_id]["connected"] = false
		members[peer_id]["disconnect_at"] = now_sec
		member_left.emit(peer_id)


func prune_expired_seats(now_sec: float) -> Array[int]:
	var removed: Array[int] = []
	for pid: Variant in members.keys():
		var m: Dictionary = members[pid]
		if not bool(m.get("connected", true)):
			var dt := now_sec - float(m.get("disconnect_at", now_sec))
			if dt >= DISCONNECT_SEAT_GRACE_SEC:
				removed.append(int(pid))
				members.erase(pid)
	return removed


# --- Party & Shared XP (Contract 19) ---

func create_party(leader_info: Dictionary) -> Dictionary:
	var cid := str(leader_info.get("character_id", ""))
	if cid.is_empty():
		return {"ok": false, "error": "缺少队长角色 ID。"}
	party = {
		"leader_id": cid,
		"members": [{
			"character_id": cid,
			"name": str(leader_info.get("name", "侠士")),
			"level": maxi(1, int(leader_info.get("level", 1))),
			"is_npc": false,
			"peer_id": int(leader_info.get("peer_id", 1)),
		}],
	}
	party_updated.emit(party)
	return {"ok": true, "party": party}


func add_party_member(member_info: Dictionary) -> Dictionary:
	var p_members: Array = party.get("members", [])
	if p_members.size() >= MAX_PARTY_SIZE:
		return {"ok": false, "error": "队伍已满（最多 %d 人）。" % MAX_PARTY_SIZE}
	var cid := str(member_info.get("character_id", ""))
	for m: Dictionary in p_members:
		if str(m["character_id"]) == cid:
			return {"ok": false, "error": "该成员已在队伍中。"}
	p_members.append({
		"character_id": cid,
		"name": str(member_info.get("name", "侠士")),
		"level": maxi(1, int(member_info.get("level", 1))),
		"is_npc": bool(member_info.get("is_npc", false)),
		"peer_id": int(member_info.get("peer_id", 0)),
	})
	party_updated.emit(party)
	return {"ok": true, "party": party}


func remove_party_member(character_id: String) -> Dictionary:
	var p_members: Array = party.get("members", [])
	for i: int in range(p_members.size()):
		if str(p_members[i]["character_id"]) == character_id:
			p_members.remove_at(i)
			if str(party.get("leader_id", "")) == character_id:
				party["leader_id"] = str(p_members[0]["character_id"]) if not p_members.is_empty() else ""
			party_updated.emit(party)
			return {"ok": true, "party": party}
	return {"ok": false, "error": "未在队伍中找到该成员。"}


static func compute_shared_xp_distribution(base_xp: int, eligible_members: Array[Dictionary]) -> Dictionary:
	# Contract 19: pool = floor(base_xp * (1 + 0.05 * (N - 1))), weighted by level, remainder by sorted character_id
	if base_xp <= 0 or eligible_members.is_empty():
		return {"pool": 0, "shares": {}}
	var n := eligible_members.size()
	var pool: int = (base_xp * (100 + 5 * (n - 1))) / 100
	var sorted := eligible_members.duplicate(true)
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("character_id", "")) < str(b.get("character_id", ""))
	)
	var total_weight := 0
	for m: Dictionary in sorted:
		total_weight += maxi(1, int(m.get("level", 1)))
	var shares: Dictionary = {}
	var distributed := 0
	for m: Dictionary in sorted:
		var cid := str(m.get("character_id", ""))
		var w := maxi(1, int(m.get("level", 1)))
		var s: int = (pool * w) / total_weight
		shares[cid] = s
		distributed += s
	var rem := pool - distributed
	for i: int in range(rem):
		var cid := str(sorted[i % sorted.size()].get("character_id", ""))
		shares[cid] = int(shares[cid]) + 1
	return {"pool": pool, "shares": shares}


# --- Chat (Contract 19) ---

func send_chat_message(sender_id: String, sender_name: String, channel: String, raw_text: String, now_sec: float) -> Dictionary:
	var text := raw_text.strip_edges()
	if text.is_empty():
		return {"ok": false, "error": "消息不能为空。"}
	if text.length() > CHAT_MAX_CHARS:
		return {"ok": false, "error": "消息长度不能超过 %d 字符。" % CHAT_MAX_CHARS}
	if not channel in ["world", "party"]:
		return {"ok": false, "error": "未知聊天频道：%s" % channel}
	if channel == "party" and party.get("members", []).is_empty():
		return {"ok": false, "error": "当前未加入任何队伍。"}
	var throttle_key := "%s:%s" % [sender_id, channel]
	var cooldown := WORLD_CHAT_COOLDOWN_SEC if channel == "world" else PARTY_CHAT_COOLDOWN_SEC
	if _last_chat_time.has(throttle_key) and (now_sec - float(_last_chat_time[throttle_key])) < cooldown:
		return {"ok": false, "error": "发言过于频繁，请稍候。"}
	_last_chat_time[throttle_key] = now_sec
	var display_channel := ("离线世界" if mode == "offline" else "世界") if channel == "world" else "队伍"
	chat_received.emit(display_channel, sender_name, text, false)
	return {"ok": true, "channel": display_channel, "text": text}


# --- ENet Transport & Sync ---

func sync_local_state(map_id: String, pos: Vector3, yaw: float, level: int, rank: int) -> void:
	if mode == "offline" or not multiplayer.has_multiplayer_peer():
		return
	var state := {
		"map_id": map_id,
		"pos": [pos.x, pos.y, pos.z],
		"yaw": yaw,
		"level": level, "rank": rank,
	}
	if mode == "host":
		if members.has(1):
			members[1].merge(state, true)
		for pid: Variant in members:
			if int(pid) > 1 and bool(members[pid].get("connected", true)):
				_rpc_broadcast_state.rpc_id(int(pid), 1, state)
	elif mode == "client" and multiplayer.get_unique_id() > 1:
		_rpc_client_state.rpc_id(1, state)


func send_lan_chat(channel: String, raw_text: String, now_sec: float) -> Dictionary:
	if mode == "host":
		var cid := str(_local_char_info.get("character_id", "host"))
		var cname := "%s [房主]" % str(_local_char_info.get("name", "侠士"))
		var res := send_chat_message(cid, cname, channel, raw_text, now_sec)
		if res.get("ok", false):
			for pid: Variant in members:
				if int(pid) > 1 and bool(members[pid].get("connected", true)):
					_rpc_broadcast_chat.rpc_id(int(pid), res["channel"], cname, res["text"])
		return res
	if mode == "client":
		var text := raw_text.strip_edges()
		if text.is_empty():
			return {"ok": false, "error": "消息不能为空。"}
		if text.length() > CHAT_MAX_CHARS:
			return {"ok": false, "error": "消息长度不能超过 %d 字符。" % CHAT_MAX_CHARS}
		if not channel in ["world", "party"]:
			return {"ok": false, "error": "未知聊天频道：%s" % channel}
		_rpc_client_chat.rpc_id(1, channel, text)
		return {"ok": true}
	return send_chat_message(
		str(_local_char_info.get("character_id", "local")),
		str(_local_char_info.get("name", "侠士")),
		channel,
		raw_text,
		now_sec
	)


func _on_connected_to_server() -> void:
	if mode == "client":
		_rpc_register_member.rpc_id(1, _local_char_info, room_password, rules_hash)


func _on_connection_failed() -> void:
	leave_room()
	connection_rejected.emit("连接局域网房主失败，请检查 IP、端口或防火墙。")


func _on_server_disconnected() -> void:
	leave_room()
	connection_rejected.emit("房主已关闭房间或断开连接。")


func _on_peer_disconnected(peer_id: int) -> void:
	if mode == "host" and members.has(peer_id):
		mark_member_disconnected(peer_id, Time.get_ticks_msec() / 1000.0)
		for pid: Variant in members:
			if int(pid) > 1 and int(pid) != peer_id and bool(members[pid].get("connected", true)):
				_rpc_remove_member.rpc_id(int(pid), peer_id)


@rpc("any_peer", "reliable")
func _rpc_register_member(char_info: Dictionary, p_password: String, p_rules_hash: String) -> void:
	if mode != "host":
		return
	var sender_id := multiplayer.get_remote_sender_id()
	var res := register_member(sender_id, char_info, p_password, p_rules_hash)
	if not res.get("ok", false):
		_rpc_reject_join.rpc_id(sender_id, str(res.get("error", "加入房间被拒绝。")))
		return
	_rpc_sync_members.rpc_id(sender_id, members)
	for pid: Variant in members:
		if int(pid) > 1 and int(pid) != sender_id and bool(members[pid].get("connected", true)):
			_rpc_add_member.rpc_id(int(pid), sender_id, res["member"])


@rpc("authority", "reliable")
func _rpc_reject_join(reason: String) -> void:
	leave_room()
	connection_rejected.emit(reason)


@rpc("authority", "reliable")
func _rpc_sync_members(peer_members: Dictionary) -> void:
	members = peer_members.duplicate(true)
	var my_id := multiplayer.get_unique_id()
	for pid: Variant in members:
		if int(pid) != my_id:
			member_joined.emit(members[pid])


@rpc("authority", "reliable")
func _rpc_add_member(peer_id: int, rec: Dictionary) -> void:
	members[peer_id] = rec.duplicate(true)
	member_joined.emit(rec)


@rpc("authority", "reliable")
func _rpc_remove_member(peer_id: int) -> void:
	if members.has(peer_id):
		members.erase(peer_id)
		member_left.emit(peer_id)


@rpc("any_peer", "unreliable_ordered")
func _rpc_client_state(state: Dictionary) -> void:
	if mode != "host":
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if not members.has(sender_id):
		return
	members[sender_id]["map_id"] = state.get("map_id", "xuanbo_world")
	members[sender_id]["pos"] = state.get("pos", [0.0, 0.0, 12.0])
	members[sender_id]["yaw"] = float(state.get("yaw", 0.0))
	members[sender_id].level = clampi(int(state.level), 1, 180)
	members[sender_id].rank = clampi(int(state.rank), 0, 12)
	member_state_updated.emit(sender_id, state)
	for pid: Variant in members:
		if int(pid) > 1 and int(pid) != sender_id and bool(members[pid].get("connected", true)):
			_rpc_broadcast_state.rpc_id(int(pid), sender_id, state)


@rpc("authority", "unreliable_ordered")
func _rpc_broadcast_state(peer_id: int, state: Dictionary) -> void:
	if members.has(peer_id):
		members[peer_id]["map_id"] = state.get("map_id", "xuanbo_world")
		members[peer_id]["pos"] = state.get("pos", [0.0, 0.0, 12.0])
		members[peer_id]["yaw"] = float(state.get("yaw", 0.0))
	member_state_updated.emit(peer_id, state)


@rpc("any_peer", "reliable")
func _rpc_client_chat(channel: String, raw_text: String) -> void:
	if mode != "host":
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if not members.has(sender_id):
		return
	var m: Dictionary = members[sender_id]
	var now_sec := Time.get_ticks_msec() / 1000.0
	var res := send_chat_message(str(m.get("character_id", "")), str(m.get("name", "侠客")), channel, raw_text, now_sec)
	if res.get("ok", false):
		for pid: Variant in members:
			if int(pid) > 1 and bool(members[pid].get("connected", true)):
				_rpc_broadcast_chat.rpc_id(int(pid), res["channel"], str(m.get("name", "侠客")), res["text"])


@rpc("authority", "reliable")
func _rpc_broadcast_chat(display_channel: String, sender_name: String, text: String) -> void:
	chat_received.emit(display_channel, sender_name, text, false)


# --- Authoritative Combat & Shared XP Sync ---

func sync_monster_states(map_id: String, states: Array) -> void:
	if mode != "host" or not multiplayer.has_multiplayer_peer():
		return
	for pid: Variant in members:
		if int(pid) > 1 and bool(members[pid].get("connected", true)):
			if str(members[pid].get("map_id", "")) == map_id:
				_rpc_broadcast_monsters.rpc_id(int(pid), map_id, states)


func send_attack_intent(monster_index: int, damage: int, is_skill: bool, skill_name: String) -> void:
	if mode != "client" or not multiplayer.has_multiplayer_peer():
		return
	_rpc_client_attack_intent.rpc_id(1, monster_index, maxi(1, damage), is_skill, skill_name)


func broadcast_party_rewards(base_xp: int, base_practice: int, monster_name: String, kill_map_id: String, kill_pos: Vector3, monster_level: int, base_progress: int, host_level: int, host_rank: int) -> Dictionary:
	var personal := {"xp": base_xp, "practice": base_practice, "progress": base_progress if PlayableCharacter.eligible_for_ascension(host_rank, host_level, monster_level) else 0}
	if mode != "host":
		return personal
	var p_members: Array = party.get("members", [])
	if p_members.size() <= 1:
		return personal
	var eligible: Array[Dictionary] = []
	var ascended: Array[Dictionary] = []
	var peer_by_cid: Dictionary = {}
	for pm: Dictionary in p_members:
		var cid := str(pm.get("character_id", ""))
		var pid := int(pm.get("peer_id", 0))
		if bool(pm.get("is_npc", false)):
			continue
		var m_info: Dictionary = members.get(pid, {})
		if pid > 1 and not bool(m_info.get("connected", false)):
			continue
		if not m_info.is_empty() and str(m_info.get("map_id", kill_map_id)) != kill_map_id:
			continue
		var pos_arr: Array = m_info.get("pos", [])
		if pos_arr.size() >= 3:
			var m_pos := Vector3(float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2]))
			if m_pos.distance_to(kill_pos) > 30.0:
				continue
		var level := host_level if pid == 1 else int(m_info.level)
		var rank := host_rank if pid == 1 else int(m_info.get("rank", 0))
		var member := {"character_id": cid, "level": level}
		eligible.append(member)
		if PlayableCharacter.eligible_for_ascension(rank, level, monster_level):
			ascended.append(member)
		peer_by_cid[cid] = pid
	if eligible.size() <= 1:
		return personal
	var dist := compute_shared_xp_distribution(base_xp, eligible)
	var shares: Dictionary = dist.get("shares", {})
	var host_cid := str(_local_char_info.get("character_id", ""))
	var practice: Dictionary = compute_shared_xp_distribution(base_practice, eligible).shares
	var progress: Dictionary = compute_shared_xp_distribution(base_progress, ascended).shares
	if not peer_by_cid.values().has(1):
		return personal
	for cid: String in shares:
		var share_xp := int(shares[cid])
		var target_pid := int(peer_by_cid.get(cid, 0))
		if cid == host_cid or target_pid == 1:
			personal = {"xp": share_xp, "practice": practice[cid], "progress": progress.get(cid, 0)}
		elif target_pid > 1 and multiplayer.has_multiplayer_peer():
			_rpc_award_shared_rewards.rpc_id(target_pid, share_xp, practice[cid], progress.get(cid, 0), monster_name)
	return personal


@rpc("authority", "unreliable_ordered")
func _rpc_broadcast_monsters(map_id: String, states: Array) -> void:
	monster_states_received.emit(map_id, states)


@rpc("any_peer", "reliable")
func _rpc_client_attack_intent(monster_index: int, damage: int, is_skill: bool, skill_name: String) -> void:
	if mode != "host":
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if not members.has(sender_id):
		return
	attack_intent_received.emit(sender_id, monster_index, clampi(damage, 1, 99999), is_skill, skill_name)


@rpc("authority", "reliable")
func _rpc_award_shared_rewards(xp_amount: int, practice: int, progress: int, monster_name: String) -> void:
	shared_rewards_awarded.emit(xp_amount, practice, progress, monster_name)


# --- Contract 71 2-Player Trade ---

func start_trade(initiator_cid: String, target_cid: String) -> Dictionary:
	if not _active_trade.is_empty():
		return {"ok": false, "error": "当前已有进行中的交易。"}
	if initiator_cid.is_empty() or target_cid.is_empty() or initiator_cid == target_cid:
		return {"ok": false, "error": "交易双方角色无效。"}
	_active_trade = {
		"trade_id": _next_trade_id,
		"a": initiator_cid,
		"b": target_cid,
		"accepted": false,
		"offers": {initiator_cid: {"items": [], "silver": 0}, target_cid: {"items": [], "silver": 0}},
		"locked": {initiator_cid: false, target_cid: false},
		"confirmed": {initiator_cid: false, target_cid: false},
	}
	_next_trade_id += 1
	trade_updated.emit(_active_trade)
	return {"ok": true, "trade": _active_trade}


func accept_trade(target_cid: String) -> Dictionary:
	if _active_trade.is_empty() or str(_active_trade.get("b", "")) != target_cid:
		return {"ok": false, "error": "没有待接受的交易请求。"}
	_active_trade["accepted"] = true
	trade_updated.emit(_active_trade)
	return {"ok": true}


func set_trade_offer(cid: String, items: Array[Dictionary], silver_amount: int) -> Dictionary:
	if _active_trade.is_empty() or not bool(_active_trade.get("accepted", false)):
		return {"ok": false, "error": "交易尚未建立或未接受。"}
	if not _active_trade["offers"].has(cid):
		return {"ok": false, "error": "非本场交易参与者。"}
	if silver_amount < 0 or items.size() > 8:
		return {"ok": false, "error": "交易物品或银两无效。"}
	_active_trade["offers"][cid] = {"items": items.duplicate(true), "silver": silver_amount}
	_active_trade["locked"][str(_active_trade["a"])] = false
	_active_trade["locked"][str(_active_trade["b"])] = false
	_active_trade["confirmed"][str(_active_trade["a"])] = false
	_active_trade["confirmed"][str(_active_trade["b"])] = false
	trade_updated.emit(_active_trade)
	return {"ok": true}


func lock_trade_offer(cid: String) -> Dictionary:
	if _active_trade.is_empty() or not _active_trade["locked"].has(cid):
		return {"ok": false, "error": "无有效交易。"}
	_active_trade["locked"][cid] = true
	trade_updated.emit(_active_trade)
	return {"ok": true}


func confirm_and_commit_trade(cid: String, pc_a: PlayableCharacter, pc_b: PlayableCharacter) -> Dictionary:
	if _active_trade.is_empty() or not _active_trade["confirmed"].has(cid):
		return {"ok": false, "error": "无有效交易。"}
	var cid_a := str(_active_trade["a"])
	var cid_b := str(_active_trade["b"])
	if not bool(_active_trade["locked"].get(cid_a, false)) or not bool(_active_trade["locked"].get(cid_b, false)):
		return {"ok": false, "error": "需双方锁定后才可确认。"}
	_active_trade["confirmed"][cid] = true
	if not bool(_active_trade["confirmed"].get(cid_a, false)) or not bool(_active_trade["confirmed"].get(cid_b, false)):
		return {"ok": true, "waiting_other": true}
	var off_a: Dictionary = _active_trade["offers"][cid_a]
	var off_b: Dictionary = _active_trade["offers"][cid_b]
	var sil_a := int(off_a["silver"])
	var sil_b := int(off_b["silver"])
	if pc_a.silver < sil_a or pc_b.silver < sil_b:
		return {"ok": false, "error": "银两不足，交易中止。"}
	for entry: Dictionary in off_a["items"]:
		if pc_a.get_item_quantity(str(entry["item_id"])) < int(entry["quantity"]):
			return {"ok": false, "error": "甲方物品不足。"}
	for entry: Dictionary in off_b["items"]:
		if pc_b.get_item_quantity(str(entry["item_id"])) < int(entry["quantity"]):
			return {"ok": false, "error": "乙方物品不足。"}
	pc_a.silver = pc_a.silver - sil_a + sil_b
	pc_b.silver = pc_b.silver - sil_b + sil_a
	for entry: Dictionary in off_a["items"]:
		var iid := str(entry["item_id"])
		var qty := int(entry["quantity"])
		pc_a.remove_item(iid, qty)
		pc_b.add_item(iid, qty)
	for entry: Dictionary in off_b["items"]:
		var iid := str(entry["item_id"])
		var qty := int(entry["quantity"])
		pc_b.remove_item(iid, qty)
		pc_a.add_item(iid, qty)
	_active_trade.clear()
	trade_updated.emit({})
	return {"ok": true, "waiting_other": false}
