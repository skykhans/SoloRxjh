extends "res://scripts/gameplay/lan_session_manager.gd"

const Rules := preload("res://scripts/gameplay/player_trade_rules.gd")
const PROTOCOL := "solo-trade-1"

signal notice(message: String)
signal roster_changed

var pc: PlayableCharacter
var save: Callable
var presence: Callable
var roster := {}
var current := {}
var _peers := {} # character -> registered ENet peer
var _snapshots := {}
var _trades := {} # character -> shared active transaction (host only)
var _last_snapshot := {}
var _next_poll := 0
var _host_id := ""
var _approved := ""
var _me: String
var _seq := 0
var _last_seq := {}


func setup(character: PlayableCharacter, persist: Callable, position_state: Callable) -> void:
	pc = character
	_me = pc.identity.character_id
	save = persist
	presence = position_state
	member_left.connect(_disconnected)
	member_joined.connect(_registered)


func busy() -> bool:
	return not current.is_empty() or not pc.player_trade.pending.is_empty()


func _snapshot() -> Dictionary:
	var info: Dictionary = presence.call()
	info.wallet = Rules.wallet(pc)
	info.pending = pc.player_trade.pending.get("id", "")
	info.pending_digest = pc.player_trade.pending.get("digest", "")
	return info


func host_room(p_room_name: String, p_port: int = DEFAULT_PORT, p_password: String = "", p_rules_hash: String = "", p_allow_cust: bool = true, bind_network: bool = true) -> Dictionary:
	var pending: Dictionary = pc.player_trade.pending
	if not pending.is_empty() and pending.host != _me:
		return {"ok": false, "error": "请重新加入原房主的房间，完成上次交易。"}
	var result := super.host_room(p_room_name, p_port, p_password, p_rules_hash, p_allow_cust, bind_network)
	if not result.ok:
		return result
	_host_id = _me
	for rec: Dictionary in pc.player_trade.journal.values():
		if rec.decision == "":
			rec.decision = "abort"
			if not _persist():
				rec.decision = ""
				leave_room()
				return {"ok": false, "error": "未能保存上次交易的取消结果，请检查存档。"}
	return result


func join_room(host_ip: String, p_port: int = DEFAULT_PORT, p_password: String = "") -> Dictionary:
	if pc.player_trade.pending.get("host") == _me:
		return {"ok": false, "error": "请以原房主身份重新建房，恢复上次交易。"}
	return super.join_room(host_ip, p_port, p_password)


func _registered(member: Dictionary) -> void:
	if mode == "host" and member.peer_id == 1:
		_register(1, PROTOCOL, _snapshot())


func _on_connected_to_server() -> void:
	super._on_connected_to_server()
	if mode == "client":
		_hello.rpc_id(1, PROTOCOL, _snapshot())


@rpc("any_peer", "call_remote", "reliable")
func _hello(protocol: String, snapshot: Dictionary) -> void:
	if mode == "host":
		_register(multiplayer.get_remote_sender_id(), protocol, snapshot)


func _register(pid: int, protocol: String, snapshot: Dictionary) -> void:
	if not members.has(pid) or _peers.values().has(pid):
		return
	var cid: String = members[pid].character_id
	var reason := ""
	if protocol != PROTOCOL or not _valid_snapshot(snapshot) or cid.length() > 128:
		reason = "交易版本或角色信息不匹配。"
	elif snapshot.pending != "":
		var rec: Dictionary = pc.player_trade.journal.get(snapshot.pending, {})
		if rec.is_empty() or cid not in rec.plan.ids or rec.plan.host != _me or rec.digest != snapshot.get("pending_digest") or cid in rec.acks:
			reason = "交易记录不匹配，请使用原档案重新连接原房主。"
	if not reason.is_empty():
		_send(pid, "reject", {"message": reason})
		return
	_peers[cid] = pid
	_snapshots[cid] = snapshot
	_broadcast_roster()
	for rec: Dictionary in pc.player_trade.journal.values():
		if cid in rec.plan.ids and cid not in rec.acks and rec.decision != "":
			_send(pid, "decision", rec)


func _valid_snapshot(s: Dictionary) -> bool:
	return s.get("position") is Vector3 and s.position.is_finite() and s.get("map") is String and s.get("idle") is bool and s.get("wallet") is Dictionary and s.get("pending") is String


