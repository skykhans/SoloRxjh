extends Node3D

signal exit_requested
signal settings_requested

const PORTRAIT := preload("res://scripts/character_portrait.gd")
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
var _skill_cd: float = 0.0
var _skill_2_cd: float = 0.0
var _skill_3_cd: float = 0.0
var _skill_4_cd: float = 0.0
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
	var saved_map: String = str(_pc.location.get("map_id", "xuanbo_world"))
	_current_map_id = saved_map if saved_map in ["xuanbo_world", "qianzhu_ridge", "boss_sanctum", "liuzheng_pass"] else "xuanbo_world"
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
	_ui.add_log("欢迎来到%s，%s！" % [
		_map_display_name(_current_map_id),
		_pc.identity.get("name", "少侠"),
	])


func _physics_process(delta: float) -> void:
	_attack_cd = maxf(0.0, _attack_cd - delta)
	_skill_cd = maxf(0.0, _skill_cd - delta)
	_skill_2_cd = maxf(0.0, _skill_2_cd - delta)
	_skill_3_cd = maxf(0.0, _skill_3_cd - delta)
	_skill_4_cd = maxf(0.0, _skill_4_cd - delta)
	_pet_assist_cd = maxf(0.0, _pet_assist_cd - delta)
	_action_anim_timer = maxf(0.0, _action_anim_timer - delta)

	if Input.is_action_just_pressed("dodge") and not _ui.is_panel_open() and not _ui.is_chat_focused():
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
		_perform_active_skill()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("skill_2"):
		_perform_skill_2()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("skill_3"):
		_perform_skill_3()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("skill_4"):
		_perform_skill_4()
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
	if _ui.is_panel_open() or _ui.is_chat_focused():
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
	if _attack_cd > 0.0:
		return
	var cid: String = str(_pc.identity.get("class_id", "sword"))
	var atk_range := 6.0 if cid == "archer" else (5.0 if cid in ["musician", "mei_liuzhen", "dongling_shennv"] else ATTACK_RANGE)
	var target_idx := _resolve_attack_target(atk_range)
	_attack_cd = ATTACK_COOLDOWN
	_action_anim_timer = 0.35
	_play_sfx("swing")
	_play_action_animation(&"Attack", &"Skill")
	if target_idx == -1:
		_ui.show_toast("附近没有可攻击的野怪。")
		return
	var eff := _pc.effective_stats()
	var is_crit := randf() < 0.15
	var dmg := roundi(float(eff["attack"]) * (1.5 if is_crit else 1.0))
	_apply_damage_to_monster(target_idx, dmg, false, "", is_crit)


func _perform_active_skill() -> void:
	if _skill_cd > 0.0:
		_ui.show_toast("武功冷却中（剩余 %.1f 秒）。" % _skill_cd)
		return
	var mp_cost := int(_pc.skill.get("mp_cost", 12))
	if _pc.mp < mp_cost:
		_ui.show_toast("内力不足（需要 %d 点）。" % mp_cost)
		return
	var skill_range := float(_pc.skill.get("range", 3.2))
	var target_idx := _resolve_attack_target(skill_range)
	if target_idx == -1:
		_ui.show_toast("施展距离内没有目标野怪。")
		return
	_pc.mp -= mp_cost
	_skill_cd = float(_pc.skill.get("cooldown", 2.5))
	_attack_cd = maxf(_attack_cd, 0.4)
	_action_anim_timer = 0.5
	_play_sfx("windup")
	_play_action_animation(&"Skill", &"Attack")
	_spawn_sword_aura(_monsters[target_idx]["body"].global_position, 1)
	var eff := _pc.effective_stats()
	var heal_amt := int(_pc.skill.get("heal_hp", 0))
	if heal_amt > 0:
		_pc.hp = mini(eff["max_hp"], _pc.hp + heal_amt + _pc.qigong_heal_bonus())
		_play_sfx("heal")
	elif _pc.identity.get("class_id") == "musician":
		_pc.mp = mini(eff["max_mp"], _pc.mp + 15)
	var dmg := roundi(float(eff["attack"]) * float(_pc.skill.get("damage_multiplier", 1.85)))
	var crit_chance := 0.2 + float(_pc.skill.get("crit_bonus", 0.0)) + _pc.qigong_crit_bonus()
	var is_crit := randf() < crit_chance
	if is_crit:
		dmg = roundi(float(dmg) * 1.4)
	var aoe_radius := float(_pc.skill.get("aoe_radius", 0.0))
	if aoe_radius > 0.0:
		var center: Vector3 = _monsters[target_idx]["body"].global_position
		for idx: int in range(_monsters.size()):
			if _monsters[idx]["hp"] > 0 and _monsters[idx]["body"].global_position.distance_to(center) <= aoe_radius:
				_apply_damage_to_monster(idx, dmg, true, str(_pc.skill.get("name", "")), is_crit)
	else:
		_apply_damage_to_monster(target_idx, dmg, true, "", is_crit)


