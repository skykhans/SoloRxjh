class_name PlayableCharacter
extends RefCounted

const CREATION_CONFIG_PATH := "res://assets/config/character_creation.json"
const CONFIG_LOADER := preload("res://scripts/config_loader.gd")
const IDENTITY_VALIDATOR := preload("res://scripts/character_identity_validator.gd")
const CHARACTER_CATALOG := preload("res://scripts/character_template_catalog.gd")

const ITEM_CATALOG := {
	"consumable_hp_small": {
		"name": "金创药（小）",
		"category": "consumable",
		"heal_hp": 80,
		"heal_mp": 0,
		"buy_price": 40,
		"sell_price": 15,
		"description": "恢复 80 点生命值",
	},
	"consumable_mana_ginseng": {
		"name": "人参",
		"category": "consumable",
		"heal_hp": 0,
		"heal_mp": 60,
		"buy_price": 50,
		"sell_price": 20,
		"description": "恢复 60 点内力值",
	},
	"weapon_sword_wood": {
		"name": "木剑",
		"category": "equipment",
		"slot": "weapon",
		"attack_bonus": 6,
		"defense_bonus": 0,
		"buy_price": 100,
		"sell_price": 35,
		"description": "新手剑客佩剑，攻击 +6",
	},
	"weapon_sword_iron": {
		"name": "青锋铁剑",
		"category": "equipment",
		"slot": "weapon",
		"attack_bonus": 15,
		"defense_bonus": 0,
		"buy_price": 450,
		"sell_price": 180,
		"description": "精钢所铸，攻击 +15",
	},
	"armor_apprentice_shirt": {
		"name": "见习短衫",
		"category": "equipment",
		"slot": "body",
		"attack_bonus": 0,
		"defense_bonus": 4,
		"buy_price": 80,
		"sell_price": 25,
		"description": "门派发放的练功服，防御 +4",
	},
	"armor_xuanbo_robe": {
		"name": "泫勃劲装",
		"category": "equipment",
		"slot": "body",
		"attack_bonus": 0,
		"defense_bonus": 12,
		"buy_price": 380,
		"sell_price": 150,
		"description": "泫勃派轻甲劲装，防御 +12",
	},
	"loot_boar_tusk": {
		"name": "野猪獠牙",
		"category": "material",
		"buy_price": 0,
		"sell_price": 45,
		"description": "野猪掉落的材料，可出售给补给商换取银两",
	},
	"loot_bamboo_core": {
		"name": "青竹灵核",
		"category": "material",
		"buy_price": 0,
		"sell_price": 65,
		"description": "竹林兽掉落的灵核，可出售给补给商换取银两",
	},
	"material_enhance_stone": {
		"name": "强化石",
		"category": "material",
		"buy_price": 150,
		"sell_price": 50,
		"description": "用于在铁匠铺强化已穿戴武器或防具（最高 +5）",
	},
	"inner_cotton": {
		"name": "粗布内甲",
		"category": "equipment",
		"slot": "inner_armor",
		"attack_bonus": 0,
		"defense_bonus": 6,
		"hp_bonus": 0,
		"buy_price": 260,
		"sell_price": 100,
		"description": "护心内甲，防御 +6",
	},
	"boots_leather": {
		"name": "轻皮快靴",
		"category": "equipment",
		"slot": "boots",
		"attack_bonus": 0,
		"defense_bonus": 4,
		"hp_bonus": 0,
		"buy_price": 220,
		"sell_price": 85,
		"description": "江湖行旅快靴，防御 +4",
	},
	"necklace_jade": {
		"name": "碧玉项链",
		"category": "equipment",
		"slot": "necklace",
		"attack_bonus": 0,
		"defense_bonus": 0,
		"hp_bonus": 50,
		"buy_price": 320,
		"sell_price": 120,
		"description": "温润玉佩，生命上限 +50",
	},
	"ring_iron": {
		"name": "精铁戒",
		"category": "equipment",
		"slot": "ring",
		"attack_bonus": 4,
		"defense_bonus": 0,
		"hp_bonus": 0,
		"buy_price": 280,
		"sell_price": 110,
		"description": "沉稳铁戒，攻击 +4",
	},
	"stone_diamond": {
		"name": "金刚石",
		"category": "material",
		"buy_price": 220,
		"sell_price": 80,
		"description": "铁匠铺宝石合成材料，可为武器/戒指镶嵌 +5 攻击",
	},
	"stone_cold_jade": {
		"name": "寒玉石",
		"category": "material",
		"buy_price": 200,
		"sell_price": 75,
		"description": "铁匠铺宝石合成材料，可为防具/项链镶嵌 +4 防御",
	},
	"weapon_sword_xuanming": {
		"name": "玄冥神剑",
		"category": "equipment",
		"slot": "weapon",
		"attack_bonus": 28,
		"defense_bonus": 0,
		"hp_bonus": 0,
		"buy_price": 0,
		"sell_price": 600,
		"description": "秘境首领掉落神兵，攻击 +28",
	},
	"armor_xuanming_robe": {
		"name": "玄冥战袍",
		"category": "equipment",
		"slot": "body",
		"attack_bonus": 0,
		"defense_bonus": 22,
		"hp_bonus": 80,
		"buy_price": 0,
		"sell_price": 550,
		"description": "秘境首领掉落宝甲，防御 +22，生命上限 +80",
	},
	"cape_qingfeng": {
		"name": "清风披风",
		"category": "equipment",
		"slot": "cape",
		"attack_bonus": 0,
		"defense_bonus": 8,
		"hp_bonus": 60,
		"buy_price": 480,
		"sell_price": 190,
		"description": "轻灵江湖披风，防御 +8，生命上限 +60",
	},
	"cape_xuanming": {
		"name": "玄冥披风",
		"category": "equipment",
		"slot": "cape",
		"attack_bonus": 10,
		"defense_bonus": 14,
		"hp_bonus": 120,
		"buy_price": 0,
		"sell_price": 650,
		"description": "三转尊享披风，攻击 +10，防御 +14，生命上限 +120",
	},
}

const QIGONG_DEFINITIONS := [
	{"id": "changhong", "name": "长虹贯日", "effect": "每点 +2 攻击力"},
	{"id": "hushen", "name": "护身罡气", "effect": "每点 +2 防御力"},
	{"id": "yihua", "name": "移花接木", "effect": "每点 +15 生命上限"},
]