func _broadcast_roster() -> void:
	var list := {}
	for cid: String in _peers:
		list[cid] = members[_peers[cid]].name
	for pid: int in _peers.values():
		_send(pid, "roster", {"players": list, "host": _me})


func _disconnected(pid: int) -> void:
	if mode != "host" or not members.has(pid):
		return
	var cid: String = members[pid].character_id
	_peers.erase(cid)
	_snapshots.erase(cid)
	_last_seq.erase(pid)
	if _trades.has(cid):
		_abort(_trades[cid], "对方离线，交易已取消。")
	_broadcast_roster()


func leave_room() -> void:
	if mode == "host":
		for t: Dictionary in _trades.values():
			if _trades.has(t.plan.ids[0]):
				_abort(t, "房间已关闭。")
	_host_id = ""
	_approved = ""
	_peers.clear()
	_snapshots.clear()
	_last_snapshot.clear()
	_last_seq.clear()
	_trades.clear()
	current = {}
	roster = {}
	super.leave_room()
	roster_changed.emit()


func _exit_tree() -> void:
	if mode != "offline":
		leave_room()


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if _host_id.is_empty() or now < _next_poll:
		return
	_next_poll = now + 200
	var snapshot := _snapshot()
	if snapshot != _last_snapshot:
		_last_snapshot = snapshot
		_request("sync", snapshot)
	if mode == "host":
		for cid: String in _trades.keys():
			if not _trades.has(cid):
				continue
			var t: Dictionary = _trades[cid]
			if now >= t.deadline:
				_abort(t, "交易超时，已取消。")
			elif not _eligible(t.plan):
				_abort(t, "距离、战斗状态或钱物已改变，交易取消。")


func action(kind: String, data: Dictionary = {}) -> void:
	if _host_id.is_empty():
		notice.emit("请先加入局域网房间。")
		return
	if kind == "confirm":
		if current.is_empty() or not Rules.check_plan(current.plan) or current.plan.before[_me] != Rules.wallet(pc):
			notice.emit("交易预览已失效。")
			return
		_approved = Rules.digest(current.plan)
	_request(kind, data)


func _request(kind: String, data: Dictionary) -> void:
	_seq += 1
	var msg := {"op": kind, "data": data, "seq": _seq, "id": current.get("plan", {}).get("id", ""),
		"revision": current.get("revision", 0), "digest": _approved}
	if mode == "host":
		_dispatch(1, msg)
	elif mode == "client":
		_command.rpc_id(1, msg)


@rpc("any_peer", "call_remote", "reliable")
func _command(msg: Dictionary) -> void:
	if mode == "host":
		_dispatch(multiplayer.get_remote_sender_id(), msg)


func _send(pid: int, kind: String, data: Dictionary) -> void:
	if pid == 1:
		_deliver(kind, data.duplicate(true))
	elif pid in multiplayer.get_peers():
		_deliver.rpc_id(pid, kind, data)


@rpc("authority", "call_remote", "reliable")
func _deliver(kind: String, data: Dictionary) -> void:
	match kind:
		"reject":
			leave_room()
			notice.emit(data.message)
		"error":
			notice.emit(data.message)
		"roster":
			_host_id = data.host
			roster = data.players
			roster_changed.emit()
		"state":
			current = data
			if current.state not in ["reviewing", "preparing"]:
				_approved = ""
			trade_updated.emit(current)
		"cancel":
			if current.get("plan", {}).get("id") == data.id:
				_finish(data.message)
		"prepare":
			_prepare_local(data)
		"decision":
			_apply_decision(data)


func _finish(message: String) -> void:
	current = {}
	_approved = ""
	trade_updated.emit(current)
	notice.emit(message)