func _perform_skill_2() -> void:
	if _pc.skill_2.is_empty():
		_ui.show_toast("尚未习得二式武功，请先在曹彬处完成一转晋级。")
		return
	if _skill_2_cd > 0.0:
		_ui.show_toast("二式武功冷却中（剩余 %.1f 秒）。" % _skill_2_cd)
		return
	var mp_cost := int(_pc.skill_2.get("mp_cost", 22))
	if _pc.mp < mp_cost:
		_ui.show_toast("内力不足（需要 %d 点）。" % mp_cost)
		return
	var skill_range := float(_pc.skill_2.get("range", 3.8))
	var target_idx := _resolve_attack_target(skill_range)
	if target_idx == -1:
		_ui.show_toast("施展距离内没有目标野怪。")
		return
	_pc.mp -= mp_cost
	_skill_2_cd = float(_pc.skill_2.get("cooldown", 5.0))
	_attack_cd = maxf(_attack_cd, 0.5)
	_action_anim_timer = 0.55
	_play_sfx("windup")
	_play_action_animation(&"Skill", &"Attack")
	var center: Vector3 = _monsters[target_idx]["body"].global_position
	_spawn_sword_aura(center, 2)
	var eff := _pc.effective_stats()
	var heal_amt := int(_pc.skill_2.get("heal_hp", 0))
	if heal_amt > 0:
		_pc.hp = mini(eff["max_hp"], _pc.hp + heal_amt + _pc.qigong_heal_bonus())
		_play_sfx("heal")
	var dmg := roundi(float(eff["attack"]) * float(_pc.skill_2.get("damage_multiplier", 2.45)))
	var is_crit := randf() < (0.15 + float(_pc.skill_2.get("crit_bonus", 0.0)) + _pc.qigong_crit_bonus())
	if is_crit:
		dmg = roundi(float(dmg) * 1.35)
	var aoe_radius := float(_pc.skill_2.get("aoe_radius", 3.0))
	for idx: int in range(_monsters.size()):
		if _monsters[idx]["hp"] > 0 and _monsters[idx]["body"].global_position.distance_to(center) <= aoe_radius:
			_apply_damage_to_monster(idx, dmg, true, str(_pc.skill_2.get("name", "长虹贯日·二式")), is_crit)