var identity: Dictionary = {}
var class_name_cn: String = "剑客"
var level: int = 1
var rank: int = 0
var route: String = "unselected"
var xp: int = 0
var xp_to_next: int = 100
var qigong_points: int = 0
var qigong: Dictionary = {"changhong": 0, "hushen": 0, "yihua": 0}
var base_stats: Dictionary = {"max_hp": 133, "max_mp": 118, "max_sp": 100, "attack": 11, "defense": 11}
var hp: int = 133
var mp: int = 118
var sp: int = 100
const EQUIPMENT_SLOTS := ["weapon", "body", "inner_armor", "boots", "necklace", "ring", "cape"]

var silver: int = 2000
var warehouse_silver: int = 0
var martial_merit: int = 0
var equipment: Dictionary = {
	"weapon": "weapon_sword_wood",
	"body": "armor_apprentice_shirt",
	"inner_armor": "",
	"boots": "",
	"necklace": "",
	"ring": "",
	"cape": "",
}
var equipment_enhance: Dictionary = {"weapon": 0, "body": 0}
var equipment_sockets: Dictionary = {
	"weapon": [], "body": [], "inner_armor": [], "boots": [], "necklace": [], "ring": [], "cape": [],
}
var inventory: Array[Dictionary] = []
var warehouse_items: Array[Dictionary] = []
var skill: Dictionary = {
	"id": "teaching_sword_first",
	"name": "清风剑法·一式",
	"mp_cost": 12,
	"cooldown": 2.5,
	"damage_multiplier": 1.85,
	"range": 3.2,
}
var skill_2: Dictionary = {}
var skill_3: Dictionary = {}
var skill_4: Dictionary = {}
var quest: Dictionary = {}
var bounty_quest: Dictionary = {}
var qianzhu_quest: Dictionary = {}
var sect: Dictionary = {"joined": false, "name": "", "rank": 0, "contribution": 0}
var daily_practice: Dictionary = {"state": "not_started", "kills": 0, "target_kills": 5}
var location: Dictionary = {"map_id": "xuanbo_world", "position": [0.0, 0.0, 12.0], "yaw": 0.0}
var total_kills: int = 0


static func create_new(character_identity: Dictionary) -> Dictionary:
	var checked := IDENTITY_VALIDATOR.validate(character_identity)
	if not checked.get("ok", false):
		return checked
	var valid_identity: Dictionary = checked["identity"]
	var class_id: String = valid_identity["class_id"]

	var creation_res := CONFIG_LOADER.read_object(CREATION_CONFIG_PATH)
	if not creation_res.get("ok", false):
		return creation_res
	var classes: Dictionary = creation_res["data"].get("classes", {})
	if not classes.has(class_id):
		return {"ok": false, "error": "未知职业：%s" % class_id}
	var class_info: Dictionary = classes[class_id]
	var base: Dictionary = class_info.get("base", {})

	var template_res := CHARACTER_CATALOG.resolve(class_id)
	var weapon_id := "weapon_sword_wood"
	if template_res.get("ok", false):
		var tmpl: Dictionary = template_res["template"]
		var starting_weapon: String = str(tmpl.get("starting_weapon_id", "weapon_sword_wood"))
		if ITEM_CATALOG.has(starting_weapon):
			weapon_id = starting_weapon

	var pc := PlayableCharacter.new()
	pc.identity = valid_identity.duplicate(true)
	pc.class_name_cn = str(class_info.get("name", "剑客"))
	pc.base_stats = {
		"max_hp": int(base.get("max_hp", 133)),
		"max_mp": int(base.get("max_mana", 118)),
		"max_sp": int(creation_res["data"].get("max_stamina", 100)),
		"attack": int(base.get("attack", 11)),
		"defense": int(base.get("defense", 11)),
	}
	pc.equipment = {
		"weapon": weapon_id,
		"body": "armor_apprentice_shirt",
		"inner_armor": "",
		"boots": "",
		"necklace": "",
		"ring": "",
		"cape": "",
	}
	pc.equipment_sockets = {
		"weapon": [], "body": [], "inner_armor": [], "boots": [], "necklace": [], "ring": [], "cape": [],
	}
	var eff := pc.effective_stats()
	pc.hp = eff["max_hp"]
	pc.mp = eff["max_mp"]
	pc.sp = eff["max_sp"]
	pc.silver = 2000
	pc.inventory = [
		{"item_id": "consumable_hp_small", "quantity": 5},
		{"item_id": "consumable_mana_ginseng", "quantity": 5},
	]
	var skill_names := {
		"sword": "清风剑法·一式",
		"blade": "力劈华山·一式",
		"spear": "金蛇狂舞·一式",
		"physician": "回春术·一式",
		"archer": "落日箭·一式",
	}
	var skill_range := 6.0 if class_id == "archer" else (4.5 if class_id == "physician" else 3.2)
	pc.skill = {
		"id": "teaching_sword_first" if class_id == "sword" else "teaching_%s_first" % class_id,
		"name": str(skill_names.get(class_id, "%s初式" % pc.class_name_cn)),
		"mp_cost": 12,
		"cooldown": 2.5,
		"damage_multiplier": 1.85,
		"range": skill_range,
	}
	pc.quest = _default_quest()
	pc.bounty_quest = _default_bounty_quest()
	pc.qianzhu_quest = _default_qianzhu_quest()
	pc.sect = {"joined": false, "name": "", "rank": 0, "contribution": 0}
	pc.daily_practice = {"state": "not_started", "kills": 0, "target_kills": 5}
	pc.location = {"map_id": "xuanbo_world", "position": [0.0, 0.0, 12.0], "yaw": 0.0}
	return {"ok": true, "character": pc}


static func _default_qianzhu_quest() -> Dictionary:
	return {
		"id": "q003_qianzhu_clear",
		"title": "千竹清剿",
		"description": "在千竹岭击败 2 只高阶妖兽（竹林巨兽或苍狼王），回报千竹守卫。",
		"status": "not_started",
		"kills": 0,
		"target_kills": 2,
		"reward_xp": 300,
		"reward_silver": 800,
		"reward_item": "material_enhance_stone",
		"reward_item_qty": 2,
	}