func _dispatch(pid: int, msg: Dictionary) -> void:
	if pid not in _peers.values() or not msg.get("seq") is int or msg.seq <= _last_seq.get(pid, 0) or not msg.get("data") is Dictionary:
		return
	_last_seq[pid] = msg.seq
	var cid: String = members[pid].character_id
	var data: Dictionary = msg.data
	match msg.get("op"):
		"sync":
			if _valid_snapshot(data):
				_snapshots[cid] = data
			return
		"ack":
			var rec: Dictionary = pc.player_trade.journal.get(data.get("id"), {})
			if not rec.is_empty() and cid in rec.plan.ids and cid not in rec.acks and rec.decision != "" and rec.digest == data.get("digest") and rec.decision == data.get("decision"):
				rec.acks.append(cid)
				if not _persist():
					rec.acks.erase(cid)
			return
		"invite":
			if data.get("target") is String:
				_invite(cid, data.target)
			return
	var t: Dictionary = _trades.get(cid, {})
	if t.is_empty() or msg.get("id") != t.plan.id:
		return
	if msg.op == "cancel" or Time.get_ticks_msec() >= t.deadline or not _eligible(t.plan):
		_abort(t, "交易已取消，钱物未变动。")
		return
	if msg.get("revision") != t.revision:
		_send(pid, "state", t)
		_send(pid, "error", {"message": "交易信息已更新，请重新核对。"})
		return
	var plan: Dictionary = t.plan
	match msg.op:
		"accept" when t.state == "invited" and cid == plan.ids[1]:
			t.state = "editing"
		"offer" when t.state == "editing" and t.locked.is_empty():
			if not Rules.valid_offer(data, plan.before[cid]):
				_send(pid, "error", {"message": "请检查材料数量、条目上限和随身银两。"})
				return
			if plan.offers[cid] == data:
				return
			plan.offers[cid] = data.duplicate(true)
			plan.offer_revision += 1
		"lock" when t.state == "editing" and cid not in t.locked:
			for i in 2:
				var side: String = plan.ids[i]
				plan.after[side] = Rules.project(plan.before[side], plan.offers[side], plan.offers[plan.ids[1-i]])
			if not Rules.check_plan(plan):
				_send(pid, "error", {"message": "双方报价不能都为空，成交后银两、材料堆和背包不能超限。"})
				return
			t.locked.append(cid)
			if t.locked.size() == 2:
				t.state = "reviewing"
		"unlock" when t.state in ["editing", "reviewing"] and not t.locked.is_empty():
			t.locked.clear()
			t.confirmed.clear()
			plan.after.clear()
			t.state = "editing"
		"confirm" when t.state == "reviewing" and cid not in t.confirmed:
			if msg.get("digest") != Rules.digest(plan):
				return
			t.confirmed.append(cid)
			if t.confirmed.size() == 2:
				_begin_prepare(t)
				return
		"prepared" when t.state == "preparing":
			var rec: Dictionary = pc.player_trade.journal[plan.id]
			if msg.get("digest") != rec.digest or cid in rec.prepared:
				return
			rec.prepared.append(cid)
			if rec.prepared.size() == 2:
				_decide(t, "commit")
			elif not _persist():
				_abort(t, "保存准备记录失败。")
			return
		_:
			_send(pid, "error", {"message": "当前交易阶段不允许此操作。"})
			return
	_publish(t, 120000)


func _eligible(plan: Dictionary) -> bool:
	for cid: String in plan.ids:
		if not _peers.has(cid):
			return false
		var s: Dictionary = _snapshots[cid]
		if not s.idle or s.map != plan.map or s.pending not in ["", plan.id] or s.wallet != plan.before[cid] or not Rules.valid_wallet(s.wallet):
			return false
	return plan.map in Rules.PUBLIC_MAPS and _snapshots[plan.ids[0]].position.distance_to(_snapshots[plan.ids[1]].position) <= 3.0


func _invite(a: String, b: String) -> void:
	var pid: int = _peers[a]
	if a == b or not _peers.has(b) or _trades.has(a) or _trades.has(b):
		_send(pid, "error", {"message": "对方离线或已有交易进行中。"})
		return
	for rec: Dictionary in pc.player_trade.journal.values():
		if rec.acks.size() < 2 and (a in rec.plan.ids or b in rec.plan.ids):
			_send(pid, "error", {"message": "上次交易尚未完成保存，请双方重连原房间。"})
			return
	var plan := {"id": "%s/%d" % [_me, pc.player_trade.next_id + 1], "host": _me, "ids": [a, b],
		"map": _snapshots[a].map, "before": {}, "offers": {}, "after": {}, "offer_revision": 0}
	for cid: String in plan.ids:
		plan.before[cid] = _snapshots[cid].wallet.duplicate(true)
		plan.offers[cid] = {"items": {}, "silver": 0}
	if not _eligible(plan):
		_send(pid, "error", {"message": "请双方在同一公共地图脱战并靠近至 3 米内，检查背包及待决交易。"})
		return
	pc.player_trade.next_id += 1
	if not _persist():
		_send(pid, "error", {"message": "房主无法保存交易编号。"})
		return
	var t := {"plan": plan, "state": "invited", "revision": 0, "locked": [], "confirmed": []}
	_trades[a] = t
	_trades[b] = t
	_publish(t, 30000)