func _perform_skill_3() -> void:
	if _pc.skill_3.is_empty():
		_ui.show_toast("尚未习得三式绝学，请先完成二转晋级。")
		return
	if _skill_3_cd > 0.0:
		_ui.show_toast("二转绝学冷却中（剩余 %.1f 秒）。" % _skill_3_cd)
		return
	var mp_cost := int(_pc.skill_3.get("mp_cost", 30))
	if _pc.mp < mp_cost:
		_ui.show_toast("内力不足（需要 %d 点）。" % mp_cost)
		return
	var skill_range := float(_pc.skill_3.get("range", 4.5))
	var target_idx := _resolve_attack_target(skill_range)
	if target_idx == -1:
		_ui.show_toast("施展距离内没有目标野怪。")
		return
	_pc.mp -= mp_cost
	_skill_3_cd = float(_pc.skill_3.get("cooldown", 7.0))
	_attack_cd = maxf(_attack_cd, 0.55)
	_action_anim_timer = 0.6
	_play_sfx("windup")
	_play_action_animation(&"Skill", &"Attack")
	var center: Vector3 = _monsters[target_idx]["body"].global_position
	_spawn_sword_aura(center, 3)
	var eff := _pc.effective_stats()
	var heal_amt := int(_pc.skill_3.get("heal_hp", 0))
	if heal_amt > 0:
		_pc.hp = mini(eff["max_hp"], _pc.hp + heal_amt)
		_play_sfx("heal")
	var dmg := roundi(float(eff["attack"]) * float(_pc.skill_3.get("damage_multiplier", 3.1)))
	var aoe_radius := float(_pc.skill_3.get("aoe_radius", 3.6))
	for idx: int in range(_monsters.size()):
		if _monsters[idx]["hp"] > 0 and _monsters[idx]["body"].global_position.distance_to(center) <= aoe_radius:
			_apply_damage_to_monster(idx, dmg, true, str(_pc.skill_3.get("name", "二转绝学")), true)


func _perform_skill_4() -> void:
	if _pc.skill_4.is_empty():
		_ui.show_toast("尚未习得四式绝学，请先完成三转晋级。")
		return
	if _skill_4_cd > 0.0:
		_ui.show_toast("三转绝学冷却中（剩余 %.1f 秒）。" % _skill_4_cd)
		return
	var mp_cost := int(_pc.skill_4.get("mp_cost", 42))
	if _pc.mp < mp_cost:
		_ui.show_toast("内力不足（需要 %d 点）。" % mp_cost)
		return
	var skill_range := float(_pc.skill_4.get("range", 5.2))
	var target_idx := _resolve_attack_target(skill_range)
	if target_idx == -1:
		_ui.show_toast("施展距离内没有目标野怪。")
		return
	_pc.mp -= mp_cost
	_skill_4_cd = float(_pc.skill_4.get("cooldown", 9.0))
	_attack_cd = maxf(_attack_cd, 0.6)
	_action_anim_timer = 0.65
	_play_sfx("windup")
	_play_action_animation(&"Skill", &"Attack")
	var center: Vector3 = _monsters[target_idx]["body"].global_position
	_spawn_sword_aura(center, 4)
	var eff := _pc.effective_stats()
	var heal_amt := int(_pc.skill_4.get("heal_hp", 0))
	if heal_amt > 0:
		_pc.hp = mini(eff["max_hp"], _pc.hp + heal_amt)
		_play_sfx("heal")
	var dmg := roundi(float(eff["attack"]) * float(_pc.skill_4.get("damage_multiplier", 4.2)))
	var aoe_radius := float(_pc.skill_4.get("aoe_radius", 4.2))
	for idx: int in range(_monsters.size()):
		if _monsters[idx]["hp"] > 0 and _monsters[idx]["body"].global_position.distance_to(center) <= aoe_radius:
			_apply_damage_to_monster(idx, dmg, true, str(_pc.skill_4.get("name", "三转绝学")), true)