static func _default_bounty_quest() -> Dictionary:
	return {
		"id": "q002_wolf_bounty",
		"title": "山狼悬赏（循环）",
		"description": "击败演武林深处的 1 只山狼头领，回报曹彬领取强化石与银两。",
		"status": "not_started",
		"kills": 0,
		"target_kills": 1,
		"reward_xp": 150,
		"reward_silver": 300,
		"reward_item": "material_enhance_stone",
	}


static func _default_quest() -> Dictionary:
	return {
		"id": "q001_xuanbo_patrol",
		"title": "泫勃除妖",
		"description": "前往演武场外击败 3 只野怪（野猪或竹林兽），回报泫勃派弟子曹彬。",
		"status": "not_started",
		"kills": 0,
		"target_kills": 3,
		"reward_xp": 120,
		"reward_silver": 500,
		"reward_item": "weapon_sword_iron",
	}


static func from_profile_record(record: Variant) -> Dictionary:
	if not record is Dictionary:
		return {"ok": false, "error": "角色记录必须是对象。"}
	var checked := IDENTITY_VALIDATOR.validate(record.get("identity"))
	if not checked.get("ok", false):
		return checked
	var state: Variant = record.get("playable_state")
	if not state is Dictionary:
		return {"ok": false, "error": "缺少 playable_state。"}
	var pc := PlayableCharacter.new()
	pc.identity = checked["identity"].duplicate(true)
	pc.class_name_cn = str(state.get("class_name_cn", "剑客"))
	pc.level = maxi(1, int(state.get("level", 1)))
	pc.rank = clampi(int(state.get("rank", 0)), 0, 4)
	var saved_route: String = str(state.get("route", "unselected"))
	pc.route = saved_route if saved_route in ["unselected", "lawful", "evil"] else "unselected"
	pc.xp = maxi(0, int(state.get("xp", 0)))
	pc.xp_to_next = maxi(100, int(state.get("xp_to_next", 100)))
	pc.qigong_points = maxi(0, int(state.get("qigong_points", 0)))
	var saved_qg: Variant = state.get("qigong", {})
	if saved_qg is Dictionary:
		pc.qigong = {
			"changhong": maxi(0, int(saved_qg.get("changhong", 0))),
			"hushen": maxi(0, int(saved_qg.get("hushen", 0))),
			"yihua": maxi(0, int(saved_qg.get("yihua", 0))),
		}
	var saved_base: Variant = state.get("base_stats", {})
	if saved_base is Dictionary:
		pc.base_stats = {
			"max_hp": maxi(1, int(saved_base.get("max_hp", 133))),
			"max_mp": maxi(1, int(saved_base.get("max_mp", 118))),
			"max_sp": maxi(1, int(saved_base.get("max_sp", 100))),
			"attack": maxi(1, int(saved_base.get("attack", 11))),
			"defense": maxi(0, int(saved_base.get("defense", 11))),
		}
	var saved_equip: Variant = state.get("equipment", {})
	if saved_equip is Dictionary:
		for slot: String in EQUIPMENT_SLOTS:
			pc.equipment[slot] = str(saved_equip.get(slot, ""))
	var saved_sockets: Variant = state.get("equipment_sockets", {})
	if saved_sockets is Dictionary:
		for slot: String in EQUIPMENT_SLOTS:
			var arr: Variant = saved_sockets.get(slot, [])
			var clean: Array[String] = []
			if arr is Array:
				for s: Variant in arr:
					if str(s) in ["stone_diamond", "stone_cold_jade"] and clean.size() < 2:
						clean.append(str(s))
			pc.equipment_sockets[slot] = clean
	var saved_enhance: Variant = state.get("equipment_enhance", {})
	if saved_enhance is Dictionary:
		pc.equipment_enhance = {
			"weapon": clampi(int(saved_enhance.get("weapon", 0)), 0, 5),
			"body": clampi(int(saved_enhance.get("body", 0)), 0, 5),
		}
	pc.silver = maxi(0, int(state.get("silver", 2000)))
	pc.warehouse_silver = maxi(0, int(state.get("warehouse_silver", 0)))
	pc.martial_merit = maxi(0, int(state.get("martial_merit", 0)))
	pc.inventory = []
	var saved_inv: Variant = state.get("inventory", [])
	if saved_inv is Array:
		for entry: Variant in saved_inv:
			if entry is Dictionary and ITEM_CATALOG.has(str(entry.get("item_id", ""))):
				var qty := int(entry.get("quantity", 0))
				if qty > 0:
					pc.inventory.append({
						"item_id": str(entry["item_id"]),
						"quantity": qty,
					})
	pc.warehouse_items = []
	var saved_wh: Variant = state.get("warehouse_items", [])
	if saved_wh is Array:
		for entry: Variant in saved_wh:
			if entry is Dictionary and ITEM_CATALOG.has(str(entry.get("item_id", ""))):
				var qty := int(entry.get("quantity", 0))
				if qty > 0:
					pc.warehouse_items.append({
						"item_id": str(entry["item_id"]),
						"quantity": qty,
					})
	var saved_skill: Variant = state.get("skill", {})
	if saved_skill is Dictionary and not saved_skill.is_empty():
		pc.skill = saved_skill.duplicate(true)
	var saved_skill_2: Variant = state.get("skill_2", {})
	if saved_skill_2 is Dictionary:
		pc.skill_2 = saved_skill_2.duplicate(true)
	var saved_skill_3: Variant = state.get("skill_3", {})
	if saved_skill_3 is Dictionary:
		pc.skill_3 = saved_skill_3.duplicate(true)
	var saved_skill_4: Variant = state.get("skill_4", {})
	if saved_skill_4 is Dictionary:
		pc.skill_4 = saved_skill_4.duplicate(true)
	var saved_quest: Variant = state.get("quest", {})
	if saved_quest is Dictionary and not saved_quest.is_empty():
		pc.quest = saved_quest.duplicate(true)
	else:
		pc.quest = _default_quest()
	var saved_bounty: Variant = state.get("bounty_quest", {})
	if saved_bounty is Dictionary and not saved_bounty.is_empty():
		pc.bounty_quest = saved_bounty.duplicate(true)
	else:
		pc.bounty_quest = _default_bounty_quest()
	var saved_qianzhu: Variant = state.get("qianzhu_quest", {})
	if saved_qianzhu is Dictionary and not saved_qianzhu.is_empty():
		pc.qianzhu_quest = saved_qianzhu.duplicate(true)
	else:
		pc.qianzhu_quest = _default_qianzhu_quest()
	var saved_sect: Variant = state.get("sect", {})
	if saved_sect is Dictionary and not saved_sect.is_empty():
		pc.sect = {
			"joined": bool(saved_sect.get("joined", false)),
			"name": str(saved_sect.get("name", "")),
			"rank": maxi(0, int(saved_sect.get("rank", 0))),
			"contribution": maxi(0, int(saved_sect.get("contribution", 0))),
		}
	var saved_daily: Variant = state.get("daily_practice", {})
	if saved_daily is Dictionary and not saved_daily.is_empty():
		pc.daily_practice = {
			"state": str(saved_daily.get("state", "not_started")),
			"kills": maxi(0, int(saved_daily.get("kills", 0))),
			"target_kills": maxi(1, int(saved_daily.get("target_kills", 5))),
		}
	var saved_loc: Variant = state.get("location", {})
	if saved_loc is Dictionary and saved_loc.get("position") is Array and saved_loc["position"].size() == 3:
		pc.location = {
			"map_id": str(saved_loc.get("map_id", "xuanbo_world")),
			"position": [
				float(saved_loc["position"][0]),
				float(saved_loc["position"][1]),
				float(saved_loc["position"][2]),
			],
			"yaw": float(saved_loc.get("yaw", 0.0)),
		}
	pc.total_kills = maxi(0, int(state.get("total_kills", 0)))
	var eff := pc.effective_stats()
	pc.hp = clampi(int(state.get("hp", eff["max_hp"])), 1, eff["max_hp"])
	pc.mp = clampi(int(state.get("mp", eff["max_mp"])), 0, eff["max_mp"])
	pc.sp = clampi(int(state.get("sp", eff["max_sp"])), 0, eff["max_sp"])
	return {"ok": true, "character": pc}