func _publish(t: Dictionary, duration: int) -> void:
	t.revision += 1
	t.deadline = Time.get_ticks_msec() + duration
	for cid: String in t.plan.ids:
		_send(_peers[cid], "state", t)


func _begin_prepare(t: Dictionary) -> void:
	var plan: Dictionary = t.plan
	pc.player_trade.journal[plan.id] = {"plan": plan.duplicate(true), "digest": Rules.digest(plan),
		"decision": "", "prepared": [], "acks": []}
	if not _persist():
		pc.player_trade.journal.erase(plan.id)
		_abort(t, "房主保存交易计划失败。")
		return
	t.state = "preparing"
	_publish(t, 30000)
	for cid: String in plan.ids:
		if _trades.has(cid):
			_send(_peers[cid], "prepare", plan)


func _prepare_local(plan: Dictionary) -> void:
	var s := _snapshot()
	if current.get("state") != "preparing" or _approved.is_empty() or _approved != Rules.digest(plan) or plan.host != _host_id or not s.idle or s.map != plan.map or s.wallet != plan.before[_me] or not pc.player_trade.pending.is_empty():
		_request("cancel", {})
		return
	pc.player_trade.pending = {"id": plan.id, "host": plan.host, "digest": _approved}
	if not _persist():
		_request("cancel", {})
		return
	_request("prepared", {})


func _abort(t: Dictionary, message: String) -> void:
	if t.state == "preparing":
		_decide(t, "abort")
		return
	for cid: String in t.plan.ids:
		_trades.erase(cid)
		if _peers.has(cid):
			_send(_peers[cid], "cancel", {"id": t.plan.id, "message": message})


func _decide(t: Dictionary, decision: String) -> void:
	var rec: Dictionary = pc.player_trade.journal[t.plan.id]
	if rec.decision != "":
		return
	if decision == "commit" and (not _eligible(t.plan) or rec.prepared.size() != 2 or rec.digest != Rules.digest(t.plan) or Time.get_ticks_msec() >= t.deadline):
		decision = "abort"
	rec.decision = decision
	if not _persist():
		rec.decision = ""
		# No decision may be published after an uncertain write. Reopen the host save.
		for cid: String in t.plan.ids:
			_trades.erase(cid)
			if _peers.has(cid):
				_send(_peers[cid], "error", {"message": "决定保存失败，请重新载入房主档案并重连。"})
		return
	for cid: String in t.plan.ids:
		_trades.erase(cid)
		if _peers.has(cid):
			_send(_peers[cid], "decision", rec)


func _apply_decision(rec: Dictionary) -> void:
	var plan: Dictionary = rec.plan
	if plan.host != _host_id or _me not in plan.ids or Rules.digest(plan) != rec.digest or rec.decision not in ["commit", "abort"]:
		return
	var receipt := {"id": plan.id, "digest": rec.digest, "decision": rec.decision}
	var book := pc.player_trade
	if book.receipts.has(plan.id):
		if book.receipts[plan.id] == receipt:
			_request("ack", receipt)
		return
	var waiting: bool = book.pending.get("id") == plan.id
	if waiting and (book.pending.host != plan.host or book.pending.digest != rec.digest):
		return
	if rec.decision == "commit" and (not waiting or not Rules.check_plan(plan) or Rules.wallet(pc) != plan.before[_me]):
		notice.emit("原始交易数据不一致，无法应用成交结果。")
		return
	var old_inventory := pc.inventory.duplicate(true)
	var old_silver := pc.silver
	var old_pending: Dictionary = book.pending
	if rec.decision == "commit":
		Rules.apply_result(pc, plan)
	if waiting:
		book.pending = {}
	book.receipts[plan.id] = receipt
	if not _persist():
		pc.inventory = old_inventory
		pc.silver = old_silver
		book.pending = old_pending
		book.receipts.erase(plan.id)
		notice.emit("结算未保存，请修复存档后重连原房主。")
		return
	_request("ack", receipt)
	if waiting or current.get("plan", {}).get("id") == plan.id:
		_finish("交易完成，钱物已保存。" if rec.decision == "commit" else "交易已取消，钱物未变动。")


func _persist() -> bool:
	var result: Dictionary = save.call()
	if not result.get("ok", false):
		notice.emit(result.get("error", "交易需要可保存的角色档案。"))
		return false
	return true
