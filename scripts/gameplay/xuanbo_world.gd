extends Node3D

signal exit_requested
signal settings_requested

# docs/reference/地图NPC与怪物.md 的首领名称和等级。
const REGION_BOSSES := {
	"huxia_valley": {"name": "真魔剑郎", "level": 130},
	"yanfei_city": {"name": "飞刀血魔", "level": 150},
	"jianhuang_sanctuary": {"name": "魔灵鬼魔", "level": 160},
	"anmi_village": {"name": "东陵七结 九阳厚", "level": 170},
}

const PORTRAIT := preload("res://scripts/character_portrait.gd")
const CONFIG_LOADER := preload("res://scripts/config_loader.gd")
const CAO_BIN_MODEL_PATH := "res://assets/models/characters/cao_bin.glb"
const BOAR_MODEL_PATH := "res://assets/models/characters/boar.glb"
const BAMBOO_BEAST_MODEL_PATH := "res://assets/models/characters/bamboo_beast.glb"
const WOLF_MODEL_PATH := "res://assets/models/characters/mountain_wolf.glb"
const BAMBOO_MODEL_PATH := "res://assets/models/characters/linglong_bamboo.glb"
const LANDSCAPE := preload("res://scripts/gameplay/mountain_landscape.gd")
const GROUND_SHADER_PATH := "res://assets/shaders/training_yard_ground.gdshader"
const FONT_PATH := "res://assets/fonts/NotoSansCJKsc-Regular.otf"
const FANG_CHEN_VISUAL_STYLE := preload("res://scripts/fang_chen_visual_style.gd")
const WORLD_UI_SCRIPT := preload("res://scripts/gameplay/xuanbo_world_ui.gd")

const MAP_LIMIT := 36.0
const SAFE_ZONE_Z := 2.0
const ATTACK_RANGE := 2.5
const ATTACK_COOLDOWN := 0.55
const DODGE_DURATION := 0.24

var _profile_id: String = ""
var _profile_name: String = ""
var _profile_revision: int = 1
var _repository: RefCounted
var _pc: PlayableCharacter

var _ui: XuanboWorldUI
var _player: CharacterBody3D
var _player_visual: Node3D
var _player_animation: AnimationPlayer
var _player_anim_name: StringName = &""
var _weapon_edge_material: StandardMaterial3D
var _weapon_blade_material: StandardMaterial3D
var _weapon_mesh: MeshInstance3D
var _weapon_glow_tween: Tween
var _target_ring: MeshInstance3D
var _camera: Camera3D
var _camera_yaw: float = 0.0
var _camera_pitch: float = 0.18
var camera_distance: float = 7.0:
	set(value):
		camera_distance = clampf(value, 3.0, 12.0)
var _orbiting: bool = false
var _move_destination: Vector3 = Vector3.ZERO
var _has_move_destination: bool = false

var _attack_cd: float = 0.0
var _skill_cooldowns: Dictionary:
	get:
		return _pc.skill_cooldowns
const BOW_ATTACK := {"range": 18.0, "projectile_speed_mm_per_second": 16000, "projectile_radius_mm": 100,
	"windup_steps": 18, "hit_offsets_in_active_steps": [0], "recovery_steps": 23, "handler": "normal_bow"}
enum DamageKind { DIRECT, SECONDARY_ARROW, BLEED }
const CombatRules := preload("res://scripts/gameplay/combat_rules.gd")
var _combat := CombatRules.new()
var _cast := {}
var _projectiles: Array[Dictionary] = []
var _action_anim_timer: float = 0.0
var _dodge_timer: float = 0.0
var _dodge_dir: Vector3 = Vector3.ZERO
var _safe_regen_timer: float = 0.0
var _hud_refresh_timer: float = 0.0
var _hud_dirty: bool = true
var _cached_font: Font

var _npcs: Array[Dictionary] = []
var _monsters: Array[Dictionary] = []
var _loot_drops: Array[Dictionary] = []
var _gather_nodes: Array[Dictionary] = []
var _portals: Array[Dictionary] = []
var _trial_timer: float = 0.0
var _trial_kills: int = 0
var _pet_node: Node3D
var _pet_assist_cd: float = 0.0
var _map_content_root: Node3D
var _current_map_id: String = "xuanbo_world"
var _official_map_names: Dictionary = {}
const TradeSession := preload("res://scripts/gameplay/player_trade_session.gd")
var _lan_manager: TradeSession
var _lan_sync_timer: float = 0.0
var _remote_player_nodes: Dictionary = {}
var _selected_monster_index: int = -1
var _audio_players: Dictionary = {}
var _bgm_player: AudioStreamPlayer
var _bgm_zone: String = ""
var _bgm_streams: Dictionary = {}


func setup_session(
	profile_id: String,
	profile_name: String,
	revision: int,
	character_record: Dictionary,
	repository: RefCounted,
	initial_camera_distance: float = 7.0
) -> void:
	_profile_id = profile_id
	_profile_name = profile_name
	_profile_revision = revision
	_repository = repository
	camera_distance = initial_camera_distance
	var parsed := PlayableCharacter.from_profile_record(character_record)
	if parsed.get("ok", false):
		_pc = parsed["character"]
	else:
		push_error("无法载入角色数据：%s" % parsed.get("error", "unknown"))


func _ready() -> void:
	if _pc == null:
		var fallback := PlayableCharacter.create_new({
			"character_id": "character:" + "0".repeat(64),
			"name": "清风",
			"class_id": "sword",
			"appearance": {
				"body_type": "male",
				"skin_tone_id": "ivory",
				"hairstyle_id": "high_knot",
				"outfit_palette_id": "indigo",
			},
			"created_at_utc": "2026-12-14T00:00:00Z",
		})
		_pc = fallback["character"]

	_cached_font = load(FONT_PATH) as Font
	var map_names_res: Dictionary = CONFIG_LOADER.read_object("res://assets/config/map_names.json")
	if map_names_res.get("ok", false):
		_official_map_names = map_names_res["data"]
	var saved_map: String = str(_pc.location.get("map_id", "xuanbo_world"))
	var known_maps := ["xuanbo_world", "qianzhu_ridge", "boss_sanctum", "liuzheng_pass"]
	_current_map_id = saved_map if (saved_map in known_maps or _official_map_names.has(saved_map)) else "xuanbo_world"
	_build_environment()
	_build_player()
	_build_target_ring()
	_build_spirit_pet()
	_map_content_root = Node3D.new()
	_map_content_root.name = "MapContent"
	add_child(_map_content_root)
	_load_map_contents(_current_map_id)
	_build_audio()
	_build_ui()
	_restore_player_location()
	_sync_weapon_visual()
	_sync_spirit_pet_visual()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_update_camera()
	_refresh_hud()
	if _lan_manager.busy():
		_ui.open_panel("lan", _pc)
	_ui.add_log("欢迎来到%s，%s！" % [
		_map_display_name(_current_map_id),
		_pc.identity.get("name", "少侠"),
	])


func _physics_process(delta: float) -> void:
	_attack_cd = maxf(0.0, _attack_cd - delta)
	for id: String in _skill_cooldowns.keys():
		_skill_cooldowns[id] -= delta
		if _skill_cooldowns[id] < 0.000001:
			_skill_cooldowns.erase(id)
	_tick_ascension_effects()
	if _pc.identity.class_id == "mei_liuzhen":
		_pc.tick_barrier()
	if not _cast.is_empty() or not _projectiles.is_empty():
		_tick_martial()
	_pet_assist_cd = maxf(0.0, _pet_assist_cd - delta)
	_action_anim_timer = maxf(0.0, _action_anim_timer - delta)

	if not _lan_manager.busy() and Input.is_action_just_pressed("dodge") and not _ui.is_panel_open() and not _ui.is_chat_focused():
		_begin_dodge()
	if _dodge_timer > 0.0:
		_dodge_timer = maxf(0.0, _dodge_timer - delta)

	var direction := _compute_move_direction()
	if _dodge_timer > 0.0:
		_player.velocity.x = _dodge_dir.x * 13.5
		_player.velocity.z = _dodge_dir.z * 13.5
	elif direction.length_squared() > 0.0:
		direction = direction.normalized()
		var base_speed := 7.2 if Input.is_action_pressed("run") else 4.6
		var ride_bonus := 2.2 if bool(_pc.spirit_pet.get("unlocked", false)) and bool(_pc.spirit_pet.get("active", false)) and bool(_pc.spirit_pet.get("riding", false)) else 0.0
		var speed := base_speed + ride_bonus
		_player.velocity.x = direction.x * speed
		_player.velocity.z = direction.z * speed
		_face_direction(direction)
	else:
		_player.velocity.x = move_toward(_player.velocity.x, 0.0, 22.0 * delta)
		_player.velocity.z = move_toward(_player.velocity.z, 0.0, 22.0 * delta)

	_player.velocity.y = 0.0 if _player.is_on_floor() else (_player.velocity.y - 9.8 * delta)
	_player.move_and_slide()
	_player.global_position.x = clampf(_player.global_position.x, -MAP_LIMIT, MAP_LIMIT)
	_player.global_position.z = clampf(_player.global_position.z, -MAP_LIMIT, MAP_LIMIT)
	_update_player_animation(direction.length_squared() > 0.0)
	_update_monsters(delta)
	_update_gather_nodes(delta)
	_update_training_trial(delta)
	_update_spirit_pet_follow(delta)
	_update_safe_zone_regen(delta)
	if _player.velocity.length_squared() > 0.001:
		_sync_pc_location()
		_hud_dirty = true
	if _lan_manager != null and _lan_manager.mode != "offline":
		_lan_sync_timer += delta
		if _lan_sync_timer >= 0.07:
			_lan_sync_timer = 0.0
			_lan_manager.sync_local_state(_current_map_id, _player.global_position, _player_visual.rotation.y, _pc.level, _pc.rank)
			if _lan_manager.mode == "host":
				_lan_manager.sync_monster_states(_current_map_id, _serialize_monster_states())


func _process(delta: float) -> void:
	_update_camera()
	_hud_refresh_timer += delta
	if _hud_dirty or _hud_refresh_timer >= 0.1:
		_hud_refresh_timer = 0.0
		_hud_dirty = false
		_refresh_hud()
	_update_target_ring()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_orbiting = false


func _unhandled_input(event: InputEvent) -> void:
	if _ui.is_chat_focused():
		if event.is_action_pressed("close_or_pause"):
			_ui.get_node_or_null("UIRoot")
			var focus_owner := get_viewport().gui_get_focus_owner()
			if focus_owner != null:
				focus_owner.release_focus()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("open_chat") and not _ui.is_panel_open():
		_ui.focus_chat()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("close_or_pause") and _ui.is_panel_open():
		_ui.close_panel()
		get_viewport().set_input_as_handled()
		return
	if _lan_manager.busy():
		return
	if event.is_action_pressed("open_character"):
		_ui.open_panel("character", _pc)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("open_inventory"):
		_ui.open_panel("inventory", _pc)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("open_skills"):
		_ui.open_panel("skills", _pc)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("open_quests"):
		_ui.open_panel("quests", _pc)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("open_map"):
		_ui.open_panel("map", _pc)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("open_sect"):
		_ui.open_panel("sect", _pc)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F8:
		_ui.open_panel("config_center", _pc)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("use_return_scroll"):
		_return_to_town()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("use_life_potion"):
		_on_use_item("consumable_hp_small")
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("use_mana_potion"):
		_on_use_item("consumable_mana_ginseng")
		get_viewport().set_input_as_handled()
		return
	if _ui.is_panel_open():
		return
	if event.is_action_pressed("normal_attack"):
		_perform_normal_attack()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("skill_1"):
		_perform_skill(_pc.skill)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("skill_2"):
		_perform_skill(_pc.skill_2)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("skill_3"):
		_perform_skill(_pc.skill_3)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("skill_4"):
		_perform_skill(_pc.skill_4)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("interact") or event.is_action_pressed("pickup"):
		_perform_interact()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("target_cycle"):
		_cycle_target()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		_handle_mouse_button(event)
	elif event is InputEventMouseMotion and _orbiting:
		var mm: InputEventMouseMotion = event
		_camera_yaw -= mm.relative.x * 0.005
		_camera_pitch = clampf(_camera_pitch + mm.relative.y * 0.003, 0.1, 0.72)


func save_before_exit() -> Dictionary:
	return _save_progress(false)


func _save_progress(show_feedback: bool = true) -> Dictionary:
	_sync_pc_location()
	if _repository == null or _profile_id.is_empty():
		if show_feedback:
			_ui.show_toast("当前为临时会话，未绑定档案。")
		return {"ok": false}
	var res: Dictionary = _repository.save_playable_character(
		_profile_id,
		_profile_revision,
		_pc.to_profile_record()
	)
	if res.get("ok", false):
		_profile_revision = int(res["profile"]["revision"])
		if show_feedback:
			_play_sfx("ui_confirm")
			_ui.show_toast("进度已保存（修订 %d）" % _profile_revision)
			_ui.add_log("档案已保存。")
	else:
		if show_feedback:
			_ui.show_toast("保存失败：%s" % res.get("error", "unknown"))
	return res


func _sync_pc_location() -> void:
	if _pc == null or _player == null:
		return
	_pc.location = {
		"map_id": _current_map_id,
		"position": [
			snappedf(_player.global_position.x, 0.01),
			snappedf(_player.global_position.y, 0.01),
			snappedf(_player.global_position.z, 0.01),
		],
		"yaw": snappedf(_player_visual.rotation.y if _player_visual != null else 0.0, 0.01),
	}


func _restore_player_location() -> void:
	var pos: Array = _pc.location.get("position", [0.0, 0.0, 12.0])
	if pos.size() == 3:
		_player.global_position = Vector3(float(pos[0]), float(pos[1]), float(pos[2]))
	if _player_visual != null:
		_player_visual.rotation.y = float(_pc.location.get("yaw", 0.0))


func _compute_move_direction() -> Vector3:
	if not _cast.is_empty() or _lan_manager.busy() or _ui.is_panel_open() or _ui.is_chat_focused():
		return Vector3.ZERO
	var movement := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if movement.length_squared() > 0.0:
		_has_move_destination = false
		return Basis(Vector3.UP, _camera_yaw) * Vector3(movement.x, 0.0, movement.y)
	if _has_move_destination:
		var delta_vec := _move_destination - _player.global_position
		delta_vec.y = 0.0
		if delta_vec.length() < 0.25:
			_has_move_destination = false
			return Vector3.ZERO
		return delta_vec.normalized()
	return Vector3.ZERO


func _handle_mouse_button(event: InputEventMouseButton) -> void:
	if event.button_index == MOUSE_BUTTON_RIGHT:
		_orbiting = event.pressed
		return
	if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
		camera_distance -= 0.6
		return
	if event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
		camera_distance += 0.6
		return
	if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_click_world(event.position)


func _click_world(screen_pos: Vector2) -> void:
	if _camera == null:
		return
	var origin := _camera.project_ray_origin(screen_pos)
	var ray_dir := _camera.project_ray_normal(screen_pos)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + ray_dir * 120.0)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	var collider: Object = hit.get("collider")
	for idx: int in range(_monsters.size()):
		if _monsters[idx]["body"] == collider and _monsters[idx]["hp"] > 0:
			_selected_monster_index = idx
			_has_move_destination = false
			var dist := _player.global_position.distance_to(_monsters[idx]["body"].global_position)
			if dist <= ATTACK_RANGE:
				_perform_normal_attack()
			else:
				_move_destination = _monsters[idx]["body"].global_position
				_has_move_destination = true
			return
	for npc: Dictionary in _npcs:
		if npc["body"] == collider:
			_selected_monster_index = -1
			var dist := _player.global_position.distance_to(npc["body"].global_position)
			if dist <= 3.5:
				_ui.open_panel(npc["panel_id"], _pc)
			else:
				_move_destination = npc["body"].global_position
				_has_move_destination = true
			return
	_move_destination = Vector3(
		clampf(hit["position"].x, -MAP_LIMIT, MAP_LIMIT),
		0.0,
		clampf(hit["position"].z, -MAP_LIMIT, MAP_LIMIT)
	)
	_has_move_destination = true