func to_profile_record() -> Dictionary:
	return {
		"identity": identity.duplicate(true),
		"playable_state": {
			"format_version": 1,
			"class_name_cn": class_name_cn,
			"level": level,
			"rank": rank,
			"route": route,
			"xp": xp,
			"xp_to_next": xp_to_next,
			"qigong_points": qigong_points,
			"qigong": qigong.duplicate(true),
			"base_stats": base_stats.duplicate(true),
			"hp": hp,
			"mp": mp,
			"sp": sp,
			"silver": silver,
			"warehouse_silver": warehouse_silver,
			"martial_merit": martial_merit,
			"equipment": equipment.duplicate(true),
			"equipment_enhance": equipment_enhance.duplicate(true),
			"equipment_sockets": equipment_sockets.duplicate(true),
			"inventory": inventory.duplicate(true),
			"warehouse_items": warehouse_items.duplicate(true),
			"skill": skill.duplicate(true),
			"skill_2": skill_2.duplicate(true),
			"skill_3": skill_3.duplicate(true),
			"skill_4": skill_4.duplicate(true),
			"quest": quest.duplicate(true),
			"bounty_quest": bounty_quest.duplicate(true),
			"qianzhu_quest": qianzhu_quest.duplicate(true),
			"sect": sect.duplicate(true),
			"daily_practice": daily_practice.duplicate(true),
			"location": location.duplicate(true),
			"total_kills": total_kills,
		},
	}


func effective_stats() -> Dictionary:
	var equip_atk := 0
	var equip_def := 0
	var equip_hp := 0
	for slot: String in EQUIPMENT_SLOTS:
		var item_id: String = str(equipment.get(slot, ""))
		var item_def: Dictionary = ITEM_CATALOG.get(item_id, {})
		equip_atk += int(item_def.get("attack_bonus", 0))
		equip_def += int(item_def.get("defense_bonus", 0))
		equip_hp += int(item_def.get("hp_bonus", 0))
		for gem_id: Variant in equipment_sockets.get(slot, []):
			if str(gem_id) == "stone_diamond":
				equip_atk += 5
			elif str(gem_id) == "stone_cold_jade":
				equip_def += 4
	var weapon_enhance_atk := int(equipment_enhance.get("weapon", 0)) * 3
	var body_enhance_def := int(equipment_enhance.get("body", 0)) * 2
	var max_hp := int(base_stats["max_hp"]) + (level - 1) * 18 + int(qigong.get("yihua", 0)) * 15 + equip_hp
	var max_mp := int(base_stats["max_mp"]) + (level - 1) * 12
	var max_sp := int(base_stats["max_sp"])
	var attack := int(base_stats["attack"]) + (level - 1) * 3 + equip_atk + weapon_enhance_atk + int(qigong.get("changhong", 0)) * 2
	var defense := int(base_stats["defense"]) + (level - 1) * 2 + equip_def + body_enhance_def + int(qigong.get("hushen", 0)) * 2
	return {
		"max_hp": max_hp,
		"max_mp": max_mp,
		"max_sp": max_sp,
		"attack": attack,
		"defense": defense,
	}


func grant_xp(amount: int) -> Dictionary:
	if amount <= 0:
		return {"leveled_up": false, "levels_gained": 0}
	xp += amount
	var levels_gained := 0
	while xp >= xp_to_next:
		xp -= xp_to_next
		level += 1
		levels_gained += 1
		qigong_points += 1
		xp_to_next = level * 100
	if levels_gained > 0:
		var eff := effective_stats()
		hp = eff["max_hp"]
		mp = eff["max_mp"]
		sp = eff["max_sp"]
	return {"leveled_up": levels_gained > 0, "levels_gained": levels_gained}


func allocate_qigong(qigong_id: String) -> Dictionary:
	if not qigong.has(qigong_id):
		return {"ok": false, "error": "未知气功：%s" % qigong_id}
	if qigong_points <= 0:
		return {"ok": false, "error": "可用气功点数不足。"}
	qigong_points -= 1
	qigong[qigong_id] = int(qigong[qigong_id]) + 1
	var eff := effective_stats()
	hp = mini(hp, eff["max_hp"])
	return {"ok": true}