func _resolve_attack_target(max_range: float) -> int:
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
	is_crit: bool = false
) -> void:
	var m := _monsters[idx]
	var m_body: CharacterBody3D = m["body"]
	_face_direction((m_body.global_position - _player.global_position).normalized())
	_flash_weapon_edge()
	_animate_monster_hit(m)
	_play_sfx("hit")
	m["hp"] = maxi(0, int(m["hp"]) - damage)
	m["aggro"] = true
	_pc.record_damage_dealt(damage)
	_spawn_damage_number(m_body.global_position + Vector3(0.0, 2.3, 0.0), damage, is_crit)
	var label_tag: String = custom_skill_name if not custom_skill_name.is_empty() else (str(_pc.skill.get("name", "清风剑法")) if is_skill else "普攻")
	var crit_tag := "【暴击】" if is_crit else ""
	_ui.add_log("%s%s命中 %s，造成 %d 点伤害！" % [crit_tag, label_tag, m["name"], damage])
	_update_monster_label(m)
	if m["hp"] <= 0:
		_on_monster_killed(m)
	elif (
		bool(_pc.spirit_pet.get("unlocked", false))
		and bool(_pc.spirit_pet.get("active", false))
		and _pet_assist_cd <= 0.0
		and not custom_skill_name.begins_with("灵兽")
	):
		_pet_assist_cd = 2.5
		var pet_dmg := maxi(4, roundi(float(_pc.effective_stats()["attack"]) * 0.45))
		_apply_damage_to_monster(idx, pet_dmg, false, "灵兽扑击", false)


func _on_monster_killed(m: Dictionary) -> void:
	m["respawn_timer"] = 3.0 if _current_map_id == "training_trial" else 8.0
	m["aggro"] = false
	m["body"].visible = false
	m["collision"].disabled = true
	m["label"].visible = false
	if m.get("telegraph_ring") != null:
		m["telegraph_ring"].queue_free()
		m["telegraph_ring"] = null
	m["telegraph_timer"] = 0.0
	var xp_gain := int(m["xp"]) * (2 if _current_map_id == "training_trial" else 1)
	if _current_map_id == "training_trial":
		_trial_kills += 1
		_hud_dirty = true
	var lv_res := _pc.grant_xp(xp_gain)
	var merit_gain := 120 if bool(m.get("is_boss", false)) else (25 if str(m["name"]) in ["山狼头领", "竹林巨兽", "苍狼王"] else 0)
	if merit_gain > 0:
		_pc.grant_merit(merit_gain)
		_ui.add_log("击败 %s！获得 %d 经验、+%d 武勋。" % [m["name"], xp_gain, merit_gain])
	else:
		_ui.add_log("击败 %s！获得 %d 经验，掉落战利品。" % [m["name"], xp_gain])
	var q_res := _pc.record_monster_kill(str(m["name"]))
	_spawn_loot_drop(m["body"].global_position, int(m["silver"]), str(m["loot_id"]))
	if lv_res.get("leveled_up", false):
		_play_sfx("level_up")
		_ui.show_toast("境界提升！升至 Lv.%d（+1 气功点）" % _pc.level, 3.2)
		_ui.add_log("升级至 Lv.%d！生命与内力已恢复。" % _pc.level)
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


func _monster_attack_player(m: Dictionary) -> void:
	var eff := _pc.effective_stats()
	var raw_dmg := maxi(2, int(m["attack"]) - int(eff["defense"]) / 3)
	_pc.hp = maxi(0, _pc.hp - raw_dmg)
	_play_sfx("hurt")
	_ui.add_log("%s 攻击你，受到 %d 点伤害。" % [m["name"], raw_dmg])
	if _pc.hp <= 0:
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
		_ui.show_toast("四转升天晋级成功！称号 [%s] · 觉醒 [%s]！" % [res["title"], res["skill_name"]], 4.0)
		_ui.add_log("完成四转升天晋级，觉醒 [%s]。" % res["skill_name"])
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
	match action_id:
		"hp_potion":
			_on_use_item("consumable_hp_small")
		"mp_potion":
			_on_use_item("consumable_mana_ginseng")
		"skill_1":
			_perform_active_skill()
		"skill_2":
			_perform_skill_2()
		"skill_3":
			_perform_skill_3()
		"skill_4":
			_perform_skill_4()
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
	_ui.add_log("[%s] %s：%s" % [channel, _pc.identity.get("name", "侠士"), text])