func _perform_normal_attack() -> void:
	if _attack_cd > 0.0 or not _cast.is_empty():
		return
	var cid: String = str(_pc.identity.get("class_id", "sword"))
	var atk_range: float = BOW_ATTACK.range if cid == "archer" else (5.0 if cid in ["musician", "mei_liuzhen", "dongling_shennv"] else ATTACK_RANGE)
	var grades := _pc.active_qigong()
	atk_range += (grades.get("bow_effective_range", 0) + grades.get("mei_range_and_base_attack", 0)) / 10.0
	var effect := _pc.active_ascension_effect()
	if not effect.is_empty() and _selected_monster_index >= 0:
		var selected := _monsters[_selected_monster_index]
		if selected.hp <= 0 or _player.global_position.distance_to(selected.body.global_position) > atk_range:
			_ui.show_toast("所选目标已失效或超出范围。")
			return
	var target_idx := _resolve_attack_target(atk_range)
	var secondary := -1
	if target_idx >= 0:
		if not _clear_path(_player.global_position, _monsters[target_idx].body.global_position):
			_ui.show_toast("目标被遮挡。")
			return
		if effect.has("secondary_attack_multiplier_bp"):
			secondary = _secondary_bow_target(target_idx, atk_range)
		if secondary >= 0 or effect.has("normal_flat_power"):
			if _pc.mp < effect.normal_extra_mana:
				_ui.show_toast("强化普攻还需 %d 点内力。" % effect.normal_extra_mana)
				return
			_pc.mp -= effect.normal_extra_mana
	_attack_cd = ATTACK_COOLDOWN
	_action_anim_timer = 0.35
	_play_sfx("swing")
	_play_action_animation(&"Attack", &"Skill")
	if target_idx == -1:
		_ui.show_toast("附近没有可攻击的野怪。")
		return
	var eff := _pc.effective_stats()
	if cid == "archer":
		var arrows := [_bow_shot(target_idx, eff, false, atk_range, 10000)]
		if secondary >= 0:
			arrows.append(_bow_shot(secondary, eff, true, atk_range, effect.secondary_attack_multiplier_bp))
		var steps: int = BOW_ATTACK.windup_steps + 1 + BOW_ATTACK.recovery_steps
		_cast = {"action": BOW_ATTACK, "arrows": arrows, "tick": 0, "steps": steps}
		_attack_cd = steps / 60.0
		_action_anim_timer = _attack_cd
		_face_direction(arrows[0].direction)
		return
	if _player_hit(target_idx, eff.accuracy, "普攻"):
		var hit := _combat.strike(eff, effect.get("normal_flat_power", 0), 10000)
		_apply_damage_to_monster(target_idx, hit.damage, false, "", hit.critical)


func _player_hit(idx: int, accuracy: int, label: String) -> bool:
	var target := _monsters[idx]
	if _pc.hp <= 0 or target.hp <= 0 or _player.global_position.z >= SAFE_ZONE_Z or target.body.global_position.z >= SAFE_ZONE_Z:
		return false
	if _combat.hits(accuracy, target.evasion):
		return true
	_ui.add_log("%s未命中 %s。" % [label, target.name])
	return false


func _secondary_bow_target(primary: int, reach: float) -> int:
	var center: Vector3 = _monsters[primary].body.global_position
	var nearest := -1
	var distance := INF
	for i in _monsters.size():
		if i == primary or _monsters[i].hp <= 0:
			continue
		var pos: Vector3 = _monsters[i].body.global_position
		var d := pos.distance_squared_to(center)
		if d <= 9.0 and d < distance and pos.distance_to(_player.global_position) <= reach and _clear_path(_player.global_position, pos):
			nearest = i
			distance = d
	return nearest


func _bow_shot(target: int, stats: Dictionary, secondary: bool, reach: float, multiplier_bp: int) -> Dictionary:
	var origin := _player.global_position
	return {"action": BOW_ATTACK, "origin": origin, "distance": 0.0, "range": reach,
		"direction": origin.direction_to(_monsters[target].body.global_position), "primary": target,
		"stats": stats, "multiplier_bp": multiplier_bp, "secondary": secondary}


func _skill_cooldown(sk: Dictionary) -> float:
	return _skill_cooldowns.get(sk.get("cooldown_key", sk.get("id", "")), 0.0)


func _perform_skill(sk: Dictionary) -> void:
	if not _cast.is_empty():
		return
	if sk.is_empty():
		_ui.show_toast("该快捷栏尚未解锁，请先完成晋级。")
		return
	if _pc.ascension_buff.get("id") == sk.id and sk.has("effect") and sk.effect.has("normal_extra_mana"):
		if _attack_cd <= 0 and _dodge_timer <= 0 and _action_anim_timer <= 0:
			_pc.ascension_buff = {}
			_ui.show_toast("已关闭" + sk.name)
		return
	var remaining := _skill_cooldown(sk)
	if remaining > 0.0:
		_ui.show_toast("%s冷却中（剩余 %.1f 秒）。" % [sk.name, remaining])
		return
	sk = _pc.martial_with_qigong(sk)
	if _pc.mp < sk.mp_cost:
		_ui.show_toast("内力不足（需要 %d 点）。" % sk.mp_cost)
		return
	if sk.has("phase"):
		_start_martial(sk)
		return
	var target_idx := _resolve_attack_target(sk.range)
	if target_idx == -1 or not _clear_path(_player.global_position, _monsters[target_idx].body.global_position):
		_ui.show_toast("施展距离内没有目标野怪。")
		return
	_pc.mp -= sk.mp_cost
	_skill_cooldowns[sk.id] = sk.cooldown
	var tier := mini(sk.required_rank, 3)
	_attack_cd = maxf(_attack_cd, [0.4, 0.5, 0.55, 0.6][tier])
	_action_anim_timer = [0.5, 0.55, 0.6, 0.65][tier]
	_play_sfx("windup")
	_play_action_animation(&"Skill", &"Attack")
	var center: Vector3 = _monsters[target_idx]["body"].global_position
	_spawn_sword_aura(center, tier + 1)
	var eff := _pc.effective_stats()
	var heal_amt := int(sk.get("heal_hp", 0))
	if heal_amt > 0:
		if tier < 2:
			heal_amt += _pc.qigong_heal_bonus()
		_pc.hp = mini(eff.max_hp, _pc.hp + heal_amt)
		_play_sfx("heal")
	elif tier == 0 and _pc.identity.class_id == "musician":
		_pc.mp = mini(eff.max_mp, _pc.mp + 15)
	var multiplier_bp := roundi(sk.damage_multiplier * 10000)
	if tier < 2:
		sk = sk.duplicate()
		sk.crit_bonus_bp = roundi((sk.get("crit_bonus", 0.0) + _pc.qigong_crit_bonus()) * 10000)
	var radius := float(sk.get("aoe_radius", 0.0))
	for idx in _monsters.size():
		if idx != target_idx:
			var pos: Vector3 = _monsters[idx].body.global_position
			if radius == 0 or _monsters[idx].hp <= 0 or pos.distance_to(center) > radius or not _clear_path(center, pos):
				continue
		if _player_hit(idx, eff.accuracy, sk.name):
			var hit := _combat.strike(eff, 0, multiplier_bp, sk)
			_apply_damage_to_monster(idx, hit.damage, true, sk.name, hit.critical)


func _start_martial(sk: Dictionary) -> void:
	if _dodge_timer > 0:
		return
	var definition := PlayableCharacter.MARTIAL.definition_for(sk.id)
	if _pc.trained_phases.get(sk.id) != sk.phase or not _pc.meets_training_gate(definition, sk.phase):
		_ui.show_toast("当前条件无法施展该武功。")
		return
	if definition.row.get("duel", false):
		_ui.show_toast("此武功仅限 NPC 切磋。")
		return
	if PlayableCharacter.ITEM_CATALOG.get(_pc.equipment.weapon, {}).get("class_id") != _pc.identity.class_id:
		_ui.show_toast("请装备本职业的武器。")
		return
	var action: Dictionary = definition.action
	if definition.has("dependency") and _lan_manager.mode == "client":
		_ui.show_toast("联机客机暂不支持施加骨折与出血。")
		return
	var eff := _pc.effective_stats()
	var hp_cost := ceili(eff.max_hp * 0.03) if action.hp_cost_profile == "blood_attack_300bp" else 0
	if _pc.hp <= hp_cost:
		_ui.show_toast("施展后须保留至少 1 点生命。")
		return
	var primary := -1
	var direction := Vector3.ZERO
	if sk.recovery:
		if _pc.barrier >= _pc.max_barrier():
			_ui.show_toast("障力已满。")
			return
	elif sk.range > 0:
		primary = _resolve_attack_target(sk.range)
		if primary < 0 or not _clear_path(_player.global_position, _monsters[primary].body.global_position):
			_ui.show_toast("射程内没有可见目标。")
			return
		direction = _player.global_position.direction_to(_monsters[primary].body.global_position)
		_face_direction(direction)
	_pc.mp -= sk.mp_cost
	_pc.hp -= hp_cost
	_skill_cooldowns[sk.cooldown_key] = sk.cooldown
	_has_move_destination = false
	_player.velocity.x = 0
	_player.velocity.z = 0
	var steps: int = action.windup_steps + action.hit_offsets_in_active_steps.back() + 1 + action.recovery_steps
	var duration := steps / 60.0
	_attack_cd = maxf(_attack_cd, duration)
	_action_anim_timer = duration
	_cast = {"sk": sk, "action": action, "tick": 0, "steps": steps, "primary": primary, "origin": _player.global_position,
		"direction": direction, "distance": 0.0, "range": sk.range, "stats": eff}
	if definition.has("dependency"):
		_cast.fracture_bp = 500 + 100 * _pc.trained_phases[definition.dependency]
	elif sk.has("damage_multiplier"):
		_cast.secondary_bp = action.base_secondary_damage_bp
		if sk.targets > 1 and _cast.secondary_bp == 5000:
			_cast.secondary_bp = mini(8000, 5000 + 150 * sk.get("spear_bonus", 0))
	_play_sfx("windup")
	_play_action_animation(&"Skill", &"Attack")