func add_item(item_id: String, quantity: int = 1) -> Dictionary:
	if quantity <= 0 or not ITEM_CATALOG.has(item_id):
		return {"ok": false, "error": "无效物品：%s" % item_id}
	var item_def: Dictionary = ITEM_CATALOG[item_id]
	if item_def.get("category") != "equipment":
		for entry: Dictionary in inventory:
			if entry["item_id"] == item_id:
				entry["quantity"] = int(entry["quantity"]) + quantity
				return {"ok": true}
		inventory.append({"item_id": item_id, "quantity": quantity})
		return {"ok": true}
	for _i: int in range(quantity):
		inventory.append({"item_id": item_id, "quantity": 1})
	return {"ok": true}


func get_item_quantity(item_id: String) -> int:
	var total := 0
	for entry: Dictionary in inventory:
		if entry["item_id"] == item_id:
			total += int(entry["quantity"])
	return total


func remove_item(item_id: String, quantity: int = 1) -> bool:
	if quantity <= 0 or get_item_quantity(item_id) < quantity:
		return false
	var remaining := quantity
	for index: int in range(inventory.size() - 1, -1, -1):
		if inventory[index]["item_id"] != item_id:
			continue
		var stack_qty := int(inventory[index]["quantity"])
		if stack_qty <= remaining:
			remaining -= stack_qty
			inventory.remove_at(index)
		else:
			inventory[index]["quantity"] = stack_qty - remaining
			remaining = 0
		if remaining == 0:
			break
	return true


func use_consumable(item_id: String) -> Dictionary:
	if not ITEM_CATALOG.has(item_id):
		return {"ok": false, "error": "未知物品。"}
	var item_def: Dictionary = ITEM_CATALOG[item_id]
	if item_def.get("category") != "consumable":
		return {"ok": false, "error": "该物品不可直接使用。"}
	if get_item_quantity(item_id) <= 0:
		return {"ok": false, "error": "背包中没有 %s。" % item_def["name"]}
	var eff := effective_stats()
	var heal_hp := int(item_def.get("heal_hp", 0))
	var heal_mp := int(item_def.get("heal_mp", 0))
	if heal_hp > 0 and hp >= eff["max_hp"] and heal_mp == 0:
		return {"ok": false, "error": "生命值已满。"}
	if heal_mp > 0 and mp >= eff["max_mp"] and heal_hp == 0:
		return {"ok": false, "error": "内力值已满。"}
	remove_item(item_id, 1)
	hp = mini(eff["max_hp"], hp + heal_hp)
	mp = mini(eff["max_mp"], mp + heal_mp)
	return {"ok": true, "item_name": item_def["name"], "heal_hp": heal_hp, "heal_mp": heal_mp}


func equip_from_inventory(inventory_index: int) -> Dictionary:
	if inventory_index < 0 or inventory_index >= inventory.size():
		return {"ok": false, "error": "背包索引无效。"}
	var entry: Dictionary = inventory[inventory_index]
	var item_id: String = entry["item_id"]
	var item_def: Dictionary = ITEM_CATALOG.get(item_id, {})
	if item_def.get("category") != "equipment":
		return {"ok": false, "error": "该物品不是装备。"}
	var slot: String = str(item_def.get("slot", ""))
	if slot.is_empty():
		return {"ok": false, "error": "装备槽位无效。"}
	var previous_id: String = str(equipment.get(slot, ""))
	inventory.remove_at(inventory_index)
	if not previous_id.is_empty() and ITEM_CATALOG.has(previous_id):
		inventory.append({"item_id": previous_id, "quantity": 1})
	equipment[slot] = item_id
	var eff := effective_stats()
	hp = mini(hp, eff["max_hp"])
	mp = mini(mp, eff["max_mp"])
	return {"ok": true, "equipped": item_def["name"]}


func buy_item(item_id: String, quantity: int = 1) -> Dictionary:
	if quantity <= 0 or not ITEM_CATALOG.has(item_id):
		return {"ok": false, "error": "商品不存在。"}
	var item_def: Dictionary = ITEM_CATALOG[item_id]
	var unit_price := int(item_def.get("buy_price", 0))
	if unit_price <= 0:
		return {"ok": false, "error": "该物品不可购买。"}
	var total_cost := unit_price * quantity
	if silver < total_cost:
		return {"ok": false, "error": "银两不足（需要 %d 两）。" % total_cost}
	silver -= total_cost
	add_item(item_id, quantity)
	return {"ok": true, "item_name": item_def["name"], "cost": total_cost}


func sell_item(inventory_index: int) -> Dictionary:
	if inventory_index < 0 or inventory_index >= inventory.size():
		return {"ok": false, "error": "背包索引无效。"}
	var entry: Dictionary = inventory[inventory_index]
	var item_id: String = entry["item_id"]
	var item_def: Dictionary = ITEM_CATALOG.get(item_id, {})
	var sell_price := int(item_def.get("sell_price", 0))
	if sell_price <= 0:
		return {"ok": false, "error": "该物品不可出售。"}
	if int(entry["quantity"]) > 1:
		entry["quantity"] = int(entry["quantity"]) - 1
	else:
		inventory.remove_at(inventory_index)
	silver += sell_price
	return {"ok": true, "item_name": item_def["name"], "earned": sell_price}


func discard_item(inventory_index: int) -> Dictionary:
	if inventory_index < 0 or inventory_index >= inventory.size():
		return {"ok": false, "error": "背包索引无效。"}
	var entry: Dictionary = inventory[inventory_index]
	var item_id: String = entry["item_id"]
	var item_def: Dictionary = ITEM_CATALOG.get(item_id, {})
	if int(entry["quantity"]) > 1:
		entry["quantity"] = int(entry["quantity"]) - 1
	else:
		inventory.remove_at(inventory_index)
	return {"ok": true, "item_name": str(item_def.get("name", item_id))}


func accept_quest() -> Dictionary:
	if quest.get("status") != "not_started":
		return {"ok": false, "error": "当前任务已接取或已完成。"}
	quest["status"] = "in_progress"
	quest["kills"] = 0
	return {"ok": true}