func _on_customization_apply(draft: Dictionary) -> void:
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
	var res := _pc.import_customization_preset(preset)
	if res.get("ok", false):
		_sync_weapon_visual()
		_save_progress(false)
		_ui.show_toast("配置方案已校验导入并保存（修订 %d）。" % int(res.get("revision", 0)))
		_ui.refresh_open_panel(_pc)
	else:
		_ui.show_toast(str(res.get("error", "配置导入失败")))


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
	match map_id:
		"qianzhu_ridge": return "千竹岭"
		"boss_sanctum": return "秘境首领殿"
		"training_trial": return "修炼之门"
		"liuzheng_pass": return "柳正关"
		_: return "泫勃派"


func _travel_to_map(target_map_id: String) -> void:
	if not target_map_id in ["xuanbo_world", "qianzhu_ridge", "boss_sanctum", "training_trial", "liuzheng_pass"] or target_map_id == _current_map_id:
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
		_spawn_monster("试炼竹妖", BAMBOO_BEAST_MODEL_PATH, Vector3(-5.0, 0.0, -8.0), 85, 11, 60, 45, "material_enhance_stone")
		_spawn_monster("试炼竹妖", BAMBOO_BEAST_MODEL_PATH, Vector3(5.0, 0.0, -8.0), 85, 11, 60, 45, "gather_spirit_herb")
		_spawn_monster("试炼恶狼", WOLF_MODEL_PATH, Vector3(-4.0, 0.0, -16.0), 110, 14, 80, 60, "stone_diamond")
		_spawn_monster("试炼恶狼", WOLF_MODEL_PATH, Vector3(4.0, 0.0, -16.0), 110, 14, 80, 60, "stone_cold_jade")
		_spawn_portal("退出修炼之门", "xuanbo_world", Vector3(0.0, 0.0, 16.0))
	elif map_id == "boss_sanctum":
		_spawn_monster("玄冥魔将", WOLF_MODEL_PATH, Vector3(0.0, 0.0, -16.0), 420, 26, 320, 350, "weapon_sword_xuanming", true)
		_spawn_portal("返回千竹岭", "qianzhu_ridge", Vector3(0.0, 0.0, 16.0))
	elif map_id == "qianzhu_ridge":
		_spawn_npc("凌云（千竹守卫）", "npc_qianzhu", Vector3(-4.0, 0.0, 10.0), CAO_BIN_MODEL_PATH, Color("#77d3b1"))
		_spawn_monster("竹林巨兽", BAMBOO_BEAST_MODEL_PATH, Vector3(-6.5, 0.0, -12.0), 150, 18, 110, 80, "material_enhance_stone")
		_spawn_monster("竹林巨兽", BAMBOO_BEAST_MODEL_PATH, Vector3(6.5, 0.0, -15.0), 150, 18, 110, 85, "loot_bamboo_core")
		_spawn_monster("苍狼王", WOLF_MODEL_PATH, Vector3(-4.5, 0.0, -24.0), 190, 22, 150, 110, "material_enhance_stone")
		_spawn_monster("苍狼王", WOLF_MODEL_PATH, Vector3(5.5, 0.0, -26.0), 190, 22, 150, 120, "material_enhance_stone")
		_spawn_gather_node("玄铁矿脉", "gather_iron_ore", Vector3(-10.0, 0.0, -6.0), Color("#7f8fa6"))
		_spawn_gather_node("玄铁矿脉", "gather_iron_ore", Vector3(10.0, 0.0, -18.0), Color("#7f8fa6"))
		_spawn_gather_node("灵草丛", "gather_spirit_herb", Vector3(-9.0, 0.0, -18.0), Color("#2ed573"))
		_spawn_portal("返回泫勃派", "xuanbo_world", Vector3(0.0, 0.0, 16.0))
		_spawn_portal("秘境首领殿", "boss_sanctum", Vector3(0.0, 0.0, -32.0))
	elif map_id == "liuzheng_pass":
		_spawn_npc("银娇龙（行脚补给）", "npc_shop", Vector3(-4.5, 0.0, 10.0), CAO_BIN_MODEL_PATH, Color("#e8c373"))
		_spawn_npc("卫青（柳正守卫）", "npc_liuzheng", Vector3(4.5, 0.0, 10.0), CAO_BIN_MODEL_PATH, Color("#e88c73"))
		_spawn_monster("血狼妖", WOLF_MODEL_PATH, Vector3(-6.0, 0.0, -10.0), 240, 26, 185, 140, "ring_liuzheng_blood")
		_spawn_monster("铁甲竹魔", BAMBOO_BEAST_MODEL_PATH, Vector3(6.0, 0.0, -12.0), 280, 28, 210, 155, "armor_liuzheng_plate")
		_spawn_monster("铁甲竹魔", BAMBOO_BEAST_MODEL_PATH, Vector3(-5.0, 0.0, -22.0), 280, 28, 210, 155, "stone_cold_jade")
		_spawn_monster("柳正镇关兽", WOLF_MODEL_PATH, Vector3(0.0, 0.0, -26.0), 360, 32, 280, 220, "material_luck_charm", true)
		_spawn_gather_node("玄铁矿脉", "gather_iron_ore", Vector3(-10.0, 0.0, -6.0), Color("#7f8fa6"))
		_spawn_gather_node("灵草丛", "gather_spirit_herb", Vector3(10.0, 0.0, -6.0), Color("#2ed573"))
		_spawn_portal("返回泫勃派", "xuanbo_world", Vector3(0.0, 0.0, 16.0))
		_spawn_portal("前往千竹岭", "qianzhu_ridge", Vector3(8.5, 0.0, 12.0))
		_spawn_portal("秘境首领殿", "boss_sanctum", Vector3(0.0, 0.0, -32.0))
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
	_ui.update_hud(_pc, zone_text, _skill_cd, target_info, _skill_2_cd, _skill_3_cd, _skill_4_cd)