func _clear_path(origin: Vector3, end: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(origin + Vector3.UP, end + Vector3.UP)
	var excluded: Array[RID] = [_player.get_rid()]
	for monster: Dictionary in _monsters:
		excluded.append(monster.body.get_rid())
	query.exclude = excluded
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _tick_martial() -> void:
	for i in range(_projectiles.size() - 1, -1, -1):
		if _step_projectile(_projectiles[i]):
			_projectiles.remove_at(i)
	if _cast.is_empty():
		return
	var action: Dictionary = _cast.action
	_cast.tick += 1
	var offset: int = _cast.tick - action.windup_steps - 1
	if _cast.tick >= _cast.steps:
		_cast = {}
		return
	if offset not in action.hit_offsets_in_active_steps:
		return
	if action.handler == "normal_bow":
		if _pc.hp > 0 and _pc.identity.class_id == "archer" and PlayableCharacter.ITEM_CATALOG.get(_pc.equipment.weapon, {}).get("class_id") == "archer":
			_projectiles.append_array(_cast.arrows)
		return
	var sk: Dictionary = _cast.sk
	if sk.has("effect"):
		if PlayableCharacter.ITEM_CATALOG.get(_pc.equipment.weapon, {}).get("class_id") != _pc.identity.class_id or not _pc.meets_training_gate(PlayableCharacter.MARTIAL.ascended[sk.id], sk.phase):
			return
		if sk.effect.has("duration_steps"):
			_pc.ascension_buff = {"id": sk.id, "phase": sk.phase, "remaining": sk.effect.duration_steps}
			_ui.add_log("%s 生效，持续 %.1f 秒。" % [sk.name, sk.effect.duration_steps / 60.0])
			return
	if sk.recovery:
		var gain := mini(sk.power, _pc.max_barrier() - _pc.barrier)
		_pc.barrier += gain
		_ui.add_log("%s 恢复 %d 障力。" % [sk.name, gain])
		_play_sfx("heal")
	elif action.handler == "projectile":
		_projectiles.append(_cast.duplicate())
	else:
		_hit_martial(_cast, _cast.primary, _cast.origin, false)


func _step_projectile(shot: Dictionary) -> bool:
	var action: Dictionary = shot.action
	var start: Vector3 = shot.origin + shot.direction * shot.distance
	shot.distance = minf(shot.range, shot.distance + action.projectile_speed_mm_per_second / 60000.0)
	var end: Vector3 = shot.origin + shot.direction * shot.distance
	if not _clear_path(start, end):
		return true
	var hit := -1
	var nearest := INF
	for i in _monsters.size():
		var m := _monsters[i]
		if m.hp <= 0 or (shot.has("secondary") and shot.primary != i):
			continue
		var pos: Vector3 = m.body.global_position
		var closest := Geometry3D.get_closest_point_to_segment(pos, start, end)
		var radius: float = m.collision.shape.radius + action.projectile_radius_mm / 1000.0
		if pos.distance_to(closest) <= radius and start.distance_to(closest) < nearest:
			hit = i
			nearest = start.distance_to(closest)
	if hit >= 0:
		if shot.has("secondary"):
			var kind := DamageKind.SECONDARY_ARROW if shot.secondary else DamageKind.DIRECT
			var label := "副箭" if shot.secondary else "普攻"
			if _player_hit(hit, shot.stats.accuracy, label):
				var result := _combat.strike(shot.stats, 0, shot.multiplier_bp, {}, 10000, not shot.secondary)
				_apply_damage_to_monster(hit, result.damage, false, label, result.critical, kind)
		else:
			_hit_martial(shot, hit, _monsters[hit].body.global_position, true)
	return hit >= 0 or shot.distance >= shot.range


func _hit_martial(cast: Dictionary, primary: int, origin: Vector3, projectile: bool) -> void:
	var sk: Dictionary = cast.sk
	var action: Dictionary = cast.action
	var candidates: Array[int] = []
	for i in _monsters.size():
		var m := _monsters[i]
		if m.hp <= 0 or (sk.targets == 1 and i != primary):
			continue
		var diff: Vector3 = m.body.global_position - origin
		if diff.length() > (action.get("area_impact_radius_mm", 2500) / 1000.0 if projectile else sk.range):
			continue
		if not projectile and not cast.has("fracture_bp"):
			var forward := diff.dot(cast.direction)
			if action.handler == "melee_cone":
				if forward < diff.length() * cos(deg_to_rad(action.arc_degrees * 0.5)):
					continue
			elif forward < 0 or diff.cross(cast.direction).length() > action.width_mm / 2000.0:
				continue
		if not diff.is_zero_approx() and not _clear_path(origin, m.body.global_position):
			continue
		candidates.append(i)
	if primary not in candidates:
		return
	candidates.erase(primary)
	candidates.sort_custom(func(a: int, b: int):
		var da := origin.distance_squared_to(_monsters[a].body.global_position)
		var db := origin.distance_squared_to(_monsters[b].body.global_position)
		return a < b if da == db else da < db)
	candidates.push_front(primary)
	_spawn_sword_aura(_monsters[primary].body.global_position, 2)
	for i in mini(sk.targets, candidates.size()):
		if not _player_hit(candidates[i], cast.stats.accuracy, sk.name):
			continue
		if cast.has("fracture_bp"):
			_apply_fracture(_monsters[candidates[i]], sk, cast.fracture_bp)
			continue
		var hit := _combat.strike(cast.stats, sk.power, action.attack_multiplier_per_hit_bp, sk, 10000 if i == 0 else cast.secondary_bp)
		_apply_damage_to_monster(candidates[i], hit.damage, true, sk.name, hit.critical)


func _apply_fracture(m: Dictionary, sk: Dictionary, bp: int) -> void:
	var effect: Dictionary = sk.effect
	if not m.has("wounds"):
		m.wounds = {}
	if not m.has("bleed_timer"):
		m.bleed_timer = effect.bleed_tick_interval_steps
	m.wounds[sk.id] = {"fracture": bp, "remaining": effect.fracture_duration_steps,
		"bleed": effect.bleed_per_tick, "bleed_remaining": effect.bleed_tick_interval_steps * effect.bleed_tick_count,
		"interval": effect.bleed_tick_interval_steps}
	m.aggro = true
	_ui.add_log("%s 使 %s 骨折并出血。" % [sk.name, m.name])


func _fractured_stat(m: Dictionary, value: int) -> int:
	var reduction := 0
	if m.has("wounds"):
		for source: Dictionary in m.wounds.values():
			reduction = maxi(reduction, source.fracture)
	return value * (10000 - reduction) / 10000


func _tick_ascension_effects() -> void:
	if not _pc.active_ascension_effect().is_empty():
		_pc.ascension_buff.remaining -= 1
		if _pc.ascension_buff.remaining == 0:
			_pc.ascension_buff = {}
	for i in _monsters.size():
		var m := _monsters[i]
		if not m.has("wounds"):
			continue
		var damage := 0
		var interval := 0
		var bleeding := false
		for id: String in m.wounds.keys():
			var source: Dictionary = m.wounds[id]
			if source.bleed_remaining > 0:
				damage = maxi(damage, source.bleed)
				interval = source.interval
				source.bleed_remaining -= 1
				bleeding = bleeding or source.bleed_remaining > 0
			source.remaining -= 1
			if source.remaining == 0:
				m.wounds.erase(id)
		if m.wounds.is_empty():
			m.erase("wounds")
		if damage > 0:
			m.bleed_timer -= 1
			var due: bool = m.bleed_timer == 0
			if not bleeding:
				m.erase("bleed_timer")
			elif due:
				m.bleed_timer = interval
			if due:
				_apply_damage_to_monster(i, damage, false, "出血", false, DamageKind.BLEED)


func _can_train() -> bool:
	if _lan_manager.busy() or not _idle_out_of_combat() or _current_map_id in ["training_trial", "boss_sanctum"] or _current_map_id.begins_with("instance_"):
		_ui.show_toast("请在脱战、空闲且未参与挑战时修习。")
		return false
	return true


func _near_service(panel: String) -> bool:
	for npc: Dictionary in _npcs:
		if npc.panel_id == panel and _player.global_position.distance_to(npc.body.global_position) <= 2.5:
			return true
	return false


func _on_qigong_training(action: String, id: String, quote: Dictionary) -> void:
	if not _can_train():
		return
	if action == "book" and not _near_service("manual_vendor"):
		_ui.show_toast("请在泫勃派门主 2.5 米内购书。")
		return
	if action == "ginseng" and not _near_service("ginseng_vendor"):
		_ui.show_toast("请在平十指 2.5 米内购买长白山参。")
		return
	var result := _pc.train_qigong(action, id, _save_progress.bind(false), quote)
	if not result.ok:
		_ui.show_toast(result.error)
		return
	_ui.show_toast(result.message)
	_ui.add_log(result.message)
	if action == "reset":
		_ui.open_panel("qigong", _pc)
	else:
		_ui.refresh_open_panel(_pc)
	_hud_dirty = true


func _on_ascension_exchange(action: String, quantity: int, id: String, quote: Dictionary = {}) -> void:
	if not _can_train():
		return
	if action in ["buy", "buy_token"]:
		var vendor := "manual_vendor" if action == "buy" else "reset_vendor"
		if not _near_service(vendor):
			_ui.show_toast("请在泫勃派门主 2.5 米内购书。" if action == "buy" else "请在南林月宫姮娥 2.5 米内购符。")
			return
	var persist := _save_progress.bind(false)
	var result := _pc.reset_ascension(quote, persist) if action == "reset" else _pc.exchange_ascension(action, quantity, id, persist)
	if not result.ok:
		_ui.show_toast(result.error)
		return
	_ui.show_toast(result.message)
	_ui.add_log(result.message)
	if action == "reset":
		_ui.open_panel("ascension", _pc)
	else:
		_ui.refresh_open_panel(_pc)
	_hud_dirty = true


func _on_train_skill(id: String, phase: int) -> void:
	if not _can_train():
		return
	var result := _pc.train_martial(id, phase, _save_progress.bind(false))
	if not result.ok:
		_ui.show_toast(result.error)
		return
	_ui.add_log("已修习 %s 第 %d 阶。" % [result.name, phase])
	_ui.show_toast("修习成功，可在快捷武功中设置。")
	_hud_dirty = true
	_ui.refresh_open_panel(_pc)


func _on_assign_skill(slot: int, skill_id: String) -> void:
	if _lan_manager.busy():
		return
	var result := _pc.assign_skill_slot(slot, skill_id)
	if not result.ok:
		_ui.show_toast(result.error)
		return
	_ui.refresh_open_panel(_pc)


func _resolve_attack_target(max_range: float) -> int:
	if _player.global_position.z >= SAFE_ZONE_Z:
		return -1
	if _selected_monster_index >= 0 and _selected_monster_index < _monsters.size():
		var m := _monsters[_selected_monster_index]
		if m["hp"] > 0 and _player.global_position.distance_to(m["body"].global_position) <= max_range:
			return _selected_monster_index
	var best_idx := -1
	var best_dist := max_range
	for idx: int in range(_monsters.size()):
		var m := _monsters[idx]
		if m["hp"] <= 0:
			continue
		var d := _player.global_position.distance_to(m["body"].global_position)
		if d <= best_dist:
			best_dist = d
			best_idx = idx
	if best_idx != -1:
		_selected_monster_index = best_idx
	return best_idx


func _apply_damage_to_monster(
	idx: int,
	damage: int,
	is_skill: bool,
	custom_skill_name: String = "",
	is_crit: bool = false,
	kind: DamageKind = DamageKind.DIRECT
) -> void:
	var label_tag: String = custom_skill_name if not custom_skill_name.is_empty() else (str(_pc.skill.get("name", "清风剑法")) if is_skill else "普攻")
	if _lan_manager != null and _lan_manager.mode == "client":
		_face_direction((_monsters[idx]["body"].global_position - _player.global_position).normalized())
		_flash_weapon_edge()
		_play_sfx("hit")
		_lan_manager.send_attack_intent(idx, damage, is_skill, label_tag)
		return
	var m := _monsters[idx]
	var m_body: CharacterBody3D = m["body"]
	if kind == DamageKind.DIRECT:
		_face_direction((m_body.global_position - _player.global_position).normalized())
		_flash_weapon_edge()
	if kind != DamageKind.BLEED:
		damage = CombatRules.mitigate(damage, _fractured_stat(m, m.defense))
	damage = mini(damage, m.hp)
	_animate_monster_hit(m)
	_play_sfx("hit")
	m.hp -= damage
	m["aggro"] = true
	_pc.record_damage_dealt(damage)
	_spawn_damage_number(m_body.global_position + Vector3(0.0, 2.3, 0.0), damage, is_crit)
	var crit_tag := "【暴击】" if is_crit else ""
	_ui.add_log("%s%s命中 %s，造成 %d 点伤害！" % [crit_tag, label_tag, m["name"], damage])
	_update_monster_label(m)
	if m["hp"] <= 0:
		_on_monster_killed(m)
	elif (
		damage > 0 and kind == DamageKind.DIRECT and bool(_pc.spirit_pet.get("unlocked", false))
		and bool(_pc.spirit_pet.get("active", false))
		and _pet_assist_cd <= 0.0
		and not custom_skill_name.begins_with("灵兽")
	):
		_pet_assist_cd = 2.5
		var pet_dmg := maxi(4, roundi(float(_pc.effective_stats()["attack"]) * 0.45))
		_apply_damage_to_monster(idx, pet_dmg, false, "灵兽扑击", false)


func _award_practice(amount: int) -> void:
	var result := _pc.grant_practice(amount)
	var text := "获得 %d 历练，现有 %d。" % [result.credited, _pc.practice]
	if result.overflow > 0:
		text += "已达上限，未计入 %d。" % result.overflow
	_ui.add_log(text)


func _award_ascension(progress: int) -> void:
	if _pc.rank < PlayableCharacter.FIRST_ASCENSION_RANK:
		return
	if progress == 0:
		_ui.add_log("未获得升天历练，需击败至少 %d 级的怪物。" % (_pc.level - 10))
		return
	var result := _pc.grant_ascension_progress(progress)
	var text := "升天历练 +%d（%d / 10000）" % [progress, _pc.ascension_exp]
	if result.credited > 0:
		text += "，新增待领天机石 %d 颗" % result.credited
	if result.overflow > 0:
		text += "，已达上限，损失 %d 颗" % result.overflow
	_ui.add_log(text)


func _on_monster_killed(m: Dictionary) -> void:
	if m.respawn_timer > 0:
		return
	m["respawn_timer"] = 3.0 if _current_map_id == "training_trial" else 8.0
	m.erase("wounds")
	m.erase("bleed_timer")
	m["aggro"] = false
	m["body"].visible = false
	m["collision"].disabled = true
	m["label"].visible = false
	if m.get("telegraph_ring") != null:
		m["telegraph_ring"].queue_free()
		m["telegraph_ring"] = null
	m["telegraph_timer"] = 0.0
	var xp_gain := int(m["xp"]) * (2 if _current_map_id == "training_trial" else 1)
	var reward := _lan_manager.broadcast_party_rewards(xp_gain, m.practice, m.name, _current_map_id, m.body.global_position, m.reward_level, m.progress, _pc.level, _pc.rank)
	xp_gain = reward.xp
	_award_practice(reward.practice)
	_award_ascension(reward.progress)
	if _current_map_id == "training_trial":
		_trial_kills += 1
		_hud_dirty = true
	var lv_res := _pc.grant_xp(xp_gain)
	xp_gain = lv_res.credited
	var merit_gain := 120 if bool(m.get("is_boss", false)) else (25 if str(m["name"]) in ["山狼头领", "竹林巨兽", "苍狼王"] else 0)
	if merit_gain > 0:
		_pc.grant_merit(merit_gain)
		_ui.add_log("击败 %s！获得 %d 经验、+%d 武勋。" % [m["name"], xp_gain, merit_gain])
	else:
		_ui.add_log("击败 %s！获得 %d 经验，掉落战利品。" % [m["name"], xp_gain])
	var q_res := _pc.record_monster_kill(str(m["name"]))
	_spawn_loot_drop(m["body"].global_position, int(m["silver"]), str(m["loot_id"]))
	if lv_res.get("leveled_up", false):
		_show_level_awards(lv_res)
	elif q_res.get("quest_completed", false):
		_ui.show_toast("任务 [泫勃除妖] 已达成，请回城找曹彬交付！", 3.2)
	elif q_res.get("bounty_completed", false):
		_ui.show_toast("悬赏 [山狼悬赏] 已达成，请回城找曹彬领奖！", 3.2)
	elif q_res.get("qianzhu_completed", false):
		_ui.show_toast("任务 [千竹清剿] 已达成，请回报千竹守卫！", 3.2)
	elif q_res.get("liuzheng_completed", false):
		_ui.show_toast("任务 [柳正剿妖] 已达成，请回报柳正守卫！", 3.2)
	elif q_res.get("daily_completed", false):
		_ui.show_toast("每日修行已达成，可随时在门派面板交付领奖！", 3.2)


func _perform_interact() -> void:
	# 1. Nearby loot drop
	for idx: int in range(_loot_drops.size() - 1, -1, -1):
		var drop: Dictionary = _loot_drops[idx]
		if _player.global_position.distance_to(drop["node"].global_position) <= 2.8:
			_collect_loot_drop(idx)
			return
	# 2. Nearby NPC
	for npc: Dictionary in _npcs:
		if _player.global_position.distance_to(npc["body"].global_position) <= 3.5:
			_play_sfx("ui_confirm")
			_ui.open_panel(npc["panel_id"], _pc)
			return
	# 3. Nearby Gather Node
	for g: Dictionary in _gather_nodes:
		if not bool(g.get("cooling", false)) and _player.global_position.distance_to(g["node"].global_position) <= 3.2:
			_collect_gather_node(g)
			return
	# 4. Nearby Portal
	for portal: Dictionary in _portals:
		if _player.global_position.distance_to(portal["node"].global_position) <= 3.5:
			_travel_to_map(str(portal["target_map_id"]))
			return
	_ui.show_toast("附近没有可拾取、采集、对话或传送的目标。")


func _collect_loot_drop(idx: int) -> void:
	var drop: Dictionary = _loot_drops[idx]
	var gained_silver := int(drop["silver"])
	var loot_id: String = str(drop["item_id"])
	_pc.silver += gained_silver
	if not loot_id.is_empty():
		_pc.add_item(loot_id, 1)
	var item_name: String = str(PlayableCharacter.ITEM_CATALOG.get(loot_id, {}).get("name", loot_id))
	_play_sfx("pickup")
	_ui.show_toast("拾取 %d 两银两 + %s" % [gained_silver, item_name])
	_ui.add_log("拾取战利品：%d 两银两，%s ×1。" % [gained_silver, item_name])
	drop["node"].queue_free()
	_loot_drops.remove_at(idx)


func _cycle_target() -> void:
	if _monsters.is_empty():
		return
	var start := (_selected_monster_index + 1) % _monsters.size()
	for offset: int in range(_monsters.size()):
		var idx := (start + offset) % _monsters.size()
		if _monsters[idx]["hp"] > 0:
			_selected_monster_index = idx
			return


func _update_monsters(delta: float) -> void:
	if _lan_manager != null and _lan_manager.mode == "client":
		return
	for m: Dictionary in _monsters:
		if m["hp"] <= 0:
			m["respawn_timer"] = maxf(0.0, float(m["respawn_timer"]) - delta)
			if m["respawn_timer"] <= 0.0:
				_respawn_monster(m)
			continue
		m["attack_cd"] = maxf(0.0, float(m["attack_cd"]) - delta)
		var m_body: CharacterBody3D = m["body"]
		var player_pos := _player.global_position
		var dist_to_player := m_body.global_position.distance_to(player_pos)
		if player_pos.z >= SAFE_ZONE_Z:
			m["aggro"] = false
		elif dist_to_player <= 5.5:
			m["aggro"] = true

		if m["aggro"] and player_pos.z < SAFE_ZONE_Z:
			if m.get("is_boss", false):
				_update_boss_telegraph(m, delta, player_pos)
			if dist_to_player > 1.9:
				var dir := (player_pos - m_body.global_position)
				dir.y = 0.0
				if dir.length_squared() > 0.001:
					dir = dir.normalized()
					m_body.velocity = dir * 2.8
					m_body.move_and_slide()
					m_body.global_position.z = minf(m_body.global_position.z, SAFE_ZONE_Z - 0.8)
					m["visual"].rotation.y = atan2(dir.x, dir.z)
			elif m["attack_cd"] <= 0.0:
				m["attack_cd"] = 1.4
				_monster_attack_player(m)
		else:
			var home: Vector3 = m["home"]
			m["patrol_timer"] = float(m.get("patrol_timer", 0.0)) + delta
			var phase: float = float(m.get("patrol_phase", 0.0))
			var patrol_target := home + Vector3(cos(phase + float(m["patrol_timer"]) * 0.45) * 2.2, 0.0, sin(phase + float(m["patrol_timer"]) * 0.35) * 1.8)
			patrol_target.z = minf(patrol_target.z, SAFE_ZONE_Z - 1.2)
			var to_patrol := patrol_target - m_body.global_position
			to_patrol.y = 0.0
			if to_patrol.length() > 0.35:
				var dir := to_patrol.normalized()
				m_body.velocity = dir * 1.4
				m_body.move_and_slide()
				m["visual"].rotation.y = atan2(dir.x, dir.z)


func _monster_attack_player(m: Dictionary, skill_bp: int = 0) -> void:
	if _dodge_timer > 0.0 or _pc.hp <= 0 or m.hp <= 0 or _player.global_position.z >= SAFE_ZONE_Z:
		return
	if not _clear_path(m.body.global_position, _player.global_position):
		return
	var action := "蓄力重击" if skill_bp > 0 else "攻击"
	var effect := _pc.active_ascension_effect()
	if effect.has("block_chance_bp") and _combat.succeeds(effect.block_chance_bp):
		_ui.add_log("追魂破灭格挡了 %s 的%s。" % [m.name, action])
		return
	var eff := _pc.effective_stats()
	if not _combat.hits(m.accuracy, eff.evasion):
		_ui.add_log("%s 的%s未命中。" % [m.name, action])
		return
	var attack := _fractured_stat(m, m.attack)
	if m.has("attack_min"):
		var low := _fractured_stat(m, m.attack_min)
		if low < attack:
			attack = _combat.draw.call(low, attack)
	if skill_bp > 0:
		attack = attack * skill_bp / 10000
	var damage := CombatRules.mitigate(attack, eff.defense, eff.gangqi if skill_bp > 0 else 0)
	if not _lan_manager.current.is_empty():
		_lan_manager.action("cancel")
	var loss := mini(_pc.hp, _pc.absorb_damage(damage))
	_pc.hp -= loss
	_play_sfx("hurt")
	_ui.add_log("%s %s命中，受到 %d 点伤害。" % [m["name"], action, loss])
	if _pc.hp <= 0:
		_cast = {}
		_projectiles.clear()
		_pc.ascension_buff = {}
		_pc.barrier = _pc.max_barrier()
		_pc.barrier_remainder = 0
		_pc.hp = maxi(1, int(eff["max_hp"] * 0.5))
		_pc.mp = maxi(0, int(eff["max_mp"] * 0.5))
		_player.global_position = Vector3(0.0, 0.0, 12.0)
		_has_move_destination = false
		m["aggro"] = false
		_ui.show_toast("重伤垂危，已送回泫勃派安全区休养！", 3.5)
		_ui.add_log("在安全区苏醒，生命与内力恢复至 50%。")


func _respawn_monster(m: Dictionary) -> void:
	m["hp"] = m["max_hp"]
	m["attack"] = int(m.get("base_attack", m["attack"]))
	m["enraged"] = false
	m["aggro"] = false
	m["body"].global_position = m["home"]
	m["body"].visible = true
	_update_monster_label(m)
	m["collision"].disabled = false
	m["label"].visible = true
	_update_monster_label(m)


func _on_qigong_allocate(qigong_id: String) -> void:
	var res := _pc.allocate_qigong(qigong_id)
	if res.get("ok", false):
		_play_sfx("ui_confirm")
		_ui.refresh_open_panel(_pc)
		_ui.show_toast("气功修炼提升！")
	else:
		_ui.show_toast(res.get("error", "加点失败"))


func _on_use_item(item_id: String) -> void:
	var res := _pc.use_consumable(item_id)
	if res.get("ok", false):
		_play_sfx("heal" if int(res["heal_hp"]) > 0 else "energy")
		_ui.show_toast("使用 %s" % res["item_name"])
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "无法使用"))