func record_monster_kill(monster_name: String = "") -> Dictionary:
	total_kills += 1
	var main_done := false
	var bounty_done := false
	var qianzhu_done := false
	var daily_done := false
	if quest.get("status") == "in_progress":
		quest["kills"] = mini(int(quest["target_kills"]), int(quest["kills"]) + 1)
		if int(quest["kills"]) >= int(quest["target_kills"]):
			quest["status"] = "completed"
			main_done = true
	if bounty_quest.get("status") == "in_progress" and monster_name == "山狼头领":
		bounty_quest["kills"] = mini(int(bounty_quest["target_kills"]), int(bounty_quest["kills"]) + 1)
		if int(bounty_quest["kills"]) >= int(bounty_quest["target_kills"]):
			bounty_quest["status"] = "completed"
			bounty_done = true
	if qianzhu_quest.get("status") == "in_progress" and monster_name in ["竹林巨兽", "苍狼王"]:
		qianzhu_quest["kills"] = mini(int(qianzhu_quest["target_kills"]), int(qianzhu_quest["kills"]) + 1)
		if int(qianzhu_quest["kills"]) >= int(qianzhu_quest["target_kills"]):
			qianzhu_quest["status"] = "completed"
			qianzhu_done = true
	if daily_practice.get("state") == "in_progress":
		daily_practice["kills"] = mini(int(daily_practice["target_kills"]), int(daily_practice["kills"]) + 1)
		if int(daily_practice["kills"]) >= int(daily_practice["target_kills"]):
			daily_practice["state"] = "completed"
			daily_done = true
	return {
		"quest_completed": main_done,
		"bounty_completed": bounty_done,
		"qianzhu_completed": qianzhu_done,
		"daily_completed": daily_done,
	}


func accept_qianzhu_quest() -> Dictionary:
	if qianzhu_quest.get("status") != "not_started":
		return {"ok": false, "error": "千竹岭任务已接取或已完成。"}
	qianzhu_quest["status"] = "in_progress"
	qianzhu_quest["kills"] = 0
	return {"ok": true}


func turn_in_qianzhu_quest() -> Dictionary:
	if qianzhu_quest.get("status") != "completed":
		return {"ok": false, "error": "千竹岭任务尚未达成目标。"}
	qianzhu_quest["status"] = "rewarded"
	var reward_silver := int(qianzhu_quest.get("reward_silver", 800))
	var reward_xp := int(qianzhu_quest.get("reward_xp", 300))
	var reward_item := str(qianzhu_quest.get("reward_item", "material_enhance_stone"))
	var reward_qty := int(qianzhu_quest.get("reward_item_qty", 2))
	silver += reward_silver
	var level_result := grant_xp(reward_xp)
	if not reward_item.is_empty():
		add_item(reward_item, reward_qty)
	return {
		"ok": true,
		"silver": reward_silver,
		"xp": reward_xp,
		"reward_item": reward_item,
		"reward_qty": reward_qty,
		"leveled_up": level_result["leveled_up"],
	}


func accept_bounty_quest() -> Dictionary:
	if rank < 1:
		return {"ok": false, "error": "需先完成一转晋级才可接取山狼悬赏。"}
	if bounty_quest.get("status") != "not_started":
		return {"ok": false, "error": "悬赏任务已接取或待交付。"}
	bounty_quest["status"] = "in_progress"
	bounty_quest["kills"] = 0
	return {"ok": true}


func turn_in_bounty_quest() -> Dictionary:
	if bounty_quest.get("status") != "completed":
		return {"ok": false, "error": "尚未击败山狼头领。"}
	var reward_silver := int(bounty_quest.get("reward_silver", 300))
	var reward_xp := int(bounty_quest.get("reward_xp", 150))
	var reward_item := str(bounty_quest.get("reward_item", "material_enhance_stone"))
	silver += reward_silver
	var level_result := grant_xp(reward_xp)
	if not reward_item.is_empty():
		add_item(reward_item, 1)
	bounty_quest["status"] = "not_started"
	bounty_quest["kills"] = 0
	return {
		"ok": true,
		"silver": reward_silver,
		"xp": reward_xp,
		"reward_item": reward_item,
		"leveled_up": level_result["leveled_up"],
	}


func turn_in_quest() -> Dictionary:
	if quest.get("status") != "completed":
		return {"ok": false, "error": "任务尚未达成目标。"}
	quest["status"] = "rewarded"
	var reward_silver := int(quest.get("reward_silver", 0))
	var reward_xp := int(quest.get("reward_xp", 0))
	var reward_item: String = str(quest.get("reward_item", ""))
	silver += reward_silver
	var level_result := grant_xp(reward_xp)
	if not reward_item.is_empty():
		add_item(reward_item, 1)
	return {
		"ok": true,
		"silver": reward_silver,
		"xp": reward_xp,
		"reward_item": reward_item,
		"leveled_up": level_result["leveled_up"],
	}


func enhance_equipped(slot: String) -> Dictionary:
	if not slot in ["weapon", "body"]:
		return {"ok": false, "error": "只能强化武器或防具。"}
	var item_id: String = str(equipment.get(slot, ""))
	if item_id.is_empty() or not ITEM_CATALOG.has(item_id):
		return {"ok": false, "error": "该槽位未穿戴装备。"}
	var current_lv := int(equipment_enhance.get(slot, 0))
	if current_lv >= 5:
		return {"ok": false, "error": "已达到当前最高强化等级（+5）。"}
	var stone_qty := get_item_quantity("material_enhance_stone")
	if stone_qty < 1:
		return {"ok": false, "error": "缺少强化石（可在补给商购买或击败山狼头领获取）。"}
	var cost := (current_lv + 1) * 100
	if silver < cost:
		return {"ok": false, "error": "银两不足（需要 %d 两）。" % cost}
	remove_item("material_enhance_stone", 1)
	silver -= cost
	equipment_enhance[slot] = current_lv + 1
	return {
		"ok": true,
		"slot": slot,
		"item_name": str(ITEM_CATALOG[item_id]["name"]),
		"new_level": current_lv + 1,
		"cost": cost,
	}


func deposit_silver(amount: int) -> Dictionary:
	if amount <= 0 or silver < amount:
		return {"ok": false, "error": "随身银两不足。"}
	silver -= amount
	warehouse_silver += amount
	return {"ok": true, "amount": amount}