func _begin_dodge() -> void:
	if _dodge_timer > 0.0:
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
	_spawn_monster("野猪", BOAR_MODEL_PATH, Vector3(-5.5, 0.0, -10.0), 75, 10, 45, 30, "loot_boar_tusk")
	_spawn_monster("野猪", BOAR_MODEL_PATH, Vector3(6.5, 0.0, -14.0), 75, 10, 45, 35, "loot_boar_tusk")
	_spawn_monster("竹林兽", BAMBOO_BEAST_MODEL_PATH, Vector3(-4.0, 0.0, -20.0), 95, 13, 65, 45, "loot_bamboo_core")
	_spawn_monster("竹林兽", BAMBOO_BEAST_MODEL_PATH, Vector3(5.0, 0.0, -22.0), 95, 13, 65, 50, "loot_bamboo_core")
	_spawn_monster("山狼头领", WOLF_MODEL_PATH, Vector3(0.0, 0.0, -27.0), 135, 16, 95, 75, "material_enhance_stone")


func _spawn_monster(
	m_name: String,
	model_path: String,
	home: Vector3,
	max_hp: int,
	attack: int,
	xp: int,
	silver: int,
	loot_id: String,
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
		"enraged": false,
		"xp": xp,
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
				var eff := _pc.effective_stats()
				var mult := 1.85 if enraged else 1.6
				var boss_dmg := maxi(6, roundi(float(m["attack"]) * mult) - int(eff["defense"]) / 3)
				_pc.hp = maxi(0, _pc.hp - boss_dmg)
				_play_sfx("hurt")
				_ui.add_log("%s 蓄力重击命中！受到 %d 点重伤！" % [m["name"], boss_dmg])
				if _pc.hp <= 0:
					_pc.hp = maxi(1, int(eff["max_hp"] * 0.5))
					_pc.mp = maxi(0, int(eff["max_mp"] * 0.5))
					_player.global_position = Vector3(0.0, 0.0, 12.0)
					_has_move_destination = false
					m["aggro"] = false
					_ui.show_toast("重伤垂危，已送回入口安全区休养！", 3.5)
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