func _on_equip_item(idx: int) -> void:
	var res := _pc.equip_from_inventory(idx)
	if res.get("ok", false):
		_play_sfx("ui_confirm")
		_sync_weapon_visual()
		_ui.show_toast("已装备 %s" % res["equipped"])
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "无法装备"))


func _on_discard_item(idx: int) -> void:
	var res := _pc.discard_item(idx)
	if res.get("ok", false):
		_play_sfx("ui_confirm")
		_ui.show_toast("已丢弃 %s" % res["item_name"])
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "无法丢弃"))


func _on_quest_accept() -> void:
	var res := _pc.accept_quest()
	if res.get("ok", false):
		_play_sfx("ui_confirm")
		_ui.show_toast("已接取任务：泫勃除妖")
		_ui.add_log("接取任务 [泫勃除妖]：击败 3 只野怪。")
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", ""))


func _on_quest_turn_in() -> void:
	var res := _pc.turn_in_quest()
	if res.get("ok", false):
		_play_sfx("level_up" if res.get("leveled_up", false) else "pickup")
		_ui.show_toast("任务完成！获得 %d 经验、%d 两与青锋铁剑！" % [int(res["xp"]), int(res["silver"])], 3.4)
		_ui.add_log("交付任务 [泫勃除妖]，获得青锋铁剑！")
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", ""))


func _on_shop_buy(item_id: String) -> void:
	var res := _pc.buy_item(item_id, 1)
	if res.get("ok", false):
		_play_sfx("pickup")
		_ui.show_toast("购买 %s（花费 %d 两）" % [res["item_name"], int(res["cost"])])
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "购买失败"))


func _on_shop_sell(idx: int) -> void:
	var res := _pc.sell_item(idx)
	if res.get("ok", false):
		_play_sfx("pickup")
		_ui.show_toast("出售 %s（获得 %d 两）" % [res["item_name"], int(res["earned"])])
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "出售失败"))


func _on_enhance_requested(slot: String, use_charm: bool = false) -> void:
	var res := _pc.enhance_equipped(slot, use_charm)
	if res.get("ok", false):
		if res.get("success", false):
			_play_sfx("level_up")
			_sync_weapon_visual()
			_ui.show_toast("强化成功！%s 升至 +%d（成功率 %d%%，花费 %d 两）" % [
				res["item_name"], int(res["new_level"]), int(res.get("rate", 100)), int(res["cost"])
			])
			_ui.add_log("刀剑笑强化成功：%s → +%d。" % [res["item_name"], int(res["new_level"])])
		else:
			_play_sfx("hit")
			_ui.show_toast("强化未成功（成功率 %d%%），装备完好无损，消耗强化石与 %d 两。" % [
				int(res.get("rate", 50)), int(res["cost"])
			])
			_ui.add_log("刀剑笑强化失败：%s 维持 +%d。" % [res["item_name"], int(res["new_level"])])
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "强化失败"))


func _on_socket_gem(slot: String, stone_id: String) -> void:
	var res := _pc.socket_gem(slot, stone_id)
	if res.get("ok", false):
		_play_sfx("level_up")
		_ui.show_toast("宝石合成成功！%s 镶嵌 %s（%d/2）" % [
			res["item_name"], res["stone_name"], int(res["count"])
		])
		_ui.add_log("刀剑笑合成：%s 镶嵌 %s。" % [res["item_name"], res["stone_name"]])
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "合成失败"))


func _on_unsocket_gems(slot: String) -> void:
	var res := _pc.unsocket_gems(slot)
	if res.get("ok", false):
		_play_sfx("pickup")
		_ui.show_toast("已拆解 %d 颗宝石并返还背包（花费 100 两）。" % int(res["returned"]))
		_ui.add_log("刀剑笑拆解宝石：返还 %d 颗宝石。" % int(res["returned"]))
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "拆解失败"))


func _update_safe_zone_regen(delta: float) -> void:
	if _player.global_position.z < SAFE_ZONE_Z:
		_safe_regen_timer = 0.0
		return
	var eff := _pc.effective_stats()
	if _pc.hp >= eff["max_hp"] and _pc.mp >= eff["max_mp"]:
		_safe_regen_timer = 0.0
		return
	_safe_regen_timer += delta
	if _safe_regen_timer >= 2.0:
		_safe_regen_timer = 0.0
		_pc.hp = mini(eff["max_hp"], _pc.hp + maxi(5, roundi(eff["max_hp"] * 0.05)))
		_pc.mp = mini(eff["max_mp"], _pc.mp + maxi(4, roundi(eff["max_mp"] * 0.05)))


func _return_to_town() -> void:
	if _lan_manager.busy():
		return
	_player.global_position = Vector3(0.0, 0.0, 12.0)
	_has_move_destination = false
	_sync_pc_location()
	_play_sfx("ui_confirm")
	_ui.close_panel()
	_ui.show_toast("已返回泫勃派安全区广场。")


func _on_advance_rank() -> void:
	var res := _pc.advance_rank()
	if res.get("ok", false):
		_play_sfx("level_up")
		_ui.show_toast("一转晋级成功！习得 [%s]！" % res["skill_name"], 3.5)
		_ui.add_log("完成一转晋级，解锁群攻武功 [%s]。" % res["skill_name"])
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "晋级失败"))


func _on_advance_rank_2(chosen_route: String) -> void:
	var res := _pc.advance_rank_2(chosen_route)
	if res.get("ok", false):
		_play_sfx("level_up")
		var route_cn := "正派" if chosen_route == "lawful" else "邪派"
		_ui.show_toast("二转晋级成功！加入%s并习得 [%s]！" % [route_cn, res["skill_name"]], 3.8)
		_ui.add_log("完成二转晋级（%s），解锁绝学 [%s]。" % [route_cn, res["skill_name"]])
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "二转晋级失败"))


func _on_advance_rank_3() -> void:
	var res := _pc.advance_rank_3()
	if res.get("ok", false):
		_play_sfx("level_up")
		_ui.show_toast("三转晋级成功！获赠 [%s] 并习得 [%s]！" % [res["reward_cape"], res["skill_name"]], 3.8)
		_ui.add_log("完成三转晋级，获赠玄冥披风并解锁绝学 [%s]。" % res["skill_name"])
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "三转晋级失败"))


func _on_advance_rank_4() -> void:
	var res := _pc.advance_rank_4()
	if res.get("ok", false):
		_play_sfx("level_up")
		_ui.show_toast("四转晋级成功！称号 [%s] · 觉醒 [%s]！" % [res["title"], res["skill_name"]], 4.0)
		_ui.add_log("完成四转晋级，觉醒 [%s]。" % res["skill_name"])
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "四转晋级失败"))


func _on_advance_higher_rank() -> void:
	var res := _pc.advance_higher_rank()
	if res.get("ok", false):
		_play_sfx("level_up")
		_ui.show_toast("%d转晋级成功！觉醒 [%s]！" % [int(res["rank"]), res["skill_name"]], 3.8)
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "高阶晋级失败"))


func _on_promote_weapon_true() -> void:
	var res := _pc.promote_weapon_true()
	if res.get("ok", false):
		_play_sfx("level_up")
		_sync_weapon_visual()
		_ui.show_toast("提真成功！获得 [%s +%d]！" % [res["new_weapon"], int(res["enhance_lv"])])
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "提真失败"))


func _on_seal_enhance() -> void:
	var res := _pc.seal_weapon_enhance()
	if res.get("ok", false):
		_play_sfx("ui_confirm")
		_sync_weapon_visual()
		_ui.show_toast("已封存武器强化 +%d，可更换武器后注入。" % int(res["stored"]))
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "封存失败"))


func _on_apply_enhance() -> void:
	var res := _pc.apply_sealed_enhance()
	if res.get("ok", false):
		_play_sfx("level_up")
		_sync_weapon_visual()
		_ui.show_toast("强化转移完成！当前武器强化 +%d！" % int(res["enhance_lv"]))
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "注入失败"))


func _on_warehouse_deposit_silver(amount: int) -> void:
	var res := _pc.deposit_silver(amount)
	if res.get("ok", false):
		_play_sfx("pickup")
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "存入失败"))


func _on_warehouse_withdraw_silver(amount: int) -> void:
	var res := _pc.withdraw_silver(amount)
	if res.get("ok", false):
		_play_sfx("pickup")
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "取出失败"))


func _on_warehouse_deposit_item(idx: int) -> void:
	var res := _pc.deposit_item(idx)
	if res.get("ok", false):
		_play_sfx("pickup")
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "存入失败"))


func _on_warehouse_withdraw_item(idx: int) -> void:
	var res := _pc.withdraw_item(idx)
	if res.get("ok", false):
		_play_sfx("pickup")
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "取出失败"))


func _on_hotbar_action(action_id: String) -> void:
	if _lan_manager.busy():
		return
	match action_id:
		"hp_potion":
			_on_use_item("consumable_hp_small")
		"mp_potion":
			_on_use_item("consumable_mana_ginseng")
		"skill_1":
			_perform_skill(_pc.skill)
		"skill_2":
			_perform_skill(_pc.skill_2)
		"skill_3":
			_perform_skill(_pc.skill_3)
		"skill_4":
			_perform_skill(_pc.skill_4)
		"normal_attack":
			_perform_normal_attack()
		"interact":
			_perform_interact()
		"dodge":
			_begin_dodge()


func _on_bounty_accept() -> void:
	var res := _pc.accept_bounty_quest()
	if res.get("ok", false):
		_play_sfx("ui_confirm")
		_ui.show_toast("已接取循环悬赏：击败山狼头领！")
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", ""))


func _on_bounty_turn_in() -> void:
	var res := _pc.turn_in_bounty_quest()
	if res.get("ok", false):
		_play_sfx("level_up" if res.get("leveled_up", false) else "pickup")
		_ui.show_toast("悬赏完成！获得 %d 经验、%d 两与强化石 ×1！" % [int(res["xp"]), int(res["silver"])], 3.2)
		_ui.add_log("交付山狼悬赏，获得强化石 ×1。")
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", ""))


func _on_qianzhu_accept() -> void:
	var res := _pc.accept_qianzhu_quest()
	if res.get("ok", false):
		_play_sfx("ui_confirm")
		_ui.show_toast("已接取任务：千竹清剿")
		_ui.add_log("接取任务 [千竹清剿]：击败 2 只高阶妖兽。")
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", ""))


func _on_qianzhu_turn_in() -> void:
	var res := _pc.turn_in_qianzhu_quest()
	if res.get("ok", false):
		_play_sfx("level_up" if res.get("leveled_up", false) else "pickup")
		_ui.show_toast("千竹清剿完成！获得 %d 经验、%d 两与强化石 ×2！" % [int(res["xp"]), int(res["silver"])], 3.4)
		_ui.add_log("交付千竹清剿，获得强化石 ×2。")
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", ""))


func _on_liuzheng_accept() -> void:
	var res := _pc.accept_liuzheng_quest()
	if res.get("ok", false):
		_play_sfx("ui_confirm")
		_ui.show_toast("已接取任务：柳正剿妖")
		_ui.add_log("接取任务 [柳正剿妖]：击败 3 只高阶妖兽。")
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", ""))


func _on_liuzheng_turn_in() -> void:
	var res := _pc.turn_in_liuzheng_quest()
	if res.get("ok", false):
		_play_sfx("level_up" if res.get("leveled_up", false) else "pickup")
		_ui.show_toast("柳正剿妖完成！获得 %d 经验、%d 两与镇关玉佩！" % [int(res["xp"]), int(res["silver"])], 3.4)
		_ui.add_log("交付柳正剿妖，获得镇关玉佩。")
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", ""))


func _on_sect_join(sect_name: String) -> void:
	var res := _pc.join_or_create_sect(sect_name)
	if res.get("ok", false):
		_play_sfx("level_up")
		_ui.show_toast("成功创立并加入门派 [%s]（+50 贡献）！" % res["name"])
		_ui.add_log("加入门派 [%s]。" % res["name"])
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "加入门派失败"))


func _on_daily_practice_accept() -> void:
	var res := _pc.accept_daily_practice()
	if res.get("ok", false):
		_play_sfx("ui_confirm")
		_ui.show_toast("已接取每日修行：击败任意 5 只妖兽。")
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "接取失败"))


func _on_daily_practice_turn_in() -> void:
	var res := _pc.turn_in_daily_practice()
	if res.get("ok", false):
		_play_sfx("level_up" if res.get("leveled_up", false) else "pickup")
		_ui.show_toast("每日修行完成！获得 +100 门派贡献、200 经验与 250 两！")
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "交付失败"))


func _on_sect_redeem(item_id: String) -> void:
	var res := _pc.redeem_sect_reward(item_id)
	if res.get("ok", false):
		_play_sfx("pickup")
		_ui.show_toast("兑换成功：%s（消耗 %d 贡献）" % [res["item_name"], int(res["cost"])])
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "兑换失败"))


func _on_craft_recipe(recipe_id: String) -> void:
	var res := _pc.craft_recipe(recipe_id)
	if res.get("ok", false):
		_play_sfx("level_up")
		_ui.show_toast("炼制成功：获得 %s ×%d！" % [res["output_name"], int(res["qty"])])
		_ui.add_log("生活炼制：%s ×%d。" % [res["output_name"], int(res["qty"])])
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "炼制失败"))


func _on_pet_unlock() -> void:
	var res := _pc.unlock_spirit_pet()
	if res.get("ok", false):
		_play_sfx("level_up")
		_sync_spirit_pet_visual()
		_ui.show_toast("成功契约 [%s]！攻击 +6，生命上限 +30！" % res["name"])
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "契约失败"))


func _on_pet_toggle() -> void:
	var res := _pc.toggle_spirit_pet()
	if res.get("ok", false):
		_play_sfx("ui_confirm")
		_sync_spirit_pet_visual()
		_ui.show_toast("已召唤苍狼灵宠！" if res["active"] else "已收回苍狼灵宠。")
		_ui.refresh_open_panel(_pc)


func _on_pet_ride() -> void:
	var res := _pc.toggle_pet_riding()
	if res.get("ok", false):
		_play_sfx("ui_confirm")
		_sync_spirit_pet_visual()
		_ui.show_toast("已骑乘苍狼灵宠（移速提升）！" if res["riding"] else "已下骑。")
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "操作失败"))


func _on_achievement_claim(ach_id: String) -> void:
	var res := _pc.claim_achievement(ach_id)
	if res.get("ok", false):
		_play_sfx("level_up")
		_ui.show_toast("成就达成！领取奖励：%s！" % res["reward"])
		_ui.add_log("领取成就奖励：%s。" % res["reward"])
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(res.get("error", "领取失败"))


func _on_chat_message_submitted(channel: String, text: String) -> void:
	if text == "/clear":
		_ui.clear_log()
		_ui.add_log("聊天记录已清空。")
		return
	if text == "/help":
		_ui.add_log("可用指令：/clear 清屏  |  /help 帮助")
		return
	_play_sfx("ui_confirm")
	if _lan_manager != null and _lan_manager.mode != "offline" and channel in ["世界", "队伍"]:
		var lan_ch := "world" if channel == "世界" else "party"
		var res := _lan_manager.send_lan_chat(lan_ch, text, Time.get_ticks_msec() / 1000.0)
		if not res.get("ok", false):
			_ui.show_toast(str(res.get("error", "发送失败")))
		return
	_ui.add_log("[%s] %s：%s" % [channel, _pc.identity.get("name", "侠士"), text])