func withdraw_silver(amount: int) -> Dictionary:
	if amount <= 0 or warehouse_silver < amount:
		return {"ok": false, "error": "仓库银两不足。"}
	warehouse_silver -= amount
	silver += amount
	return {"ok": true, "amount": amount}


func deposit_item(inventory_index: int) -> Dictionary:
	if inventory_index < 0 or inventory_index >= inventory.size():
		return {"ok": false, "error": "背包索引无效。"}
	var entry: Dictionary = inventory[inventory_index]
	var item_id: String = entry["item_id"]
	var item_def: Dictionary = ITEM_CATALOG.get(item_id, {})
	if int(entry["quantity"]) > 1:
		entry["quantity"] = int(entry["quantity"]) - 1
	else:
		inventory.remove_at(inventory_index)
	_add_to_list(warehouse_items, item_id, 1)
	return {"ok": true, "item_name": str(item_def.get("name", item_id))}


func withdraw_item(warehouse_index: int) -> Dictionary:
	if warehouse_index < 0 or warehouse_index >= warehouse_items.size():
		return {"ok": false, "error": "仓库索引无效。"}
	var entry: Dictionary = warehouse_items[warehouse_index]
	var item_id: String = entry["item_id"]
	var item_def: Dictionary = ITEM_CATALOG.get(item_id, {})
	if int(entry["quantity"]) > 1:
		entry["quantity"] = int(entry["quantity"]) - 1
	else:
		warehouse_items.remove_at(warehouse_index)
	add_item(item_id, 1)
	return {"ok": true, "item_name": str(item_def.get("name", item_id))}


func _add_to_list(list: Array[Dictionary], item_id: String, quantity: int) -> void:
	var item_def: Dictionary = ITEM_CATALOG.get(item_id, {})
	if item_def.get("category") != "equipment":
		for entry: Dictionary in list:
			if entry["item_id"] == item_id:
				entry["quantity"] = int(entry["quantity"]) + quantity
				return
	for _i: int in range(quantity):
		list.append({"item_id": item_id, "quantity": 1 if item_def.get("category") == "equipment" else quantity})
		if item_def.get("category") != "equipment":
			return


func advance_rank() -> Dictionary:
	if rank >= 1:
		return {"ok": false, "error": "已完成一转晋级。"}
	if level < 2 or quest.get("status") != "rewarded":
		return {"ok": false, "error": "一转条件：达到 Lv.2 且完成 [泫勃除妖] 任务。"}
	rank = 1
	qigong_points += 1
	base_stats["max_hp"] = int(base_stats["max_hp"]) + 15
	base_stats["attack"] = int(base_stats["attack"]) + 4
	base_stats["defense"] = int(base_stats["defense"]) + 3
	skill_2 = {
		"id": "adv01_sword_aoe",
		"name": "长虹贯日·二式",
		"mp_cost": 22,
		"cooldown": 5.0,
		"damage_multiplier": 2.45,
		"range": 3.8,
		"aoe_radius": 3.0,
	}
	var eff := effective_stats()
	hp = eff["max_hp"]
	mp = eff["max_mp"]
	return {"ok": true, "skill_name": skill_2["name"]}


func socket_gem(slot: String, stone_id: String) -> Dictionary:
	if not slot in EQUIPMENT_SLOTS:
		return {"ok": false, "error": "装备槽位无效。"}
	var item_id: String = str(equipment.get(slot, ""))
	if item_id.is_empty() or not ITEM_CATALOG.has(item_id):
		return {"ok": false, "error": "该槽位未穿戴装备，无法合成宝石。"}
	if not stone_id in ["stone_diamond", "stone_cold_jade"]:
		return {"ok": false, "error": "无效的合成宝石。"}
	if stone_id == "stone_diamond" and not slot in ["weapon", "ring"]:
		return {"ok": false, "error": "金刚石只能镶嵌在武器或戒指上。"}
	if stone_id == "stone_cold_jade" and slot in ["weapon", "ring"]:
		return {"ok": false, "error": "寒玉石只能镶嵌在防具或项链上。"}
	var sockets: Array = equipment_sockets.get(slot, [])
	if sockets.size() >= 2:
		return {"ok": false, "error": "该装备槽位宝石已满（2 / 2）。"}
	if get_item_quantity(stone_id) < 1:
		return {"ok": false, "error": "缺少 %s。" % str(ITEM_CATALOG[stone_id]["name"])}
	if silver < 150:
		return {"ok": false, "error": "银两不足（合成需 150 两）。"}
	remove_item(stone_id, 1)
	silver -= 150
	sockets.append(stone_id)
	equipment_sockets[slot] = sockets
	return {
		"ok": true,
		"slot": slot,
		"item_name": str(ITEM_CATALOG[item_id]["name"]),
		"stone_name": str(ITEM_CATALOG[stone_id]["name"]),
		"count": sockets.size(),
	}


func advance_rank_2(chosen_route: String) -> Dictionary:
	if rank >= 2:
		return {"ok": false, "error": "已完成二转晋级。"}
	if rank < 1:
		return {"ok": false, "error": "需先完成一转晋级。"}
	if not chosen_route in ["lawful", "evil"]:
		return {"ok": false, "error": "请选择正派（lawful）或邪派（evil）路线。"}
	if level < 3 or qianzhu_quest.get("status") != "rewarded":
		return {"ok": false, "error": "二转条件：达到 Lv.3 且完成 [千竹清剿] 任务。"}
	rank = 2
	route = chosen_route
	qigong_points += 2
	if chosen_route == "lawful":
		base_stats["max_hp"] = int(base_stats["max_hp"]) + 30
		base_stats["attack"] = int(base_stats["attack"]) + 6
		base_stats["defense"] = int(base_stats["defense"]) + 6
		skill_3 = {
			"id": "adv02_lawful_sword",
			"name": "太极剑气·正",
			"mp_cost": 30,
			"cooldown": 7.0,
			"damage_multiplier": 3.1,
			"range": 4.5,
			"aoe_radius": 3.6,
			"heal_hp": 40,
		}
	else:
		base_stats["max_hp"] = int(base_stats["max_hp"]) + 20
		base_stats["attack"] = int(base_stats["attack"]) + 10
		base_stats["defense"] = int(base_stats["defense"]) + 3
		skill_3 = {
			"id": "adv02_evil_sword",
			"name": "狂魔血斩·邪",
			"mp_cost": 30,
			"cooldown": 7.0,
			"damage_multiplier": 3.55,
			"range": 4.5,
			"aoe_radius": 3.6,
			"heal_hp": 0,
		}
	var eff := effective_stats()
	hp = eff["max_hp"]
	mp = eff["max_mp"]
	return {"ok": true, "route": route, "skill_name": skill_3["name"]}