func _on_customization_apply(draft: Dictionary) -> void:
	if not _cast.is_empty() or not _projectiles.is_empty():
		_ui.show_toast("请在招式结算后调整角色。")
		return
	var res := _pc.apply_customization_draft(draft)
	if res.get("ok", false):
		_sync_weapon_visual()
		_save_progress(false)
		_ui.show_toast("角色参数配置已应用并保存（修订 %d）。" % int(res.get("revision", 0)))
		_ui.add_log("角色参数配置已应用（修订 %d）。" % int(res.get("revision", 0)))
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(str(res.get("error", "配置应用失败")))


func _on_customization_clear_overrides() -> void:
	var res := _pc.clear_all_stat_overrides()
	if res.get("ok", false):
		_save_progress(false)
		_ui.show_toast("已清除全部属性覆盖，恢复规则计算值。")
		_ui.refresh_open_panel(_pc)


func _on_customization_import(preset: Dictionary) -> void:
	if not _cast.is_empty() or not _projectiles.is_empty():
		_ui.show_toast("请在招式结算后调整角色。")
		return
	var res := _pc.import_customization_preset(preset)
	if res.get("ok", false):
		_sync_weapon_visual()
		_save_progress(false)
		_ui.show_toast("配置方案已校验导入并保存（修订 %d）。" % int(res.get("revision", 0)))
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(str(res.get("error", "配置导入失败")))


func _trade_presence() -> Dictionary:
	return {"position": _player.global_position, "map": _current_map_id, "idle": _idle_out_of_combat()}


func _idle_out_of_combat() -> bool:
	var idle := _cast.is_empty() and _projectiles.is_empty() and _pc.hp > 0 and _action_anim_timer <= 0 and _dodge_timer <= 0
	for monster: Dictionary in _monsters:
		if monster.aggro:
			idle = false
			break
	return idle


func _on_lan_host(room_name: String, port: int, password: String) -> void:
	_lan_manager.set_local_character({
		"character_id": str(_pc.identity.get("character_id", "")),
		"name": str(_pc.identity.get("name", "侠士")),
		"class_id": str(_pc.identity.get("class_id", "sword")),
		"level": _pc.level,
		"map_id": _current_map_id,
	})
	var res := _lan_manager.host_room(room_name, port, password)
	if res.get("ok", false):
		_lan_manager.register_member(1, {
			"character_id": str(_pc.identity.get("character_id", "")),
			"name": str(_pc.identity.get("name", "侠士")),
			"class_id": str(_pc.identity.get("class_id", "sword")),
			"level": _pc.level,
			"map_id": _current_map_id,
		}, password)
		_ui.show_toast("已创建局域网房间：%s（端口 %d）" % [room_name, port])
		_ui.add_log("已开启局域网房间：%s（端口 %d）。" % [room_name, port])
	else:
		_ui.show_toast(str(res.get("error", "建房失败")))


func _on_lan_join(host_ip: String, port: int, password: String) -> void:
	_lan_manager.set_local_character({
		"character_id": str(_pc.identity.get("character_id", "")),
		"name": str(_pc.identity.get("name", "侠士")),
		"class_id": str(_pc.identity.get("class_id", "sword")),
		"level": _pc.level,
		"map_id": _current_map_id,
	})
	var res := _lan_manager.join_room(host_ip, port, password)
	if res.get("ok", false):
		_ui.show_toast("正在连接局域网房间 %s:%d..." % [host_ip, port])
		_ui.add_log("已发起局域网连接：%s:%d。" % [host_ip, port])
	else:
		_ui.show_toast(str(res.get("error", "连接失败")))


func _on_lan_leave() -> void:
	_lan_manager.leave_room()
	_clear_remote_players()
	_ui.show_toast("已离开局域网房间，切回离线单人。")
	_ui.add_log("已离开局域网房间。")


func _on_lan_member_joined(member: Dictionary) -> void:
	var pid := int(member.get("peer_id", 0))
	if pid <= 0 or pid == multiplayer.get_unique_id():
		return
	_spawn_or_update_remote_player(pid, member)
	if _ui != null:
		_ui.add_log("玩家 [%s] 加入了局域网房间。" % str(member.get("name", "侠客")))


func _on_lan_member_left(peer_id: int) -> void:
	if _remote_player_nodes.has(peer_id):
		var node: Node = _remote_player_nodes[peer_id]
		if node != null:
			node.queue_free()
		_remote_player_nodes.erase(peer_id)


func _on_lan_member_state_updated(peer_id: int, state: Dictionary) -> void:
	if peer_id == multiplayer.get_unique_id():
		return
	var info: Dictionary = _lan_manager.members.get(peer_id, {})
	if not _remote_player_nodes.has(peer_id):
		_spawn_or_update_remote_player(peer_id, info)
	var node: Node3D = _remote_player_nodes.get(peer_id)
	if node == null:
		return
	var same_map: bool = str(state.get("map_id", "")) == _current_map_id
	node.visible = same_map
	if same_map:
		var pos_arr: Array = state.get("pos", [0.0, 0.0, 12.0])
		if pos_arr.size() >= 3:
			node.global_position = Vector3(float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2]))
		node.rotation.y = float(state.get("yaw", 0.0))


func _spawn_or_update_remote_player(peer_id: int, info: Dictionary) -> void:
	if _remote_player_nodes.has(peer_id):
		return
	var node := Node3D.new()
	node.name = "RemotePlayer_%d" % peer_id
	if DisplayServer.get_name() != "headless":
		var mesh_inst := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.42
		cap.height = 1.65
		mesh_inst.mesh = cap
		mesh_inst.position.y = 0.85
		mesh_inst.material_override = _make_vfx_material(Color("#70a1ff"), 0.8)
		node.add_child(mesh_inst)
	var lbl := Label3D.new()
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.text = "%s\nLv.%d" % [str(info.get("name", "侠客")), int(info.get("level", 1))]
	lbl.font = _cached_font if _cached_font != null else (load(FONT_PATH) as Font)
	lbl.font_size = 34
	lbl.modulate = Color("#8ef0d0")
	lbl.position = Vector3(0.0, 2.2, 0.0)
	node.add_child(lbl)
	node.visible = str(info.get("map_id", _current_map_id)) == _current_map_id
	add_child(node)
	_remote_player_nodes[peer_id] = node


func _clear_remote_players() -> void:
	for pid: Variant in _remote_player_nodes:
		var node: Node = _remote_player_nodes[pid]
		if node != null:
			node.queue_free()
	_remote_player_nodes.clear()


func _serialize_monster_states() -> Array:
	var out: Array = []
	for m: Dictionary in _monsters:
		var pos: Vector3 = m["body"].global_position
		out.append({
			"hp": int(m["hp"]),
			"max_hp": int(m["max_hp"]),
			"pos": [pos.x, pos.y, pos.z],
			"enraged": bool(m.get("enraged", false)),
		})
	return out


func _on_lan_monster_states_received(map_id: String, states: Array) -> void:
	if map_id != _current_map_id:
		return
	var count := mini(states.size(), _monsters.size())
	for i: int in range(count):
		var st: Dictionary = states[i]
		var m := _monsters[i]
		var new_hp := int(st.get("hp", m["hp"]))
		m["hp"] = new_hp
		m["enraged"] = bool(st.get("enraged", false))
		var alive := new_hp > 0
		m["body"].visible = alive
		m["collision"].disabled = not alive
		m["label"].visible = alive
		if alive:
			var pos_arr: Array = st.get("pos", [])
			if pos_arr.size() >= 3:
				m["body"].global_position = Vector3(float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2]))
			_update_monster_label(m)


func _on_lan_attack_intent(_peer_id: int, monster_idx: int, damage: int, is_skill: bool, skill_name: String) -> void:
	if _lan_manager == null or _lan_manager.mode != "host":
		return
	if monster_idx < 0 or monster_idx >= _monsters.size():
		return
	if int(_monsters[monster_idx]["hp"]) <= 0:
		return
	_apply_damage_to_monster(monster_idx, damage, is_skill, skill_name, false)


func _show_level_awards(result: Dictionary) -> void:
	var text := "升至 Lv.%d，气功点 +%d" % [_pc.level, result.qigong_points]
	if result.ascension_points > 0:
		text += "，升天点 +%d" % result.ascension_points
	_play_sfx("level_up")
	_ui.show_toast(text, 3.2)
	_ui.add_log(text + "。生命与内力已恢复。")


func _on_lan_shared_rewards_awarded(xp_amount: int, practice: int, progress: int, monster_name: String) -> void:
	if _pc == null or (xp_amount <= 0 and practice <= 0):
		return
	_award_practice(practice)
	_award_ascension(progress)
	var lv_res := _pc.grant_xp(xp_amount)
	_pc.record_monster_kill(monster_name)
	_hud_dirty = true
	if _ui != null:
		_ui.add_log("队伍共享击败 %s：获得 %d 经验。" % [monster_name, lv_res.credited])
		if lv_res.get("leveled_up", false):
			_show_level_awards(lv_res)


func _sync_lan_ui_snapshot() -> void:
	if _ui != null and _lan_manager != null:
		_ui.update_lan_snapshot(_lan_manager.mode, _lan_manager.room_name, _lan_manager.room_port, _lan_manager.members, _lan_manager.party)


func _on_party_create() -> void:
	var res := _lan_manager.create_party({
		"character_id": str(_pc.identity.get("character_id", "")),
		"name": str(_pc.identity.get("name", "侠士")),
		"level": _pc.level,
		"peer_id": 1 if _lan_manager.mode == "host" else multiplayer.get_unique_id(),
	})
	if res.get("ok", false):
		_sync_lan_ui_snapshot()
		_ui.show_toast("已创建队伍（当前 1/6 人）。")
		_ui.add_log("已创建队伍。")
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(str(res.get("error", "创建队伍失败")))


func _on_party_invite(member_info: Dictionary) -> void:
	if _lan_manager.party.get("members", []).is_empty():
		_on_party_create()
	var res := _lan_manager.add_party_member(member_info)
	if res.get("ok", false):
		_sync_lan_ui_snapshot()
		_ui.show_toast("已邀请 %s 加入队伍。" % str(member_info.get("name", "侠客")))
		_ui.add_log("%s 加入了队伍。" % str(member_info.get("name", "侠客")))
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(str(res.get("error", "邀请入队失败")))


func _on_party_leave() -> void:
	var cid := str(_pc.identity.get("character_id", ""))
	var res := _lan_manager.remove_party_member(cid)
	if res.get("ok", false):
		_sync_lan_ui_snapshot()
		_ui.show_toast("已退出当前队伍。")
		_ui.add_log("已退出当前队伍。")
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(str(res.get("error", "退队失败")))


func _on_element_stone(slot: String, element_type: String) -> void:
	var res := _pc.apply_element_stone(slot, element_type)
	_handle_simple_ui_result(res, "属性石赋予成功！", "属性赋予失败")


func _on_awakening(slot: String, deity: String) -> void:
	var res := _pc.awaken_equipment(slot, deity)
	_handle_simple_ui_result(res, "四神觉醒成功！", "觉醒失败")


func _on_qiyu_jade(slot: String, attr_type: String) -> void:
	var res := _pc.socket_qiyu_jade(slot, attr_type)
	_handle_simple_ui_result(res, "奇玉镶嵌成功！", "奇玉镶嵌失败")


func _on_evolve_equipment(slot: String) -> void:
	var res := _pc.evolve_equipment(slot)
	_handle_simple_ui_result(res, "装备进化成功！", "装备进化失败")


func _on_orb_equip(orb_index: int, orb_id: String) -> void:
	var res := _pc.equip_orb(orb_index, orb_id)
	_handle_simple_ui_result(res, "宝珠已镶入！", "宝珠镶入失败")


func _on_orb_decompose(orb_index: int) -> void:
	var res := _pc.decompose_orb(orb_index)
	_handle_simple_ui_result(res, "宝珠已分解为强化石！", "宝珠分解失败")


func _on_tianchi_elixir() -> void:
	var res := _pc.use_tianchi_elixir()
	_handle_simple_ui_result(res, "天池神丹生效！", "服用失败")


func _on_repurchase(rep_index: int) -> void:
	var res := _pc.repurchase_item(rep_index)
	_handle_simple_ui_result(res, "复购成功！", "复购失败")


func _on_pouch_deposit(inv_index: int) -> void:
	var res := _pc.move_to_pouch(inv_index)
	_handle_simple_ui_result(res, "已存入独立行囊！", "存入失败")


func _on_pouch_withdraw(pouch_index: int) -> void:
	var res := _pc.move_from_pouch(pouch_index)
	_handle_simple_ui_result(res, "已从行囊取回！", "取回失败")


func _on_tuling_save() -> void:
	var p := _player.global_position
	var res := _pc.save_tuling_slot(_current_map_id, _map_display_name(_current_map_id), [p.x, p.y, p.z], _player.rotation.y)
	_handle_simple_ui_result(res, "已记录当前坐标到土灵符！", "记录失败")


func _on_tuling_teleport(slot_index: int) -> void:
	if slot_index < 0 or slot_index >= _pc.tuling_slots.size():
		_ui.show_toast("土灵符记录无效")
		return
	var ts: Dictionary = _pc.tuling_slots[slot_index]
	var target_map := str(ts.get("map_id", "xuanbo_world"))
	if target_map != _current_map_id:
		_travel_to_map(target_map)
	var pos: Array = ts.get("position", [0.0, 0.0, 12.0])
	if pos.size() >= 3:
		_player.global_position = Vector3(float(pos[0]), float(pos[1]), float(pos[2]))
		_sync_pc_location()
	_ui.close_panel()
	_ui.show_toast("土灵符传送至 %s！" % _map_display_name(_current_map_id))


func _on_tuling_remove(slot_index: int) -> void:
	var res := _pc.remove_tuling_slot(slot_index)
	_handle_simple_ui_result(res, "已删除土灵符记录。", "删除失败")


func _handle_simple_ui_result(res: Dictionary, ok_msg: String, fail_msg: String) -> void:
	if res.get("ok", false):
		_play_sfx("ui_confirm")
		_save_progress(false)
		_ui.show_toast(ok_msg)
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(str(res.get("error", fail_msg)))


func apply_runtime_settings(settings: Dictionary) -> void:
	if settings.has("camera_distance"):
		camera_distance = float(settings["camera_distance"])
		_update_camera()
	if _ui != null:
		_ui.show_toast("系统设置已热更新（镜头 %.0f 米）" % camera_distance)


func _build_spirit_pet() -> void:
	_pet_node = Node3D.new()
	_pet_node.name = "SpiritPet"
	if DisplayServer.get_name() != "headless":
		var scene := load(WOLF_MODEL_PATH) as PackedScene
		if scene != null:
			var model := scene.instantiate() as Node3D
			if model != null:
				model.scale = Vector3.ONE * 0.48
				_pet_node.add_child(model)
	var lbl := Label3D.new()
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.text = "苍狼灵宠"
	lbl.font = _cached_font if _cached_font != null else (load(FONT_PATH) as Font)
	lbl.font_size = 28
	lbl.modulate = Color("#8ef0d0")
	lbl.position = Vector3(0.0, 1.35, 0.0)
	_pet_node.add_child(lbl)
	_pet_node.visible = false
	add_child(_pet_node)


func _sync_spirit_pet_visual() -> void:
	if _pet_node == null or _pc == null:
		return
	var active := bool(_pc.spirit_pet.get("unlocked", false)) and bool(_pc.spirit_pet.get("active", false))
	_pet_node.visible = active
	if active and _player != null:
		_pet_node.global_position = _player.global_position + Vector3(1.4, 0.0, 1.0)


func _update_spirit_pet_follow(delta: float) -> void:
	if _pet_node == null or not _pet_node.visible or _player == null:
		return
	var target_pos := _player.global_position + Vector3(1.3, 0.0, 0.9)
	_pet_node.global_position = _pet_node.global_position.lerp(target_pos, clampf(delta * 5.0, 0.0, 1.0))


func _collect_gather_node(g: Dictionary) -> void:
	var item_id: String = str(g["item_id"])
	_pc.add_item(item_id, 1)
	g["cooling"] = true
	g["cooldown"] = 10.0
	g["node"].visible = false
	_play_sfx("pickup")
	var item_name := str(PlayableCharacter.ITEM_CATALOG.get(item_id, {}).get("name", item_id))
	_ui.show_toast("采集成功：获得 %s ×1" % item_name)
	_ui.add_log("野外采集：%s ×1。" % item_name)


func _update_gather_nodes(delta: float) -> void:
	for g: Dictionary in _gather_nodes:
		if bool(g.get("cooling", false)):
			g["cooldown"] = float(g["cooldown"]) - delta
			if float(g["cooldown"]) <= 0.0:
				g["cooling"] = false
				g["node"].visible = true


func _update_training_trial(delta: float) -> void:
	if _current_map_id != "training_trial":
		return
	_trial_timer -= delta
	if _trial_timer <= 0.0:
		_finish_training_trial()
		_travel_to_map("xuanbo_world")


func _finish_training_trial() -> void:
	if _trial_kills <= 0:
		return
	var bonus_silver := _trial_kills * 50
	var bonus_xp := _trial_kills * 40
	_pc.silver += bonus_silver
	_pc.grant_xp(bonus_xp)
	if _trial_kills > _pc.training_gate_best_kills:
		_pc.training_gate_best_kills = _trial_kills
	_play_sfx("level_up")
	if _ui != null:
		_ui.show_toast("修炼之门结算：击杀 %d 只，奖励 %d 两 + %d 经验！" % [_trial_kills, bonus_silver, bonus_xp], 3.8)
		_ui.add_log("修炼之门结算：击杀 %d，奖励 %d 两 + %d 经验。" % [_trial_kills, bonus_silver, bonus_xp])
	_trial_kills = 0


func _spawn_gather_node(title: String, item_id: String, pos: Vector3, color: Color) -> void:
	var node := Node3D.new()
	node.position = pos
	if DisplayServer.get_name() != "headless":
		var mesh_inst := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.25
		cyl.bottom_radius = 0.38
		cyl.height = 0.55
		mesh_inst.mesh = cyl
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 0.7
		mesh_inst.material_override = mat
		mesh_inst.position.y = 0.28
		node.add_child(mesh_inst)
	var lbl := Label3D.new()
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.text = "%s\n[F 采集]" % title
	lbl.font = _cached_font if _cached_font != null else (load(FONT_PATH) as Font)
	lbl.font_size = 32
	lbl.modulate = color.lightened(0.35)
	lbl.position = Vector3(0.0, 1.35, 0.0)
	node.add_child(lbl)
	_map_content_root.add_child(node)
	_gather_nodes.append({"title": title, "item_id": item_id, "node": node, "cooling": false, "cooldown": 0.0})


func _map_display_name(map_id: String) -> String:
	if _official_map_names.has(map_id):
		return str(_official_map_names[map_id])
	match map_id:
		"qianzhu_ridge": return "千竹岭"
		"boss_sanctum": return "秘境首领殿"
		"training_trial": return "修炼之门"
		"liuzheng_pass": return "柳正关"
		_: return "泫勃派"


func _travel_to_map(target_map_id: String) -> void:
	var is_known := target_map_id in ["xuanbo_world", "qianzhu_ridge", "boss_sanctum", "training_trial", "liuzheng_pass"] or _official_map_names.has(target_map_id)
	if not is_known or target_map_id == _current_map_id:
		return
	if _current_map_id == "training_trial":
		_finish_training_trial()
	_current_map_id = target_map_id
	_load_map_contents(_current_map_id)
	_player.global_position = Vector3(0.0, 0.0, 12.0)
	_has_move_destination = false
	_selected_monster_index = -1
	_sync_pc_location()
	_play_sfx("ui_confirm")
	if _ui != null:
		_ui.close_panel()
		var map_cn := _map_display_name(_current_map_id)
		_ui.show_toast("已进入 %s" % map_cn, 2.8)
		_ui.add_log("传送至 %s。" % map_cn)


func _load_map_contents(map_id: String) -> void:
	_cast = {}
	_projectiles.clear()
	_npcs.clear()
	_monsters.clear()
	_portals.clear()
	_gather_nodes.clear()
	for drop: Dictionary in _loot_drops:
		if drop.get("node") != null:
			drop["node"].queue_free()
	_loot_drops.clear()
	for child: Node in _map_content_root.get_children():
		child.queue_free()
	if map_id == "training_trial":
		_trial_timer = 60.0
		_trial_kills = 0
		_spawn_monster("试炼竹妖", BAMBOO_BEAST_MODEL_PATH, Vector3(-5.0, 0.0, -8.0), 85, 11, 60, 45, "material_enhance_stone", 3)
		_spawn_monster("试炼竹妖", BAMBOO_BEAST_MODEL_PATH, Vector3(5.0, 0.0, -8.0), 85, 11, 60, 45, "gather_spirit_herb", 3)
		_spawn_monster("试炼恶狼", WOLF_MODEL_PATH, Vector3(-4.0, 0.0, -16.0), 110, 14, 80, 60, "stone_diamond", 4)
		_spawn_monster("试炼恶狼", WOLF_MODEL_PATH, Vector3(4.0, 0.0, -16.0), 110, 14, 80, 60, "stone_cold_jade", 4)
		_spawn_portal("退出修炼之门", "xuanbo_world", Vector3(0.0, 0.0, 16.0))
	elif map_id == "boss_sanctum":
		_spawn_monster("玄冥魔将", WOLF_MODEL_PATH, Vector3(0.0, 0.0, -16.0), 420, 26, 320, 350, "weapon_sword_xuanming", 12, 12, true)
		_spawn_portal("返回千竹岭", "qianzhu_ridge", Vector3(0.0, 0.0, 16.0))
	elif map_id == "qianzhu_ridge":
		_spawn_npc("凌云（千竹守卫）", "npc_qianzhu", Vector3(-4.0, 0.0, 10.0), CAO_BIN_MODEL_PATH, Color("#77d3b1"))
		_spawn_monster("竹林巨兽", BAMBOO_BEAST_MODEL_PATH, Vector3(-6.5, 0.0, -12.0), 150, 18, 110, 80, "material_enhance_stone", 5)
		_spawn_monster("竹林巨兽", BAMBOO_BEAST_MODEL_PATH, Vector3(6.5, 0.0, -15.0), 150, 18, 110, 85, "loot_bamboo_core", 5)
		_spawn_monster("苍狼王", WOLF_MODEL_PATH, Vector3(-4.5, 0.0, -24.0), 190, 22, 150, 110, "material_enhance_stone", 6, 3)
		_spawn_monster("苍狼王", WOLF_MODEL_PATH, Vector3(5.5, 0.0, -26.0), 190, 22, 150, 120, "material_enhance_stone", 6, 3)
		_spawn_gather_node("玄铁矿脉", "gather_iron_ore", Vector3(-10.0, 0.0, -6.0), Color("#7f8fa6"))
		_spawn_gather_node("玄铁矿脉", "gather_iron_ore", Vector3(10.0, 0.0, -18.0), Color("#7f8fa6"))
		_spawn_gather_node("灵草丛", "gather_spirit_herb", Vector3(-9.0, 0.0, -18.0), Color("#2ed573"))
		_spawn_portal("返回泫勃派", "xuanbo_world", Vector3(0.0, 0.0, 16.0))
		_spawn_portal("秘境首领殿", "boss_sanctum", Vector3(0.0, 0.0, -32.0))
	elif map_id == "liuzheng_pass":
		_spawn_npc("银娇龙（行脚补给）", "npc_shop", Vector3(-4.5, 0.0, 10.0), CAO_BIN_MODEL_PATH, Color("#e8c373"))
		_spawn_npc("卫青（柳正守卫）", "npc_liuzheng", Vector3(4.5, 0.0, 10.0), CAO_BIN_MODEL_PATH, Color("#e88c73"))
		_spawn_monster("血狼妖", WOLF_MODEL_PATH, Vector3(-6.0, 0.0, -10.0), 240, 26, 185, 140, "ring_liuzheng_blood", 8)
		_spawn_monster("铁甲竹魔", BAMBOO_BEAST_MODEL_PATH, Vector3(6.0, 0.0, -12.0), 280, 28, 210, 155, "armor_liuzheng_plate", 9)
		_spawn_monster("铁甲竹魔", BAMBOO_BEAST_MODEL_PATH, Vector3(-5.0, 0.0, -22.0), 280, 28, 210, 155, "stone_cold_jade", 9)
		_spawn_monster("柳正镇关兽", WOLF_MODEL_PATH, Vector3(0.0, 0.0, -26.0), 360, 32, 280, 220, "material_luck_charm", 10, 12, true)
		_spawn_gather_node("玄铁矿脉", "gather_iron_ore", Vector3(-10.0, 0.0, -6.0), Color("#7f8fa6"))
		_spawn_gather_node("灵草丛", "gather_spirit_herb", Vector3(10.0, 0.0, -6.0), Color("#2ed573"))
		_spawn_portal("返回泫勃派", "xuanbo_world", Vector3(0.0, 0.0, 16.0))
		_spawn_portal("前往千竹岭", "qianzhu_ridge", Vector3(8.5, 0.0, 12.0))
		_spawn_portal("秘境首领殿", "boss_sanctum", Vector3(0.0, 0.0, -32.0))
	elif map_id != "xuanbo_world" and _official_map_names.has(map_id):
		var map_cn := str(_official_map_names[map_id])
		var is_training := map_id.begins_with("training_")
		var tier := 2 if is_training else 3
		var reward_level: int = PlayableCharacter.MARTIAL.rooms[map_id] if is_training else tier * 4
		_spawn_npc("行脚补给", "shop", Vector3(-4.5, 0.0, 10.0), CAO_BIN_MODEL_PATH, Color("#e8c373"))
		if map_id == "nanlin_forest":
			_spawn_npc("月宫姮娥（升天初始化）", "reset_vendor", Vector3(4.5, 0, 10), CAO_BIN_MODEL_PATH, Color("#efcf81"))
		_spawn_monster("%s巡守" % map_cn, WOLF_MODEL_PATH, Vector3(-6.0, 0.0, -10.0), 180 * tier, 16 * tier, 140 * tier, 90 * tier, "material_enhance_stone", reward_level)
		_spawn_monster("%s巨兽" % map_cn, BAMBOO_BEAST_MODEL_PATH, Vector3(6.0, 0.0, -14.0), 210 * tier, 18 * tier, 165 * tier, 110 * tier, "material_fire_stone", reward_level, 3)
		var boss: Dictionary = REGION_BOSSES.get(map_id, {"name": "%s头领" % map_cn, "level": reward_level})
		_spawn_monster(boss.name, WOLF_MODEL_PATH, Vector3(0.0, 0.0, -24.0), 320 * tier, 24 * tier, 250 * tier, 180 * tier, "orb_attack_t1", boss.level, 12, true)
		_spawn_gather_node("玄铁矿脉", "gather_iron_ore", Vector3(-10.0, 0.0, -6.0), Color("#7f8fa6"))
		_spawn_gather_node("灵草丛", "gather_spirit_herb", Vector3(10.0, 0.0, -6.0), Color("#2ed573"))
		_spawn_portal("返回泫勃派", "xuanbo_world", Vector3(0.0, 0.0, 16.0))
	else:
		_build_npcs()
		_build_monsters()
		_spawn_gather_node("灵草丛", "gather_spirit_herb", Vector3(-10.0, 0.0, -6.0), Color("#2ed573"))
		_spawn_gather_node("翠竹林", "gather_bamboo_shoot", Vector3(10.0, 0.0, -6.0), Color("#7bed9f"))
		_spawn_gather_node("玄铁矿", "gather_iron_ore", Vector3(-10.5, 0.0, -16.0), Color("#7f8fa6"))
		_spawn_portal("前往千竹岭", "qianzhu_ridge", Vector3(0.0, 0.0, -32.0))
		_spawn_portal("前往柳正关", "liuzheng_pass", Vector3(-9.5, 0.0, 12.0))
		_spawn_portal("修炼之门", "training_trial", Vector3(9.5, 0.0, 12.0))


func _spawn_portal(title: String, target_map_id: String, pos: Vector3) -> void:
	var portal := Node3D.new()
	portal.position = pos
	if DisplayServer.get_name() != "headless":
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 1.2
		torus.outer_radius = 1.5
		ring.mesh = torus
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("#77d3b1")
		mat.emission_enabled = true
		mat.emission = Color("#48e5b5")
		mat.emission_energy_multiplier = 2.0
		ring.material_override = mat
		ring.position.y = 0.1
		portal.add_child(ring)
	var lbl := Label3D.new()
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.text = "%s\n[F 传送]" % title
	lbl.font = _cached_font if _cached_font != null else (load(FONT_PATH) as Font)
	lbl.font_size = 38
	lbl.modulate = Color("#8ef0d0")
	lbl.position = Vector3(0.0, 2.2, 0.0)
	portal.add_child(lbl)
	_map_content_root.add_child(portal)
	_portals.append({"title": title, "target_map_id": target_map_id, "node": portal, "label": lbl})