func advance_rank_3() -> Dictionary:
	if rank >= 3:
		return {"ok": false, "error": "已完成三转晋级。"}
	if rank < 2 or not route in ["lawful", "evil"]:
		return {"ok": false, "error": "需先完成二转并选择正邪路线。"}
	if level < 4 or total_kills < 6:
		return {"ok": false, "error": "三转条件：达到 Lv.4 且累计击败 6 只妖兽。"}
	rank = 3
	qigong_points += 3
	base_stats["max_hp"] = int(base_stats["max_hp"]) + 50
	base_stats["attack"] = int(base_stats["attack"]) + 12
	base_stats["defense"] = int(base_stats["defense"]) + 10
	add_item("cape_xuanming", 1)
	if route == "lawful":
		skill_4 = {
			"id": "adv03_lawful_sword",
			"name": "天外飞仙·正",
			"mp_cost": 42,
			"cooldown": 9.0,
			"damage_multiplier": 4.2,
			"range": 5.2,
			"aoe_radius": 4.2,
			"heal_hp": 80,
		}
	else:
		skill_4 = {
			"id": "adv03_evil_sword",
			"name": "灭世魔狱·邪",
			"mp_cost": 42,
			"cooldown": 9.0,
			"damage_multiplier": 4.8,
			"range": 5.2,
			"aoe_radius": 4.2,
			"heal_hp": 0,
		}
	var eff := effective_stats()
	hp = eff["max_hp"]
	mp = eff["max_mp"]
	return {"ok": true, "skill_name": skill_4["name"], "reward_cape": "玄冥披风"}


func merit_title() -> String:
	if martial_merit >= 600:
		return "一代宗师"
	if martial_merit >= 300:
		return "武林名宿"
	if martial_merit >= 100:
		return "江湖新秀"
	return "初出茅庐"


func grant_merit(amount: int) -> int:
	if amount > 0:
		martial_merit += amount
	return martial_merit


func advance_rank_4() -> Dictionary:
	if rank >= 4:
		return {"ok": false, "error": "已完成四转升天晋级。"}
	if rank < 3:
		return {"ok": false, "error": "需先完成三转晋级。"}
	if level < 5 or martial_merit < 100:
		return {"ok": false, "error": "四转条件：达到 Lv.5 且武勋值达到 100（击败高阶妖兽或首领获取）。"}
	rank = 4
	qigong_points += 4
	base_stats["max_hp"] = int(base_stats["max_hp"]) + 80
	base_stats["attack"] = int(base_stats["attack"]) + 18
	base_stats["defense"] = int(base_stats["defense"]) + 15
	if route == "lawful":
		skill_4 = {
			"id": "ascended_lawful_sword",
			"name": "九天玄剑·升天",
			"mp_cost": 45,
			"cooldown": 7.5,
			"damage_multiplier": 5.5,
			"range": 5.8,
			"aoe_radius": 4.8,
			"heal_hp": 120,
		}
	else:
		skill_4 = {
			"id": "ascended_evil_sword",
			"name": "血魔灭世·升天",
			"mp_cost": 45,
			"cooldown": 7.5,
			"damage_multiplier": 6.2,
			"range": 5.8,
			"aoe_radius": 4.8,
			"heal_hp": 0,
		}
	var eff := effective_stats()
	hp = eff["max_hp"]
	mp = eff["max_mp"]
	return {"ok": true, "skill_name": skill_4["name"], "title": merit_title()}


func join_or_create_sect(sect_name: String) -> Dictionary:
	if bool(sect.get("joined", false)):
		return {"ok": false, "error": "已加入门派 [%s]。" % str(sect.get("name", ""))}
	var trimmed := sect_name.strip_edges()
	if trimmed.length() < 2 or trimmed.length() > 10:
		return {"ok": false, "error": "门派名称需为 2～10 个字符。"}
	sect = {
		"joined": true,
		"name": trimmed,
		"rank": 1,
		"contribution": 50,
	}
	return {"ok": true, "name": trimmed}


func accept_daily_practice() -> Dictionary:
	if not bool(sect.get("joined", false)):
		return {"ok": false, "error": "需先加入门派才能接取门派修行。"}
	if daily_practice.get("state") != "not_started":
		return {"ok": false, "error": "当前修行已在进行或待交付。"}
	daily_practice["state"] = "in_progress"
	daily_practice["kills"] = 0
	return {"ok": true}


func turn_in_daily_practice() -> Dictionary:
	if daily_practice.get("state") != "completed":
		return {"ok": false, "error": "每日修行尚未达成 5 次击杀目标。"}
	daily_practice["state"] = "not_started"
	daily_practice["kills"] = 0
	sect["contribution"] = int(sect.get("contribution", 0)) + 100
	if int(sect["contribution"]) >= 200:
		sect["rank"] = 2
	silver += 250
	var lv_res := grant_xp(200)
	return {"ok": true, "contribution": 100, "xp": 200, "silver": 250, "leveled_up": lv_res["leveled_up"]}


func redeem_sect_reward(item_id: String) -> Dictionary:
	if not bool(sect.get("joined", false)):
		return {"ok": false, "error": "需先加入门派。"}
	var prices := {
		"material_enhance_stone": 40,
		"stone_diamond": 60,
		"stone_cold_jade": 60,
		"armor_xuanming_robe": 180,
	}
	if not prices.has(item_id):
		return {"ok": false, "error": "门派宝库没有此物品。"}
	var cost: int = prices[item_id]
	var cur := int(sect.get("contribution", 0))
	if cur < cost:
		return {"ok": false, "error": "门派贡献不足（需要 %d 点）。" % cost}
	sect["contribution"] = cur - cost
	add_item(item_id, 1)
	return {"ok": true, "item_name": str(ITEM_CATALOG[item_id]["name"]), "cost": cost}