func _spawn_damage_number(world_pos: Vector3, damage: int, is_crit: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var lbl := Label3D.new()
	lbl.text = "暴击 -%d" % damage if is_crit else "-%d" % damage
	lbl.font = _cached_font if _cached_font != null else (load(FONT_PATH) as Font)
	lbl.font_size = 46 if is_crit else 36
	lbl.modulate = Color("#ffd166") if is_crit else Color("#ff7f6e")
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(lbl)
	lbl.global_position = world_pos
	var tween := create_tween()
	tween.tween_property(lbl, "global_position:y", world_pos.y + 1.1, 0.65)
	tween.parallel().tween_property(lbl, "modulate:a", 0.0, 0.65)
	tween.tween_callback(lbl.queue_free)


func _refresh_hud() -> void:
	if _ui == null or _pc == null:
		return
	var in_safe := _player.global_position.z >= SAFE_ZONE_Z
	_update_bgm(in_safe)
	var zone_text := ""
	if _current_map_id == "training_trial":
		zone_text = "修炼之门 · 剩余 %.0f 秒 · 击杀 %d" % [_trial_timer, _trial_kills]
	elif _current_map_id == "qianzhu_ridge":
		zone_text = "千竹岭 · 营地安全区" if in_safe else "千竹岭 · 深林险地"
	elif _current_map_id == "boss_sanctum":
		zone_text = "秘境首领殿 · 入口安全区" if in_safe else "秘境首领殿 · 首领祭坛"
	elif _current_map_id == "liuzheng_pass":
		zone_text = "柳正关 · 关隘安全区" if in_safe else "柳正关 · 高阶妖兽区"
	else:
		zone_text = "泫勃派 · 城区安全区" if in_safe else "泫勃派 · 郊外演武林"
	var target_info := {}
	if _selected_monster_index >= 0 and _selected_monster_index < _monsters.size():
		var m := _monsters[_selected_monster_index]
		if m["hp"] > 0:
			target_info = {"name": m["name"], "hp": m["hp"], "max_hp": m["max_hp"]}
	_ui.update_hud(_pc, zone_text, _skill_cooldown(_pc.skill), target_info, _skill_cooldown(_pc.skill_2), _skill_cooldown(_pc.skill_3), _skill_cooldown(_pc.skill_4))


func _begin_dodge() -> void:
	if _dodge_timer > 0.0 or not _cast.is_empty():
		return
	var input_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if input_vec.length_squared() > 0.0:
		_dodge_dir = (Basis(Vector3.UP, _camera_yaw) * Vector3(input_vec.x, 0.0, input_vec.y)).normalized()
	elif _player_visual != null:
		_dodge_dir = -_player_visual.global_basis.z.normalized()
	else:
		_dodge_dir = Vector3.FORWARD
	_dodge_timer = DODGE_DURATION
	_action_anim_timer = 0.25
	_play_action_animation(&"Dodge", &"Run")


func _face_direction(direction: Vector3) -> void:
	if direction.length_squared() > 0.0001 and _player_visual != null:
		_player_visual.rotation.y = atan2(-direction.x, -direction.z)


func _update_player_animation(moving: bool) -> void:
	if _player_animation == null or _action_anim_timer > 0.0:
		return
	var next_anim: StringName = &"Idle"
	if moving:
		next_anim = &"Run" if Input.is_action_pressed("run") else &"Walk"
	if _player_anim_name != next_anim and _player_animation.has_animation(next_anim):
		_player_animation.play(next_anim)
		_player_anim_name = next_anim


func _play_action_animation(primary: StringName, fallback: StringName) -> void:
	if _player_animation == null:
		return
	var chosen := primary if _player_animation.has_animation(primary) else fallback
	if _player_animation.has_animation(chosen):
		_player_animation.play(chosen)
		_player_anim_name = chosen


func _flash_weapon_edge() -> void:
	if _weapon_edge_material == null:
		return
	if _weapon_glow_tween != null:
		_weapon_glow_tween.kill()
	var base_energy := 0.65 + float(_pc.equipment_enhance.get("weapon", 0)) * 0.45
	_weapon_edge_material.emission_energy_multiplier = base_energy + 2.2
	_weapon_glow_tween = create_tween()
	_weapon_glow_tween.tween_property(_weapon_edge_material, "emission_energy_multiplier", base_energy, 0.35)


func _sync_weapon_visual() -> void:
	if _pc == null or _weapon_edge_material == null:
		return
	var class_id: String = str(_pc.identity.get("class_id", "sword"))
	var weapon_id: String = str(_pc.equipment.get("weapon", "weapon_sword_wood"))
	var enhance_lv := int(_pc.equipment_enhance.get("weapon", 0))
	if _weapon_mesh != null:
		match class_id:
			"blade", "han_feiguan":
				_weapon_mesh.scale = Vector3(1.55, 1.0, 1.15)
			"spear", "lu_fenglang":
				_weapon_mesh.scale = Vector3(0.85, 1.45, 0.85)
			"archer", "assassin":
				_weapon_mesh.scale = Vector3(0.75, 0.85, 0.75)
			_:
				_weapon_mesh.scale = Vector3.ONE
	var class_edge := Color("#36efc0")
	var class_blade := Color("#4a3d2f")
	match class_id:
		"blade", "han_feiguan":
			class_edge = Color("#ff9f43")
			class_blade = Color("#5c3a21")
		"spear", "lu_fenglang":
			class_edge = Color("#ff5e57")
			class_blade = Color("#632b2b")
		"physician", "musician":
			class_edge = Color("#2ed573")
			class_blade = Color("#2e5945")
		"archer", "mei_liuzhen":
			class_edge = Color("#48dbfb")
			class_blade = Color("#2c4c5e")
		"assassin", "zhen_fengbai":
			class_edge = Color("#c56cf0")
			class_blade = Color("#3a284f")
		"fighter":
			class_edge = Color("#ffdd59")
			class_blade = Color("#5e4d23")
		"tan_hualing":
			class_edge = Color("#70a1ff")
			class_blade = Color("#2c3f63")
		"dongling_shennv":
			class_edge = Color("#f8efb2")
			class_blade = Color("#5e5638")
	if _weapon_blade_material != null:
		_weapon_blade_material.albedo_color = (
			Color("#ffdf73") if weapon_id == "weapon_sword_true_xuanming"
			else (Color("#b88cff") if weapon_id == "weapon_sword_xuanming"
			else (Color("#8ab4b0") if weapon_id == "weapon_sword_iron" else class_blade))
		)
		_weapon_blade_material.emission_energy_multiplier = 0.25 + float(enhance_lv) * 0.18
	_weapon_edge_material.emission = (
		Color("#fff3a1") if weapon_id == "weapon_sword_true_xuanming"
		else (Color("#c77dff") if weapon_id == "weapon_sword_xuanming"
		else (Color("#ffd97d") if enhance_lv >= 4 else (Color("#66ffd6") if weapon_id == "weapon_sword_iron" and class_id == "sword" else class_edge)))
	)
	_weapon_edge_material.emission_energy_multiplier = 0.65 + float(enhance_lv) * 0.45
	_sync_class_weapon_addon(class_id, class_edge)


func _sync_class_weapon_addon(class_id: String, class_edge: Color) -> void:
	if _weapon_mesh == null:
		return
	var old_addon := _weapon_mesh.get_node_or_null("ClassWeaponAddon")
	if old_addon != null:
		old_addon.queue_free()
	var addon := Node3D.new()
	addon.name = "ClassWeaponAddon"
	var mat := _make_vfx_material(class_edge, 1.3)
	if class_id in ["blade", "han_feiguan", "fighter"]:
		# 刀客：加厚宽背重刀刃饰片
		var spine := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.08, 0.72, 0.18)
		spine.mesh = box
		spine.position = Vector3(0.04, 0.42, 0.0)
		spine.material_override = mat
		addon.add_child(spine)
	elif class_id in ["spear", "lu_fenglang"]:
		# 枪客：长枪尖刺枪头与枪缨环
		var tip := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.005
		cone.bottom_radius = 0.06
		cone.height = 0.42
		tip.mesh = cone
		tip.position = Vector3(0.0, 0.92, 0.0)
		tip.material_override = mat
		addon.add_child(tip)
	elif class_id in ["physician", "dongling_shennv", "musician"]:
		# 医师：法杖顶端悬浮灵珠
		var orb := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.09
		sphere.height = 0.18
		orb.mesh = sphere
		orb.position = Vector3(0.0, 0.82, 0.0)
		orb.material_override = mat
		addon.add_child(orb)
	else:
		# 剑客：剑柄护手灵光环
		var guard := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.05
		torus.outer_radius = 0.09
		guard.mesh = torus
		guard.position = Vector3(0.0, 0.14, 0.0)
		guard.material_override = mat
		addon.add_child(guard)
	_weapon_mesh.add_child(addon)


func _animate_monster_hit(m: Dictionary) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var visual: Node3D = m.get("visual")
	if visual == null:
		return
	var tween := create_tween()
	tween.tween_property(visual, "scale", Vector3(1.12, 0.88, 1.12), 0.08)
	tween.tween_property(visual, "scale", Vector3.ONE, 0.12)


func _build_target_ring() -> void:
	_target_ring = MeshInstance3D.new()
	_target_ring.name = "TargetRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.85
	torus.outer_radius = 1.02
	_target_ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#ff7f6e")
	mat.emission_enabled = true
	mat.emission = Color("#ff5c47")
	mat.emission_energy_multiplier = 1.6
	_target_ring.material_override = mat
	_target_ring.visible = false
	add_child(_target_ring)


func _update_target_ring() -> void:
	if _target_ring == null:
		return
	if _selected_monster_index >= 0 and _selected_monster_index < _monsters.size():
		var m := _monsters[_selected_monster_index]
		if m["hp"] > 0:
			var pos: Vector3 = m["body"].global_position
			_target_ring.global_position = Vector3(pos.x, 0.06, pos.z)
			_target_ring.visible = true
			return
	_target_ring.visible = false


func _spawn_sword_aura(target_pos: Vector3, tier: int = 1) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var class_id: String = str(_pc.identity.get("class_id", "sword"))
	var aura_color := _class_aura_color(class_id)
	var mat := _make_vfx_material(aura_color, 2.2 + float(tier) * 0.35)
	var root := Node3D.new()
	var start_pos := _player.global_position + Vector3(0.0, 1.0, 0.0)
	root.global_position = start_pos
	var dir := target_pos - _player.global_position
	dir.y = 0.0
	var yaw := atan2(dir.x, dir.z) if dir.length_squared() > 0.001 else 0.0
	root.rotation.y = yaw

	if class_id in ["spear", "lu_fenglang"]:
		# 枪客：赤红穿刺枪芒（尖锥突刺 + 环绕气旋）
		var lance := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.02
		cone.bottom_radius = 0.22 + float(tier) * 0.03
		cone.height = 1.9 + float(tier) * 0.25
		lance.mesh = cone
		lance.rotation_degrees.x = 90.0
		lance.material_override = mat
		root.add_child(lance)
		_spawn_vfx_ring(target_pos, aura_color, 1.4 + float(tier) * 0.35, 0.28)
	elif class_id in ["blade", "han_feiguan", "fighter"]:
		# 刀客/格斗家：厚重裂地刀罡 + 震地冲击波环
		var cleave := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(2.4 + float(tier) * 0.3, 0.22, 0.72)
		cleave.mesh = box
		cleave.rotation_degrees.z = -14.0
		cleave.material_override = mat
		root.add_child(cleave)
		_spawn_vfx_ring(target_pos, aura_color, 2.2 + float(tier) * 0.5, 0.34)
	elif class_id in ["physician", "dongling_shennv", "musician"]:
		# 医师/乐师：翠绿莲华法球 + 脚下治愈光柱与扩散法阵
		var orb := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.32 + float(tier) * 0.06
		sphere.height = sphere.radius * 2.0
		orb.mesh = sphere
		orb.material_override = mat
		root.add_child(orb)
		_spawn_heal_pillar(_player.global_position, aura_color, tier)
		_spawn_vfx_ring(target_pos, aura_color, 1.8 + float(tier) * 0.4, 0.32)
	else:
		# 剑客/刺客/弓手等：交叉双道剑气飞刃 / 疾影箭矢
		var primary := MeshInstance3D.new()
		var box := BoxMesh.new()
		if class_id in ["archer", "mei_liuzhen"]:
			box.size = Vector3(0.24, 0.16, 1.65 + float(tier) * 0.2)
		else:
			box.size = Vector3(1.6 + float(tier) * 0.25, 0.14, 0.5)
		primary.mesh = box
		primary.material_override = mat
		root.add_child(primary)
		if not class_id in ["archer", "mei_liuzhen"]:
			var secondary := MeshInstance3D.new()
			secondary.mesh = box
			secondary.rotation_degrees.z = 26.0
			secondary.material_override = mat
			root.add_child(secondary)
		if tier >= 2:
			_spawn_vfx_ring(target_pos, aura_color, 1.7 + float(tier) * 0.4, 0.3)

	add_child(root)
	var tween := create_tween()
	tween.tween_property(root, "global_position", target_pos + Vector3(0.0, 1.0, 0.0), 0.22)
	tween.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.24)
	tween.tween_callback(root.queue_free)


func _class_aura_color(class_id: String) -> Color:
	match class_id:
		"blade", "han_feiguan": return Color("#ff9f43")
		"spear", "lu_fenglang": return Color("#ff5e57")
		"physician", "musician": return Color("#2ed573")
		"archer", "mei_liuzhen": return Color("#48dbfb")
		"assassin", "zhen_fengbai": return Color("#c56cf0")
		"fighter": return Color("#ffdd59")
		"tan_hualing": return Color("#70a1ff")
		"dongling_shennv": return Color("#f8efb2")
		_: return Color("#54e6b8")


func _make_vfx_material(aura_color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = aura_color.lightened(0.2)
	mat.emission_enabled = true
	mat.emission = aura_color
	mat.emission_energy_multiplier = energy
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat


func _spawn_vfx_ring(center: Vector3, aura_color: Color, target_radius: float, duration: float) -> void:
	var ring := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 0.08
	ring.mesh = cyl
	var mat := _make_vfx_material(aura_color, 1.9)
	mat.albedo_color.a = 0.72
	ring.material_override = mat
	ring.global_position = Vector3(center.x, 0.12, center.z)
	ring.scale = Vector3(0.35, 1.0, 0.35)
	add_child(ring)
	var tween := create_tween()
	tween.tween_property(ring, "scale", Vector3(target_radius, 1.0, target_radius), duration)
	tween.parallel().tween_property(mat, "albedo_color:a", 0.0, duration)
	tween.tween_callback(ring.queue_free)


func _spawn_heal_pillar(center: Vector3, aura_color: Color, tier: int) -> void:
	var pillar := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.65 + float(tier) * 0.1
	cyl.bottom_radius = 0.85 + float(tier) * 0.1
	cyl.height = 2.4
	pillar.mesh = cyl
	var mat := _make_vfx_material(aura_color, 1.6)
	mat.albedo_color.a = 0.42
	pillar.material_override = mat
	pillar.global_position = Vector3(center.x, 1.2, center.z)
	add_child(pillar)
	var tween := create_tween()
	tween.tween_property(pillar, "scale", Vector3(1.35, 1.25, 1.35), 0.35)
	tween.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.35)
	tween.tween_callback(pillar.queue_free)


func _spawn_loot_drop(pos: Vector3, silver_amount: int, item_id: String) -> void:
	var drop_node := Node3D.new()
	drop_node.position = Vector3(pos.x, 0.35, pos.z)
	if DisplayServer.get_name() != "headless":
		var mesh_inst := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.45, 0.35, 0.45)
		mesh_inst.mesh = box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("#e0b858")
		mat.emission_enabled = true
		mat.emission = Color("#d9a938")
		mat.emission_energy_multiplier = 0.8
		mesh_inst.material_override = mat
		drop_node.add_child(mesh_inst)
	add_child(drop_node)
	_loot_drops.append({"node": drop_node, "silver": silver_amount, "item_id": item_id})


func _build_ui() -> void:
	_ui = WORLD_UI_SCRIPT.new()
	_ui.name = "WorldUI"
	_ui.panel_action_requested.connect(func(action_id: String): _ui.open_panel(action_id, _pc))
	_ui.save_requested.connect(_save_progress.bind(true))
	_ui.settings_requested.connect(settings_requested.emit)
	_ui.exit_requested.connect(func():
		_save_progress(false)
		exit_requested.emit()
	)
	_ui.qigong_allocate_requested.connect(_on_qigong_allocate)
	_ui.qigong_training_requested.connect(_on_qigong_training)
	_ui.item_use_requested.connect(_on_use_item)
	_ui.item_equip_requested.connect(_on_equip_item)
	_ui.item_discard_requested.connect(_on_discard_item)
	_ui.quest_accept_requested.connect(_on_quest_accept)
	_ui.quest_turn_in_requested.connect(_on_quest_turn_in)
	_ui.shop_buy_requested.connect(_on_shop_buy)
	_ui.shop_sell_requested.connect(_on_shop_sell)
	_ui.enhance_requested.connect(_on_enhance_requested.bind(false))
	_ui.enhance_with_charm_requested.connect(_on_enhance_requested.bind(true))
	_ui.socket_gem_requested.connect(_on_socket_gem)
	_ui.unsocket_gems_requested.connect(_on_unsocket_gems)
	_ui.return_to_town_requested.connect(_return_to_town)
	_ui.advance_rank_requested.connect(_on_advance_rank)
	_ui.advance_rank_2_requested.connect(_on_advance_rank_2)
	_ui.advance_rank_3_requested.connect(_on_advance_rank_3)
	_ui.advance_rank_4_requested.connect(_on_advance_rank_4)
	_ui.advance_higher_rank_requested.connect(_on_advance_higher_rank)
	_ui.promote_weapon_true_requested.connect(_on_promote_weapon_true)
	_ui.seal_enhance_requested.connect(_on_seal_enhance)
	_ui.apply_enhance_requested.connect(_on_apply_enhance)
	_ui.warehouse_deposit_silver_requested.connect(_on_warehouse_deposit_silver)
	_ui.warehouse_withdraw_silver_requested.connect(_on_warehouse_withdraw_silver)
	_ui.warehouse_deposit_item_requested.connect(_on_warehouse_deposit_item)
	_ui.warehouse_withdraw_item_requested.connect(_on_warehouse_withdraw_item)
	_ui.hotbar_action_requested.connect(_on_hotbar_action)
	_ui.train_skill_requested.connect(_on_train_skill)
	_ui.ascension_exchange_requested.connect(_on_ascension_exchange)
	_ui.ascension_reset_requested.connect(func(quote: Dictionary): _on_ascension_exchange("reset", 1, "", quote))
	_ui.assign_skill_requested.connect(_on_assign_skill)
	_ui.bounty_accept_requested.connect(_on_bounty_accept)
	_ui.bounty_turn_in_requested.connect(_on_bounty_turn_in)
	_ui.qianzhu_accept_requested.connect(_on_qianzhu_accept)
	_ui.qianzhu_turn_in_requested.connect(_on_qianzhu_turn_in)
	_ui.liuzheng_accept_requested.connect(_on_liuzheng_accept)
	_ui.liuzheng_turn_in_requested.connect(_on_liuzheng_turn_in)
	_ui.map_travel_requested.connect(_travel_to_map)
	_ui.sect_join_requested.connect(_on_sect_join)
	_ui.daily_practice_accept_requested.connect(_on_daily_practice_accept)
	_ui.daily_practice_turn_in_requested.connect(_on_daily_practice_turn_in)
	_ui.sect_redeem_requested.connect(_on_sect_redeem)
	_ui.craft_recipe_requested.connect(_on_craft_recipe)
	_ui.pet_unlock_requested.connect(_on_pet_unlock)
	_ui.pet_toggle_requested.connect(_on_pet_toggle)
	_ui.pet_ride_requested.connect(_on_pet_ride)
	_ui.achievement_claim_requested.connect(_on_achievement_claim)
	_ui.chat_message_submitted.connect(_on_chat_message_submitted)
	_ui.customization_apply_requested.connect(_on_customization_apply)
	_ui.customization_clear_overrides_requested.connect(_on_customization_clear_overrides)
	_ui.customization_import_requested.connect(_on_customization_import)
	_lan_manager = TradeSession.new()
	_lan_manager.name = "LanSessionManager"
	add_child(_lan_manager)
	_lan_manager.setup(_pc, _save_progress.bind(false), _trade_presence)
	_ui.trade_session = _lan_manager
	_lan_manager.notice.connect(func(message: String):
		_ui.show_toast(message)
		_ui.add_log(message)
	)
	_lan_manager.trade_updated.connect(func(trade: Dictionary):
		_has_move_destination = false
		_hud_dirty = true
		if not trade.is_empty() and _ui.get_current_panel_id() != "lan":
			_ui.open_panel("lan", _pc)
		elif _ui.get_current_panel_id() == "lan":
			_ui.refresh_open_panel(_pc)
	)
	_lan_manager.roster_changed.connect(func():
		if _ui.get_current_panel_id() == "lan":
			_ui.refresh_open_panel(_pc)
	)
	_lan_manager.member_joined.connect(_on_lan_member_joined)
	_lan_manager.member_left.connect(_on_lan_member_left)
	_lan_manager.member_state_updated.connect(_on_lan_member_state_updated)
	_lan_manager.monster_states_received.connect(_on_lan_monster_states_received)
	_lan_manager.attack_intent_received.connect(_on_lan_attack_intent)
	_lan_manager.shared_rewards_awarded.connect(_on_lan_shared_rewards_awarded)
	_lan_manager.chat_received.connect(func(ch: String, sender: String, txt: String, _is_npc: bool):
		_ui.add_log("[%s] %s：%s" % [ch, sender, txt])
	)
	_lan_manager.connection_rejected.connect(func(reason: String):
		_clear_remote_players()
		_ui.show_toast(reason)
		_ui.add_log("联机提示：%s" % reason)
	)
	_lan_manager.room_left.connect(_clear_remote_players)
	_ui.lan_host_requested.connect(_on_lan_host)
	_ui.lan_join_requested.connect(_on_lan_join)
	_ui.lan_leave_requested.connect(_on_lan_leave)
	_ui.party_create_requested.connect(_on_party_create)
	_ui.party_invite_requested.connect(_on_party_invite)
	_ui.party_leave_requested.connect(_on_party_leave)
	_lan_manager.party_updated.connect(func(_p: Dictionary): _sync_lan_ui_snapshot())
	_lan_manager.member_joined.connect(func(_m: Dictionary): _sync_lan_ui_snapshot())
	_lan_manager.member_left.connect(func(_pid: int): _sync_lan_ui_snapshot())
	_lan_manager.room_created.connect(func(_info: Dictionary): _sync_lan_ui_snapshot())
	_lan_manager.room_left.connect(_sync_lan_ui_snapshot)
	_ui.element_stone_requested.connect(_on_element_stone)
	_ui.awakening_requested.connect(_on_awakening)
	_ui.qiyu_jade_requested.connect(_on_qiyu_jade)
	_ui.evolve_equipment_requested.connect(_on_evolve_equipment)
	_ui.orb_equip_requested.connect(_on_orb_equip)
	_ui.orb_decompose_requested.connect(_on_orb_decompose)
	_ui.tianchi_elixir_requested.connect(_on_tianchi_elixir)
	_ui.repurchase_requested.connect(_on_repurchase)
	_ui.pouch_deposit_requested.connect(_on_pouch_deposit)
	_ui.pouch_withdraw_requested.connect(_on_pouch_withdraw)
	_ui.tuling_save_requested.connect(_on_tuling_save)
	_ui.tuling_teleport_requested.connect(_on_tuling_teleport)
	_ui.tuling_remove_requested.connect(_on_tuling_remove)
	add_child(_ui)


func _build_audio() -> void:
	var sounds := {
		"swing": "res://assets/audio/swing.wav",
		"windup": "res://assets/audio/windup.wav",
		"hit": "res://assets/audio/hit.wav",
		"hurt": "res://assets/audio/hurt.wav",
		"heal": "res://assets/audio/heal.wav",
		"energy": "res://assets/audio/energy.wav",
		"pickup": "res://assets/audio/pickup.wav",
		"level_up": "res://assets/audio/level_up.wav",
		"ui_confirm": "res://assets/audio/ui_confirm.wav",
	}
	for key: String in sounds:
		var stream := load(sounds[key]) as AudioStream
		if stream == null:
			continue
		var player := AudioStreamPlayer.new()
		player.stream = stream
		player.bus = "UI" if key == "ui_confirm" else "SFX"
		if AudioServer.get_bus_index(player.bus) == -1:
			player.bus = "Master"
		add_child(player)
		_audio_players[key] = player

	_bgm_streams["safe"] = load("res://assets/audio/qianzhu_theme.wav") as AudioStream
	_bgm_streams["combat"] = load("res://assets/audio/bamboo_battle.wav") as AudioStream
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.bus = "Music" if AudioServer.get_bus_index("Music") != -1 else "Master"
	add_child(_bgm_player)


func _update_bgm(in_safe_zone: bool) -> void:
	if _bgm_player == null or DisplayServer.get_name() == "headless":
		return
	var next_zone := "safe" if in_safe_zone else "combat"
	if _bgm_zone == next_zone and _bgm_player.playing:
		return
	_bgm_zone = next_zone
	var stream: AudioStream = _bgm_streams.get(next_zone)
	if stream != null:
		_bgm_player.stream = stream
		_bgm_player.play()


func _play_sfx(key: String) -> void:
	var player: AudioStreamPlayer = _audio_players.get(key)
	if player != null and DisplayServer.get_name() != "headless":
		player.play()


func _build_environment() -> void:
	LANDSCAPE.build(self, Vector3(0, 0, SAFE_ZONE_Z), "泫勃北门", 42.5)
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	var mesh_inst := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(86.0, 86.0)
	mesh_inst.mesh = plane
	var shader := load(GROUND_SHADER_PATH) as Shader
	if shader != null:
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("city_plaza", true)
		mesh_inst.material_override = mat
	ground.add_child(mesh_inst)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(86.0, 0.4, 86.0)
	col.shape = box
	col.position.y = -0.2
	ground.add_child(col)
	add_child(ground)

	# Bamboo props in combat zone
	var bamboo_scene := load(BAMBOO_MODEL_PATH) as PackedScene
	if bamboo_scene != null:
		for pos: Vector3 in [
			Vector3(-8.0, 0.0, 0.0), Vector3(8.0, 0.0, 0.0),
			Vector3(-9.1, 0.0, -1.5), Vector3(9.1, 0.0, -1.5),
			Vector3(-14.0, 0.0, -8.0),
			Vector3(14.0, 0.0, -10.0),
			Vector3(-12.0, 0.0, -24.0),
			Vector3(13.0, 0.0, -26.0),
		]:
			var b := bamboo_scene.instantiate() as Node3D
			if b != null:
				b.position = pos
				b.scale = Vector3(0.56, 0.96 + 0.2 * sin(pos.x), 0.56)
				b.rotation.z = 0.09 * cos(pos.x)
				add_child(b)


func _build_player() -> void:
	_player = CharacterBody3D.new()
	_player.name = "Player"
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.65
	col.shape = cap
	col.position.y = 0.9
	_player.add_child(col)

	var model_scene := load(PORTRAIT.MODELS[_pc.identity.appearance.body_type]) as PackedScene
	if model_scene != null:
		_player_visual = model_scene.instantiate() as Node3D
		if _player_visual != null:
			var style := FANG_CHEN_VISUAL_STYLE.apply_to_model(_player_visual)
			if style.get("ok", false):
				_weapon_edge_material = style["edge_material"]
				_weapon_mesh = _player_visual.find_child("Sword", true, false) as MeshInstance3D
				if _weapon_mesh != null:
					_weapon_blade_material = _weapon_mesh.get_surface_override_material(2) as StandardMaterial3D
			_player.add_child(_player_visual)
			_player_animation = _player_visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
			if _player_animation != null and _player_animation.has_animation(&"Idle"):
				_player_animation.play(&"Idle")
				_player_anim_name = &"Idle"
	add_child(_player)

	_camera = Camera3D.new()
	_camera.name = "Camera3D"
	_camera.fov = 48.0
	add_child(_camera)


func _build_npcs() -> void:
	_spawn_npc("泫勃派门主（武功与气功秘籍）", "manual_vendor", Vector3(0, 0, 5), CAO_BIN_MODEL_PATH, Color("#efcf81"))
	_spawn_npc("平十指（长白山参）", "ginseng_vendor", Vector3(0, 0, 17), CAO_BIN_MODEL_PATH, Color("#8ef0d0"))
	_spawn_npc("曹彬（任务）", "npc_quest", Vector3(-4.5, 0.0, 9.5), CAO_BIN_MODEL_PATH, Color("#9fcbb0"))
	_spawn_npc("银娇龙（补给商）", "shop", Vector3(4.5, 0.0, 9.5), CAO_BIN_MODEL_PATH, Color("#e0b858"))
	_spawn_npc("刀剑笑（铁匠）", "blacksmith", Vector3(-6.8, 0.0, 14.0), CAO_BIN_MODEL_PATH, Color("#d98268"))
	_spawn_npc("玄风（门派长老）", "sect", Vector3(6.8, 0.0, 14.0), CAO_BIN_MODEL_PATH, Color("#8ef0d0"))


func _spawn_npc(title: String, panel_id: String, pos: Vector3, model_path: String, label_color: Color) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.45
	cap.height = 1.7
	col.shape = cap
	col.position.y = 0.9
	body.add_child(col)

	var scene := load(model_path) as PackedScene
	if scene != null:
		var visual := scene.instantiate() as Node3D
		if visual != null:
			visual.rotation.y = PI - signf(pos.x) * 0.48
			if panel_id == "shop":
				var clothes := visual.find_child("cao_bin_Body", true, false) as MeshInstance3D
				var cloth := clothes.mesh.surface_get_material(2).duplicate() as StandardMaterial3D
				cloth.albedo_color = Color("#825781")
				clothes.set_surface_override_material(2, cloth)
			body.add_child(visual)
			var anim := visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
			if anim != null and anim.has_animation(&"Idle"):
				anim.play(&"Idle")
	var lbl := Label3D.new()
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.text = "%s\n[F 交互]" % title
	lbl.font = _cached_font if _cached_font != null else (load(FONT_PATH) as Font)
	lbl.font_size = 36
	lbl.modulate = label_color
	lbl.position = Vector3(0.0, 2.35, 0.0)
	body.add_child(lbl)
	_map_content_root.add_child(body)
	_npcs.append({"name": title, "panel_id": panel_id, "body": body, "label": lbl})


func _build_monsters() -> void:
	_spawn_monster("野猪", BOAR_MODEL_PATH, Vector3(-5.5, 0.0, -10.0), 75, 10, 45, 30, "loot_boar_tusk", 1)
	_spawn_monster("野猪", BOAR_MODEL_PATH, Vector3(6.5, 0.0, -14.0), 75, 10, 45, 35, "loot_boar_tusk", 1)
	_spawn_monster("竹林兽", BAMBOO_BEAST_MODEL_PATH, Vector3(-4.0, 0.0, -20.0), 95, 13, 65, 45, "loot_bamboo_core", 2)
	_spawn_monster("竹林兽", BAMBOO_BEAST_MODEL_PATH, Vector3(5.0, 0.0, -22.0), 95, 13, 65, 50, "loot_bamboo_core", 2)
	_spawn_monster("山狼头领", WOLF_MODEL_PATH, Vector3(0.0, 0.0, -27.0), 135, 16, 95, 75, "material_enhance_stone", 3, 3)


func _spawn_monster(
	m_name: String,
	model_path: String,
	home: Vector3,
	max_hp: int,
	attack: int,
	xp: int,
	silver: int,
	loot_id: String,
	reward_level: int,
	reward_factor: int = 1,
	is_boss: bool = false
) -> void:
	var body := CharacterBody3D.new()
	body.position = home
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.95 if is_boss else 0.65
	cap.height = 2.1 if is_boss else 1.6
	col.shape = cap
	col.position.y = 1.05 if is_boss else 0.8
	body.add_child(col)

	var visual := Node3D.new()
	if is_boss:
		visual.scale = Vector3.ONE * 1.55
	var scene := load(model_path) as PackedScene
	if scene != null:
		var model := scene.instantiate() as Node3D
		if model != null:
			visual.add_child(model)
	body.add_child(visual)

	var lbl := Label3D.new()
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font = load(FONT_PATH) as Font
	lbl.font_size = 34
	lbl.modulate = Color("#f0a28d")
	lbl.position = Vector3(0.0, 2.2, 0.0)
	body.add_child(lbl)
	_map_content_root.add_child(body)

	var monster := {
		"name": m_name,
		"home": home,
		"body": body,
		"collision": col,
		"visual": visual,
		"label": lbl,
		"hp": max_hp,
		"max_hp": max_hp,
		"attack": attack,
		"base_attack": attack,
		"accuracy": 5 * reward_level,
		"evasion": 2 * reward_level,
		"defense": 2 * reward_level,
		"enraged": false,
		"xp": xp,
		"practice": PlayableCharacter.MARTIAL.practice_by_level[reward_level - 1] * reward_factor,
		"reward_level": reward_level, "progress": 500 * reward_factor,
		"silver": silver,
		"loot_id": loot_id,
		"aggro": false,
		"attack_cd": 0.6,
		"respawn_timer": 0.0,
		"patrol_timer": 0.0,
		"patrol_phase": float(_monsters.size()) * 1.3,
		"is_boss": is_boss,
		"telegraph_cd": 4.5,
		"telegraph_timer": 0.0,
		"telegraph_pos": Vector3.ZERO,
		"telegraph_ring": null,
	}
	_update_monster_label(monster)
	if PlayableCharacter.MARTIAL.rooms.has(_current_map_id):
		monster.defense = 3 * reward_level
		monster.attack_min = 10 + reward_level
		monster.attack = 20 + 2 * reward_level
		monster.base_attack = monster.attack
	_monsters.append(monster)


func _update_boss_telegraph(m: Dictionary, delta: float, player_pos: Vector3) -> void:
	if not bool(m.get("enraged", false)) and int(m["hp"]) > 0 and int(m["hp"]) * 2 <= int(m["max_hp"]):
		m["enraged"] = true
		m["attack"] = roundi(float(m.get("base_attack", m["attack"])) * 1.25)
		m["telegraph_cd"] = minf(float(m.get("telegraph_cd", 4.5)), 2.0)
		_update_monster_label(m)
		if _ui != null:
			_ui.show_toast("警告：%s 气血过半，进入【狂暴二阶段】！" % m["name"], 2.8)
			_ui.add_log("%s 进入狂暴二阶段，攻击力提升至 %d！" % [m["name"], int(m["attack"])])
	var enraged: bool = bool(m.get("enraged", false))
	var hit_radius := 4.8 if enraged else 4.0
	if float(m.get("telegraph_timer", 0.0)) > 0.0:
		m["telegraph_timer"] = float(m["telegraph_timer"]) - delta
		if float(m["telegraph_timer"]) <= 0.0:
			var ring: Node = m.get("telegraph_ring")
			if ring != null:
				ring.queue_free()
				m["telegraph_ring"] = null
			var center: Vector3 = m["telegraph_pos"]
			if DisplayServer.get_name() != "headless":
				_spawn_vfx_ring(center, Color("#ff3b30"), hit_radius, 0.35)
			if player_pos.distance_to(center) <= hit_radius:
				_monster_attack_player(m, 18500 if enraged else 16000)
			else:
				_ui.show_toast("成功闪避 %s 的蓄力重击！" % m["name"], 2.2)
		return
	m["telegraph_cd"] = float(m.get("telegraph_cd", 4.5)) - delta
	if float(m["telegraph_cd"]) <= 0.0:
		m["telegraph_cd"] = 4.2 if enraged else 6.0
		m["telegraph_timer"] = 1.35 if enraged else 1.5
		m["telegraph_pos"] = player_pos
		_ui.show_toast("警告：%s 正在蓄力重击，快离开红圈！" % m["name"], 2.0)
		if DisplayServer.get_name() != "headless":
			var ring := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = 3.7
			torus.outer_radius = 4.0
			ring.mesh = torus
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color("#ff3b30")
			mat.emission_enabled = true
			mat.emission = Color("#ff2a1f")
			mat.emission_energy_multiplier = 2.4
			ring.material_override = mat
			ring.position = Vector3(player_pos.x, 0.08, player_pos.z)
			_map_content_root.add_child(ring)
			m["telegraph_ring"] = ring


func _update_monster_label(m: Dictionary) -> void:
	var lbl: Label3D = m["label"]
	var prefix := "[狂暴] " if bool(m.get("enraged", false)) else ""
	lbl.text = "%s%s\n%d / %d" % [prefix, m["name"], int(m["hp"]), int(m["max_hp"])]


func _update_camera() -> void:
	if _camera == null or _player == null:
		return
	var pivot := _player.global_position + Vector3(0.0, 1.35, 0.0)
	var offset := Basis(Vector3.UP, _camera_yaw) * (
		Basis(Vector3.RIGHT, -_camera_pitch) * Vector3(0.0, 0.0, camera_distance)
	)
	_camera.global_position = pivot + offset
	_camera.look_at(pivot, Vector3.UP)
