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
	"material_luck_charm": {
		"name": "幸运符",
		"category": "material",
		"buy_price": 220,
		"sell_price": 80,
		"description": "铁匠铺强化时使用，提升 +20% 强化成功率",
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
	"weapon_sword_true_xuanming": {
		"name": "真·玄冥神剑",
		"category": "equipment",
		"slot": "weapon",
		"attack_bonus": 48,
		"defense_bonus": 0,
		"hp_bonus": 60,
		"buy_price": 0,
		"sell_price": 1200,
		"description": "提真神兵，攻击 +48，生命上限 +60",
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
	"armor_liuzheng_plate": {
		"name": "柳正重甲",
		"category": "equipment",
		"slot": "body",
		"attack_bonus": 0,
		"defense_bonus": 18,
		"hp_bonus": 65,
		"buy_price": 0,
		"sell_price": 380,
		"description": "柳正关高阶战甲，防御 +18，生命上限 +65",
	},
	"ring_liuzheng_blood": {
		"name": "血狼妖戒",
		"category": "equipment",
		"slot": "ring",
		"attack_bonus": 10,
		"defense_bonus": 0,
		"hp_bonus": 25,
		"buy_price": 0,
		"sell_price": 320,
		"description": "血狼妖精魂凝炼之戒，攻击 +10，生命上限 +25",
	},
	"necklace_liuzheng_jade": {
		"name": "镇关玉佩",
		"category": "equipment",
		"slot": "necklace",
		"attack_bonus": 2,
		"defense_bonus": 10,
		"hp_bonus": 45,
		"buy_price": 0,
		"sell_price": 340,
		"description": "柳正关守卫信物，攻击 +2，防御 +10，生命上限 +45",
	},
	"gather_spirit_herb": {
		"name": "灵草",
		"category": "material",
		"buy_price": 0,
		"sell_price": 30,
		"description": "野外采集草药，2 份可炼制金创药（小）×2",
	},
	"gather_bamboo_shoot": {
		"name": "翠竹心",
		"category": "material",
		"buy_price": 0,
		"sell_price": 35,
		"description": "野外采集竹灵，2 份可炼制人参 ×2",
	},
	"gather_iron_ore": {
		"name": "玄铁矿",
		"category": "material",
		"buy_price": 0,
		"sell_price": 45,
		"description": "野外采集矿石，3 份可炼制强化石 ×1",
	},
	"bracer_iron": {
		"name": "玄铁护腕",
		"category": "equipment",
		"slot": "bracer_l",
		"attack_bonus": 3,
		"defense_bonus": 6,
		"hp_bonus": 20,
		"buy_price": 400,
		"sell_price": 160,
		"description": "精锻左护腕，攻击 +3，防御 +6，生命 +20",
	},
	"bracer_jade": {
		"name": "翠玉右腕",
		"category": "equipment",
		"slot": "bracer_r",
		"attack_bonus": 4,
		"defense_bonus": 6,
		"hp_bonus": 20,
		"buy_price": 420,
		"sell_price": 170,
		"description": "翠玉右护腕，攻击 +4，防御 +6，生命 +20",
	},
	"earring_jade": {
		"name": "碧玉左耳环",
		"category": "equipment",
		"slot": "earring_l",
		"attack_bonus": 3,
		"defense_bonus": 3,
		"hp_bonus": 30,
		"buy_price": 450,
		"sell_price": 180,
		"description": "左耳饰品，攻击 +3，防御 +3，生命 +30",
	},
	"earring_crimson": {
		"name": "赤血右耳环",
		"category": "equipment",
		"slot": "earring_r",
		"attack_bonus": 5,
		"defense_bonus": 2,
		"hp_bonus": 30,
		"buy_price": 480,
		"sell_price": 190,
		"description": "右耳饰品，攻击 +5，防御 +2，生命 +30",
	},
	"ring_second_band": {
		"name": "天罡右戒",
		"category": "equipment",
		"slot": "ring_r",
		"attack_bonus": 8,
		"defense_bonus": 2,
		"hp_bonus": 25,
		"buy_price": 600,
		"sell_price": 240,
		"description": "右手指环，攻击 +8，防御 +2，生命 +25",
	},
	"cape_liuli": {
		"name": "琉璃宗门披风",
		"category": "equipment",
		"slot": "cape",
		"attack_bonus": 12,
		"defense_bonus": 16,
		"hp_bonus": 150,
		"buy_price": 0,
		"sell_price": 800,
		"description": "琉璃剑宗制式披风，攻击 +12，防御 +16，生命 +150",
	},
	"cape_shenglong": {
		"name": "升龙纪念披风",
		"category": "equipment",
		"slot": "aux_cape",
		"attack_bonus": 15,
		"defense_bonus": 18,
		"hp_bonus": 200,
		"buy_price": 1200,
		"sell_price": 480,
		"description": "辅助装饰披风，攻击 +15，防御 +18，生命 +200",
	},
	"cape_hunyuan": {
		"name": "混元披风",
		"category": "equipment",
		"slot": "cape",
		"attack_bonus": 18,
		"defense_bonus": 22,
		"hp_bonus": 240,
		"buy_price": 0,
		"sell_price": 1000,
		"description": "高阶混元披风，攻击 +18，防御 +22，生命 +240",
	},
	"cape_yanhuang": {
		"name": "炎黄披风",
		"category": "equipment",
		"slot": "aux_cape",
		"attack_bonus": 22,
		"defense_bonus": 25,
		"hp_bonus": 300,
		"buy_price": 0,
		"sell_price": 1200,
		"description": "升天尊享辅助披风，攻击 +22，防御 +25，生命 +300",
	},
	"orb_attack_t1": {
		"name": "破军宝珠·初",
		"category": "orb",
		"orb_type": "attack",
		"orb_tier": 1,
		"attack_bonus": 8,
		"defense_bonus": 0,
		"hp_bonus": 0,
		"buy_price": 800,
		"sell_price": 300,
		"description": "一档攻击宝珠，镶入宝珠位攻击 +8",
	},
	"orb_attack_t4": {
		"name": "破军宝珠·极",
		"category": "orb",
		"orb_type": "attack",
		"orb_tier": 4,
		"attack_bonus": 32,
		"defense_bonus": 4,
		"hp_bonus": 60,
		"buy_price": 0,
		"sell_price": 1500,
		"description": "四档极品攻击宝珠，攻击 +32，防御 +4，生命 +60",
	},
	"orb_defense_t1": {
		"name": "玄武宝珠·初",
		"category": "orb",
		"orb_type": "defense",
		"orb_tier": 1,
		"attack_bonus": 0,
		"defense_bonus": 8,
		"hp_bonus": 40,
		"buy_price": 800,
		"sell_price": 300,
		"description": "一档防御宝珠，防御 +8，生命 +40",
	},
	"orb_hp_t1": {
		"name": "长生宝珠·初",
		"category": "orb",
		"orb_type": "hp",
		"orb_tier": 1,
		"attack_bonus": 0,
		"defense_bonus": 2,
		"hp_bonus": 120,
		"buy_price": 800,
		"sell_price": 300,
		"description": "一档气血宝珠，生命 +120，防御 +2",
	},
	"material_fire_stone": {
		"name": "火属性石",
		"category": "material",
		"buy_price": 300,
		"sell_price": 120,
		"description": "为武器或防具赋予火属性（最高10阶）",
	},
	"material_poison_stone": {
		"name": "毒属性石",
		"category": "material",
		"buy_price": 300,
		"sell_price": 120,
		"description": "为武器或防具赋予毒属性（最高10阶）",
	},
	"material_awakening_stone": {
		"name": "四神觉醒石",
		"category": "material",
		"buy_price": 500,
		"sell_price": 200,
		"description": "用于武器/防具四神觉醒（最高5阶）",
	},
	"material_jade_qiyu": {
		"name": "奇玉",
		"category": "material",
		"buy_price": 450,
		"sell_price": 180,
		"description": "用于装备奇玉镶嵌（单槽定值强化）",
	},
	"material_evolution_core": {
		"name": "进化结晶",
		"category": "material",
		"buy_price": 800,
		"sell_price": 320,
		"description": "用于装备二阶进化，大幅提升基础威能",
	},
	"consumable_tianchi_elixir": {
		"name": "天池神丹",
		"category": "consumable",
		"buy_price": 400,
		"sell_price": 160,
		"description": "临时附加提升神丹（最多叠加4层，每层攻击+15/防御+10）",
	},
}

const QIGONG_DEFINITIONS := [
	{"id": "changhong", "name": "长虹贯日", "effect": "每点 +2 攻击力"},
	{"id": "hushen", "name": "护身罡气", "effect": "每点 +2 防御力"},
	{"id": "yihua", "name": "移花接木", "effect": "每点 +15 生命上限"},
]
const CLASS_QIGONG_MAP := {
	"sword": {"id": "jian_xin", "name": "剑心通明", "effect": "剑客专精：每点 +2 攻击、+3% 技能暴击"},
	"blade": {"id": "kuang_dao", "name": "霸体刀意", "effect": "刀客专精：每点 +3 防御、+12 生命上限"},
	"spear": {"id": "po_jun", "name": "灵动枪魂", "effect": "枪客专精：每点 +3 攻击、+1% 暴击"},
	"physician": {"id": "miao_shou", "name": "妙手回春", "effect": "医师专精：每点 +18 内力上限、+5 技能治疗"},
}

var identity: Dictionary = {}
var class_name_cn: String = "剑客"
var level: int = 1
var rank: int = 0
var route: String = "unselected"
var xp: int = 0
var xp_to_next: int = 100
var qigong_points: int = 0
var qigong: Dictionary = {
	"changhong": 0, "hushen": 0, "yihua": 0,
	"jian_xin": 0, "kuang_dao": 0, "po_jun": 0, "miao_shou": 0,
}
var base_stats: Dictionary = {"max_hp": 133, "max_mp": 118, "max_sp": 100, "attack": 11, "defense": 11}
var hp: int = 133
var mp: int = 118
var sp: int = 100
const EQUIPMENT_SLOTS := [
	"weapon", "body", "inner_armor", "boots",
	"necklace", "ring", "ring_r", "bracer_l", "bracer_r", "earring_l", "earring_r",
	"cape", "aux_cape", "orb",
]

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
	"ring_r": "",
	"bracer_l": "",
	"bracer_r": "",
	"earring_l": "",
	"earring_r": "",
	"cape": "",
	"aux_cape": "",
	"orb": "",
}
var equipment_enhance: Dictionary = {"weapon": 0, "body": 0, "inner_armor": 0, "boots": 0, "bracer_l": 0, "bracer_r": 0, "cape": 0}
var equipment_sockets: Dictionary = {
	"weapon": [], "body": [], "inner_armor": [], "boots": [],
	"necklace": [], "ring": [], "ring_r": [], "bracer_l": [], "bracer_r": [], "earring_l": [], "earring_r": [],
	"cape": [], "aux_cape": [], "orb": [],
}
var equipment_element: Dictionary = {}
var equipment_awakening: Dictionary = {}
var equipment_jade: Dictionary = {}
var equipment_evolution: Dictionary = {}
var orb_slots: Array[String] = ["", "", "", "", "", ""]
var tianchi_stacks: int = 0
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
var liuzheng_quest: Dictionary = {}
var sect: Dictionary = {"joined": false, "name": "", "rank": 0, "contribution": 0}
var daily_practice: Dictionary = {"state": "not_started", "kills": 0, "target_kills": 5}
var location: Dictionary = {"map_id": "xuanbo_world", "position": [0.0, 0.0, 12.0], "yaw": 0.0}
var total_kills: int = 0
const ACHIEVEMENT_DEFS := [
	{"id": "ach_first_blood", "name": "初入江湖", "desc": "累计击杀 3 只妖兽", "reward_desc": "200 两银两"},
	{"id": "ach_wolf_slayer", "name": "除暴安良", "desc": "击败山狼头领或苍狼王", "reward_desc": "强化石 ×1"},
	{"id": "ach_boss_slayer", "name": "秘境屠魔", "desc": "击败秘境首领玄冥魔将", "reward_desc": "金刚石 ×1 + 寒玉石 ×1"},
	{"id": "ach_liuzheng_guardian", "name": "柳正镇守", "desc": "击败柳正镇关兽", "reward_desc": "幸运符 ×2 + 500 两银两"},
	{"id": "ach_codex_collector", "name": "百兽通鉴", "desc": "图鉴收录至少 4 种不同妖兽", "reward_desc": "500 两银两"},
	{"id": "ach_codex_master", "name": "万妖图录", "desc": "图鉴收录全部 11 种妖兽", "reward_desc": "1500 两 + 强化石 ×3 + 幸运符 ×2"},
]
const CODEX_MONSTERS := [
	"野猪", "竹林兽", "山狼头领", "竹林巨兽", "苍狼王", "玄冥魔将", "试炼竹妖", "试炼恶狼",
	"血狼妖", "铁甲竹魔", "柳正镇关兽",
]

var training_gate_best_kills: int = 0
var spirit_pet: Dictionary = {"unlocked": false, "name": "苍狼灵宠", "active": false, "riding": false}
var codex_kills: Dictionary = {}
var best_hit_damage: int = 0
var claimed_achievements: Array[String] = []
var stored_enhance_level: int = 0
const MAX_CUSTOM_INT: int = 9007199254740991
var customization: Dictionary = {
	"format_version": 1,
	"revision": 0,
	"explicit": {},
	"latest_event_ref": null,
}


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
		"ring_r": "",
		"bracer_l": "",
		"bracer_r": "",
		"earring_l": "",
		"earring_r": "",
		"cape": "",
		"aux_cape": "",
		"orb": "",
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
	var skill_profile := _class_skill_profile(class_id, pc.class_name_cn)
	pc.skill = skill_profile["skill_1"].duplicate(true)
	pc.quest = _default_quest()
	pc.bounty_quest = _default_bounty_quest()
	pc.qianzhu_quest = _default_qianzhu_quest()
	pc.liuzheng_quest = _default_liuzheng_quest()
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


static func _default_liuzheng_quest() -> Dictionary:
	return {
		"id": "q004_liuzheng_clear",
		"title": "柳正剿妖",
		"description": "在柳正关击败 3 只高阶妖兽（血狼妖、铁甲竹魔或柳正镇关兽），回报柳正守卫。",
		"status": "not_started",
		"kills": 0,
		"target_kills": 3,
		"reward_xp": 480,
		"reward_silver": 1200,
		"reward_item": "necklace_liuzheng_jade",
		"reward_item_qty": 1,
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
	pc.rank = clampi(int(state.get("rank", 0)), 0, 12)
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
			"jian_xin": maxi(0, int(saved_qg.get("jian_xin", 0))),
			"kuang_dao": maxi(0, int(saved_qg.get("kuang_dao", 0))),
			"po_jun": maxi(0, int(saved_qg.get("po_jun", 0))),
			"miao_shou": maxi(0, int(saved_qg.get("miao_shou", 0))),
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
		for s_key: Variant in saved_enhance:
			pc.equipment_enhance[str(s_key)] = clampi(int(saved_enhance[s_key]), 0, ENHANCE_MAX_LEVEL)
	var saved_elem: Variant = state.get("equipment_element", {})
	if saved_elem is Dictionary:
		pc.equipment_element = saved_elem.duplicate(true)
	var saved_awak: Variant = state.get("equipment_awakening", {})
	if saved_awak is Dictionary:
		pc.equipment_awakening = saved_awak.duplicate(true)
	var saved_jade: Variant = state.get("equipment_jade", {})
	if saved_jade is Dictionary:
		pc.equipment_jade = saved_jade.duplicate(true)
	var saved_evo: Variant = state.get("equipment_evolution", {})
	if saved_evo is Dictionary:
		pc.equipment_evolution = saved_evo.duplicate(true)
	var saved_orbs: Variant = state.get("orb_slots", [])
	if saved_orbs is Array:
		for i: int in range(mini(6, saved_orbs.size())):
			pc.orb_slots[i] = str(saved_orbs[i])
	pc.tianchi_stacks = clampi(int(state.get("tianchi_stacks", 0)), 0, 4)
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
	var saved_liuzheng: Variant = state.get("liuzheng_quest", {})
	if saved_liuzheng is Dictionary and not saved_liuzheng.is_empty():
		pc.liuzheng_quest = saved_liuzheng.duplicate(true)
	else:
		pc.liuzheng_quest = _default_liuzheng_quest()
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
	pc.training_gate_best_kills = maxi(0, int(state.get("training_gate_best_kills", 0)))
	var saved_pet: Variant = state.get("spirit_pet", {})
	if saved_pet is Dictionary and not saved_pet.is_empty():
		pc.spirit_pet = {
			"unlocked": bool(saved_pet.get("unlocked", false)),
			"name": str(saved_pet.get("name", "苍狼灵宠")),
			"active": bool(saved_pet.get("active", false)),
			"riding": bool(saved_pet.get("riding", false)),
		}
	var saved_codex: Variant = state.get("codex_kills", {})
	if saved_codex is Dictionary:
		for m_name: Variant in saved_codex:
			var cnt := int(saved_codex[m_name])
			if cnt > 0:
				pc.codex_kills[str(m_name)] = cnt
	pc.best_hit_damage = maxi(0, int(state.get("best_hit_damage", 0)))
	var saved_ach: Variant = state.get("claimed_achievements", [])
	if saved_ach is Array:
		for a_id: Variant in saved_ach:
			if not str(a_id) in pc.claimed_achievements:
				pc.claimed_achievements.append(str(a_id))
	pc.stored_enhance_level = clampi(int(state.get("stored_enhance_level", 0)), 0, 5)
	var saved_cust: Variant = state.get("customization", {})
	if saved_cust is Dictionary and not saved_cust.is_empty():
		var exp_map: Dictionary = {}
		var raw_exp: Variant = saved_cust.get("explicit", {})
		if raw_exp is Dictionary:
			for k: Variant in raw_exp:
				var ks := str(k)
				if ks in ["max_hp", "max_mp", "max_sp", "attack", "defense"]:
					exp_map[ks] = clampi(int(raw_exp[k]), 0, MAX_CUSTOM_INT)
		pc.customization = {
			"format_version": 1,
			"revision": maxi(0, int(saved_cust.get("revision", 0))),
			"explicit": exp_map,
			"latest_event_ref": saved_cust.get("latest_event_ref", null),
		}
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
			"equipment_element": equipment_element.duplicate(true),
			"equipment_awakening": equipment_awakening.duplicate(true),
			"equipment_jade": equipment_jade.duplicate(true),
			"equipment_evolution": equipment_evolution.duplicate(true),
			"orb_slots": orb_slots.duplicate(),
			"tianchi_stacks": tianchi_stacks,
			"inventory": inventory.duplicate(true),
			"warehouse_items": warehouse_items.duplicate(true),
			"skill": skill.duplicate(true),
			"skill_2": skill_2.duplicate(true),
			"skill_3": skill_3.duplicate(true),
			"skill_4": skill_4.duplicate(true),
			"quest": quest.duplicate(true),
			"bounty_quest": bounty_quest.duplicate(true),
			"qianzhu_quest": qianzhu_quest.duplicate(true),
			"liuzheng_quest": liuzheng_quest.duplicate(true),
			"sect": sect.duplicate(true),
			"daily_practice": daily_practice.duplicate(true),
			"location": location.duplicate(true),
			"total_kills": total_kills,
			"training_gate_best_kills": training_gate_best_kills,
			"spirit_pet": spirit_pet.duplicate(true),
			"codex_kills": codex_kills.duplicate(true),
			"best_hit_damage": best_hit_damage,
			"claimed_achievements": claimed_achievements.duplicate(),
			"stored_enhance_level": stored_enhance_level,
			"customization": customization.duplicate(true),
		},
	}


func calculated_stats() -> Dictionary:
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
	var weapon_lv := int(equipment_enhance.get("weapon", 0))
	var body_lv := int(equipment_enhance.get("body", 0))
	var weapon_enhance_atk := weapon_lv * 3 + (3 if weapon_lv >= 5 else 0) + (maxi(0, weapon_lv - 8) * 5)
	var body_enhance_def := body_lv * 2 + (4 if body_lv >= 5 else 0) + (maxi(0, body_lv - 8) * 3)
	var body_enhance_hp := body_lv * 10
	for extra_slot: String in ["inner_armor", "boots", "bracer_l", "bracer_r", "cape"]:
		var elv := int(equipment_enhance.get(extra_slot, 0))
		body_enhance_def += elv * 2
		body_enhance_hp += elv * 8
	# Element, awakening, jade, evolution, orbs, and tianchi stacks
	var elem_atk := 0
	var awak_atk := 0
	var awak_def := 0
	var jade_atk := 0
	var jade_def := 0
	var jade_hp := 0
	var evo_atk := 0
	var evo_def := 0
	for slot: String in EQUIPMENT_SLOTS:
		var el_info: Variant = equipment_element.get(slot, {})
		if el_info is Dictionary and int(el_info.get("level", 0)) > 0:
			elem_atk += int(el_info["level"]) * 3
		var aw_info: Variant = equipment_awakening.get(slot, {})
		if aw_info is Dictionary and int(aw_info.get("stage", 0)) > 0:
			var st := int(aw_info["stage"])
			awak_atk += st * 6
			awak_def += st * 4
		var j_type := str(equipment_jade.get(slot, ""))
		if j_type == "atk":
			jade_atk += 12
		elif j_type == "def":
			jade_def += 10
		elif j_type == "hp":
			jade_hp += 100
		var evo_lv := int(equipment_evolution.get(slot, 0))
		if evo_lv > 0:
			evo_atk += evo_lv * 18
			evo_def += evo_lv * 12
	for orb_id: String in orb_slots:
		if not orb_id.is_empty() and ITEM_CATALOG.has(orb_id):
			var odef: Dictionary = ITEM_CATALOG[orb_id]
			equip_atk += int(odef.get("attack_bonus", 0))
			equip_def += int(odef.get("defense_bonus", 0))
			equip_hp += int(odef.get("hp_bonus", 0))
	var tianchi_atk := tianchi_stacks * 15
	var tianchi_def := tianchi_stacks * 10
	var pet_active: bool = bool(spirit_pet.get("unlocked", false)) and bool(spirit_pet.get("active", false))
	var pet_atk := 6 if pet_active else 0
	var pet_hp := 30 if pet_active else 0
	var max_hp := int(base_stats["max_hp"]) + (level - 1) * 18 + int(qigong.get("yihua", 0)) * 15 + int(qigong.get("kuang_dao", 0)) * 12 + equip_hp + body_enhance_hp + jade_hp + pet_hp
	var max_mp := int(base_stats["max_mp"]) + (level - 1) * 12 + int(qigong.get("miao_shou", 0)) * 18
	var max_sp := int(base_stats["max_sp"])
	var attack := int(base_stats["attack"]) + (level - 1) * 3 + equip_atk + weapon_enhance_atk + elem_atk + awak_atk + jade_atk + evo_atk + tianchi_atk + int(qigong.get("changhong", 0)) * 2 + int(qigong.get("jian_xin", 0)) * 2 + int(qigong.get("po_jun", 0)) * 3 + pet_atk
	var defense := int(base_stats["defense"]) + (level - 1) * 2 + equip_def + body_enhance_def + awak_def + jade_def + evo_def + tianchi_def + int(qigong.get("hushen", 0)) * 2 + int(qigong.get("kuang_dao", 0)) * 3
	return {
		"max_hp": max_hp,
		"max_mp": max_mp,
		"max_sp": max_sp,
		"attack": attack,
		"defense": defense,
	}


func effective_stats() -> Dictionary:
	var calc := calculated_stats()
	var exp_map: Dictionary = customization.get("explicit", {})
	for key: String in ["max_hp", "max_mp", "max_sp", "attack", "defense"]:
		if exp_map.has(key) and exp_map[key] != null:
			calc[key] = maxi(0, int(exp_map[key]))
	return calc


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


static func qigong_definitions_for_class(class_id: String) -> Array[Dictionary]:
	var defs: Array[Dictionary] = []
	for base_qg: Dictionary in QIGONG_DEFINITIONS:
		defs.append(base_qg)
	var archetype := "sword"
	if class_id in ["blade", "han_feiguan", "fighter"]:
		archetype = "blade"
	elif class_id in ["spear", "lu_fenglang", "archer", "mei_liuzhen"]:
		archetype = "spear"
	elif class_id in ["physician", "dongling_shennv", "musician"]:
		archetype = "physician"
	if CLASS_QIGONG_MAP.has(archetype):
		defs.append(CLASS_QIGONG_MAP[archetype])
	return defs


func qigong_crit_bonus() -> float:
	return float(int(qigong.get("jian_xin", 0))) * 0.03 + float(int(qigong.get("po_jun", 0))) * 0.01


func qigong_heal_bonus() -> int:
	return int(qigong.get("miao_shou", 0)) * 5


func allocate_qigong(qigong_id: String) -> Dictionary:
	var allowed := false
	for qg: Dictionary in qigong_definitions_for_class(str(identity.get("class_id", "sword"))):
		if qg["id"] == qigong_id:
			allowed = true
			break
	if not allowed or not qigong.has(qigong_id):
		return {"ok": false, "error": "未知或非本职业气功：%s" % qigong_id}
	if qigong_points <= 0:
		return {"ok": false, "error": "可用气功点数不足。"}
	qigong_points -= 1
	qigong[qigong_id] = int(qigong[qigong_id]) + 1
	var eff := effective_stats()
	hp = mini(hp, eff["max_hp"])
	mp = mini(mp, eff["max_mp"])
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


func record_damage_dealt(damage: int) -> void:
	if damage > best_hit_damage:
		best_hit_damage = damage


func record_monster_kill(monster_name: String = "") -> Dictionary:
	total_kills += 1
	if not monster_name.is_empty():
		codex_kills[monster_name] = int(codex_kills.get(monster_name, 0)) + 1
	var main_done := false
	var bounty_done := false
	var qianzhu_done := false
	var liuzheng_done := false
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
	if liuzheng_quest.get("status") == "in_progress" and monster_name in ["血狼妖", "铁甲竹魔", "柳正镇关兽"]:
		liuzheng_quest["kills"] = mini(int(liuzheng_quest["target_kills"]), int(liuzheng_quest["kills"]) + 1)
		if int(liuzheng_quest["kills"]) >= int(liuzheng_quest["target_kills"]):
			liuzheng_quest["status"] = "completed"
			liuzheng_done = true
	if daily_practice.get("state") == "in_progress":
		daily_practice["kills"] = mini(int(daily_practice["target_kills"]), int(daily_practice["kills"]) + 1)
		if int(daily_practice["kills"]) >= int(daily_practice["target_kills"]):
			daily_practice["state"] = "completed"
			daily_done = true
	return {
		"quest_completed": main_done,
		"bounty_completed": bounty_done,
		"qianzhu_completed": qianzhu_done,
		"liuzheng_completed": liuzheng_done,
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


func accept_liuzheng_quest() -> Dictionary:
	if liuzheng_quest.get("status") != "not_started":
		return {"ok": false, "error": "柳正关任务已接取或已完成。"}
	liuzheng_quest["status"] = "in_progress"
	liuzheng_quest["kills"] = 0
	return {"ok": true}


func turn_in_liuzheng_quest() -> Dictionary:
	if liuzheng_quest.get("status") != "completed":
		return {"ok": false, "error": "柳正关任务尚未达成目标。"}
	liuzheng_quest["status"] = "rewarded"
	var reward_silver := int(liuzheng_quest.get("reward_silver", 1200))
	var reward_xp := int(liuzheng_quest.get("reward_xp", 480))
	var reward_item := str(liuzheng_quest.get("reward_item", "necklace_liuzheng_jade"))
	var reward_qty := int(liuzheng_quest.get("reward_item_qty", 1))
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


const ENHANCE_MAX_LEVEL: int = 15


static func enhance_success_rate(next_level: int, use_charm: bool = false) -> int:
	var base_rate := 100
	match next_level:
		4: base_rate = 85
		5: base_rate = 70
		6: base_rate = 55
		7: base_rate = 40
		8: base_rate = 25
		9: base_rate = 20
		10: base_rate = 16
		11: base_rate = 13
		12: base_rate = 10
		13: base_rate = 8
		14: base_rate = 6
		15: base_rate = 5
		_: base_rate = 100
	if use_charm:
		base_rate = mini(100, base_rate + 20)
	return base_rate


func enhance_equipped(slot: String, use_charm: bool = false, deterministic_roll: float = -1.0) -> Dictionary:
	if not slot in ["weapon", "body", "inner_armor", "boots", "bracer_l", "bracer_r", "cape"]:
		return {"ok": false, "error": "该槽位不支持强化。"}
	var item_id: String = str(equipment.get(slot, ""))
	if item_id.is_empty() or not ITEM_CATALOG.has(item_id):
		return {"ok": false, "error": "该槽位未穿戴装备。"}
	var current_lv := int(equipment_enhance.get(slot, 0))
	if current_lv >= ENHANCE_MAX_LEVEL:
		return {"ok": false, "error": "已达到当前最高强化等级（+%d）。" % ENHANCE_MAX_LEVEL}
	var stone_qty := get_item_quantity("material_enhance_stone")
	if stone_qty < 1:
		return {"ok": false, "error": "缺少强化石（可在补给商购买或击败山狼头领获取）。"}
	if use_charm and get_item_quantity("material_luck_charm") < 1:
		return {"ok": false, "error": "缺少幸运符。"}
	var cost := (current_lv + 1) * 100
	if silver < cost:
		return {"ok": false, "error": "银两不足（需要 %d 两）。" % cost}
	remove_item("material_enhance_stone", 1)
	if use_charm:
		remove_item("material_luck_charm", 1)
	silver -= cost
	var next_lv := current_lv + 1
	var rate := enhance_success_rate(next_lv, use_charm)
	var roll: float = deterministic_roll if deterministic_roll >= 0.0 else randf() * 100.0
	var succeeded := roll < float(rate)
	if succeeded:
		equipment_enhance[slot] = next_lv
	return {
		"ok": true,
		"success": succeeded,
		"slot": slot,
		"item_name": str(ITEM_CATALOG[item_id]["name"]),
		"new_level": next_lv if succeeded else current_lv,
		"rate": rate,
		"used_charm": use_charm,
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
	var profile := _class_skill_profile(str(identity.get("class_id", "sword")), class_name_cn)
	skill_2 = profile["skill_2"].duplicate(true)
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


func unsocket_gems(slot: String) -> Dictionary:
	if not slot in EQUIPMENT_SLOTS:
		return {"ok": false, "error": "装备槽位无效。"}
	var sockets: Array = equipment_sockets.get(slot, [])
	if sockets.is_empty():
		return {"ok": false, "error": "该槽位未镶嵌宝石。"}
	if silver < 100:
		return {"ok": false, "error": "银两不足（拆解宝石需 100 两）。"}
	silver -= 100
	var returned_count := sockets.size()
	for gem_id: Variant in sockets:
		add_item(str(gem_id), 1)
	equipment_sockets[slot] = []
	return {"ok": true, "slot": slot, "returned": returned_count}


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
	var profile := _class_skill_profile(str(identity.get("class_id", "sword")), class_name_cn)
	if chosen_route == "lawful":
		base_stats["max_hp"] = int(base_stats["max_hp"]) + 30
		base_stats["attack"] = int(base_stats["attack"]) + 6
		base_stats["defense"] = int(base_stats["defense"]) + 6
		skill_3 = profile["skill_3_lawful"].duplicate(true)
	else:
		base_stats["max_hp"] = int(base_stats["max_hp"]) + 20
		base_stats["attack"] = int(base_stats["attack"]) + 10
		base_stats["defense"] = int(base_stats["defense"]) + 3
		skill_3 = profile["skill_3_evil"].duplicate(true)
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
	var profile := _class_skill_profile(str(identity.get("class_id", "sword")), class_name_cn)
	if route == "lawful":
		skill_4 = profile["skill_4_lawful"].duplicate(true)
	else:
		skill_4 = profile["skill_4_evil"].duplicate(true)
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
	var asc := _class_ascension_profile(str(identity.get("class_id", "sword")), route)
	skill_4 = {
		"id": "ascended_%s_%s" % [route, asc["id_tag"]],
		"name": "%s·升天" % asc["base_name"],
		"mp_cost": 45,
		"cooldown": 7.5,
		"damage_multiplier": 5.5 if route == "lawful" else 6.2,
		"range": float(asc["range"]),
		"aoe_radius": float(asc["aoe_radius"]),
		"heal_hp": int(asc["heal_base"]),
	}
	var eff := effective_stats()
	hp = eff["max_hp"]
	mp = eff["max_mp"]
	return {"ok": true, "skill_name": skill_4["name"], "title": merit_title()}


func next_higher_rank_req() -> Dictionary:
	if rank < 4 or rank >= 12:
		return {}
	var next_r := rank + 1
	return {
		"next_rank": next_r,
		"req_level": next_r + 1,
		"req_merit": (next_r - 3) * 100,
		"ascension_stage": next_r - 4,
	}


func advance_higher_rank() -> Dictionary:
	if rank < 4:
		return {"ok": false, "error": "需先完成四转晋级。"}
	if rank >= 12:
		return {"ok": false, "error": "已达十二转（升天七式）最高境界。"}
	var req := next_higher_rank_req()
	var next_r: int = req["next_rank"]
	var req_lv: int = req["req_level"]
	var req_merit: int = req["req_merit"]
	if level < req_lv or martial_merit < req_merit:
		return {"ok": false, "error": "%d转条件：达到 Lv.%d 且武勋值 ≥ %d。" % [next_r, req_lv, req_merit]}
	rank = next_r
	qigong_points += 4
	base_stats["max_hp"] = int(base_stats["max_hp"]) + 60
	base_stats["attack"] = int(base_stats["attack"]) + 14
	base_stats["defense"] = int(base_stats["defense"]) + 10
	var stage: int = req["ascension_stage"]
	var mult := 5.5 + float(stage) * 0.45 + (0.7 if route == "evil" else 0.0)
	var stage_cn: String = str(["二", "三", "四", "五", "六", "七", "八", "九"][mini(stage - 1, 7)])
	var asc := _class_ascension_profile(str(identity.get("class_id", "sword")), route)
	var heal_amt := (int(asc["heal_base"]) + stage * 20) if int(asc["heal_base"]) > 0 else 0
	skill_4 = {
		"id": "ascended_%s_%s_r%d" % [route, asc["id_tag"], next_r],
		"name": "%s·升天%s式" % [asc["base_name"], stage_cn],
		"mp_cost": 45 + stage * 2,
		"cooldown": maxf(5.5, 7.5 - float(stage) * 0.25),
		"damage_multiplier": mult,
		"range": float(asc["range"]) + 0.2,
		"aoe_radius": float(asc["aoe_radius"]) + 0.2,
		"heal_hp": heal_amt,
	}
	var eff := effective_stats()
	hp = eff["max_hp"]
	mp = eff["max_mp"]
	return {"ok": true, "rank": rank, "skill_name": skill_4["name"]}


func promote_weapon_true() -> Dictionary:
	if str(equipment.get("weapon", "")) != "weapon_sword_xuanming":
		return {"ok": false, "error": "需先穿戴 [玄冥神剑] 才可提真。"}
	var cur_enh := int(equipment_enhance.get("weapon", 0))
	if cur_enh < 1:
		return {"ok": false, "error": "玄冥神剑需至少强化至 +1 才可提真。"}
	if get_item_quantity("material_enhance_stone") < 2:
		return {"ok": false, "error": "提真需要 2 颗强化石。"}
	if silver < 500:
		return {"ok": false, "error": "提真需要 500 两银两。"}
	remove_item("material_enhance_stone", 2)
	silver -= 500
	equipment["weapon"] = "weapon_sword_true_xuanming"
	equipment_enhance["weapon"] = maxi(0, cur_enh - 1)
	return {"ok": true, "new_weapon": "真·玄冥神剑", "enhance_lv": equipment_enhance["weapon"]}


func seal_weapon_enhance() -> Dictionary:
	var cur_enh := int(equipment_enhance.get("weapon", 0))
	if cur_enh <= 0:
		return {"ok": false, "error": "当前武器强化等级为 0，无需封存。"}
	if stored_enhance_level > 0:
		return {"ok": false, "error": "已有封存中的强化等级（+%d），请先注入目标武器。" % stored_enhance_level}
	if silver < 100:
		return {"ok": false, "error": "强化转移封存需要 100 两银两。"}
	silver -= 100
	stored_enhance_level = cur_enh
	equipment_enhance["weapon"] = 0
	return {"ok": true, "stored": stored_enhance_level}


func apply_sealed_enhance() -> Dictionary:
	if stored_enhance_level <= 0:
		return {"ok": false, "error": "当前没有已封存的强化等级。"}
	if str(equipment.get("weapon", "")).is_empty():
		return {"ok": false, "error": "请先穿戴目标武器。"}
	var applied := stored_enhance_level
	equipment_enhance["weapon"] = clampi(maxi(int(equipment_enhance.get("weapon", 0)), applied), 0, 5)
	stored_enhance_level = 0
	return {"ok": true, "enhance_lv": equipment_enhance["weapon"]}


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


func craft_recipe(recipe_id: String) -> Dictionary:
	var recipes := {
		"craft_hp_potion": {"input": "gather_spirit_herb", "need": 2, "silver": 20, "output": "consumable_hp_small", "qty": 2},
		"craft_mp_ginseng": {"input": "gather_bamboo_shoot", "need": 2, "silver": 25, "output": "consumable_mana_ginseng", "qty": 2},
		"craft_enhance_stone": {"input": "gather_iron_ore", "need": 3, "silver": 50, "output": "material_enhance_stone", "qty": 1},
	}
	if not recipes.has(recipe_id):
		return {"ok": false, "error": "未知炼制配方。"}
	var r: Dictionary = recipes[recipe_id]
	var input_id: String = r["input"]
	var need: int = r["need"]
	var cost: int = r["silver"]
	if get_item_quantity(input_id) < need:
		return {"ok": false, "error": "材料不足（需要 %s ×%d）。" % [str(ITEM_CATALOG[input_id]["name"]), need]}
	if silver < cost:
		return {"ok": false, "error": "银两不足（需要 %d 两）。" % cost}
	remove_item(input_id, need)
	silver -= cost
	add_item(str(r["output"]), int(r["qty"]))
	return {"ok": true, "output_name": str(ITEM_CATALOG[r["output"]]["name"]), "qty": int(r["qty"])}


func unlock_spirit_pet() -> Dictionary:
	if bool(spirit_pet.get("unlocked", false)):
		return {"ok": false, "error": "已拥有灵兽伙伴。"}
	if silver < 300:
		return {"ok": false, "error": "契约灵兽需要 300 两银两。"}
	silver -= 300
	spirit_pet["unlocked"] = true
	spirit_pet["active"] = true
	spirit_pet["riding"] = false
	return {"ok": true, "name": str(spirit_pet["name"])}


func toggle_spirit_pet() -> Dictionary:
	if not bool(spirit_pet.get("unlocked", false)):
		return {"ok": false, "error": "尚未契约灵兽伙伴。"}
	var next_active := not bool(spirit_pet.get("active", false))
	spirit_pet["active"] = next_active
	if not next_active:
		spirit_pet["riding"] = false
	return {"ok": true, "active": next_active}


func toggle_pet_riding() -> Dictionary:
	if not bool(spirit_pet.get("unlocked", false)) or not bool(spirit_pet.get("active", false)):
		return {"ok": false, "error": "需先召唤灵兽才能骑乘。"}
	var next_riding := not bool(spirit_pet.get("riding", false))
	spirit_pet["riding"] = next_riding
	return {"ok": true, "riding": next_riding}


func is_achievement_unlocked(ach_id: String) -> bool:
	match ach_id:
		"ach_first_blood":
			return total_kills >= 3
		"ach_wolf_slayer":
			return int(codex_kills.get("山狼头领", 0)) >= 1 or int(codex_kills.get("苍狼王", 0)) >= 1
		"ach_boss_slayer":
			return int(codex_kills.get("玄冥魔将", 0)) >= 1
		"ach_liuzheng_guardian":
			return int(codex_kills.get("柳正镇关兽", 0)) >= 1
		"ach_codex_collector":
			return codex_kills.size() >= 4
		"ach_codex_master":
			for m_name: String in CODEX_MONSTERS:
				if int(codex_kills.get(m_name, 0)) < 1:
					return false
			return true
	return false


func claim_achievement(ach_id: String) -> Dictionary:
	if ach_id in claimed_achievements:
		return {"ok": false, "error": "该成就奖励已领取。"}
	if not is_achievement_unlocked(ach_id):
		return {"ok": false, "error": "尚未达成该成就条件。"}
	claimed_achievements.append(ach_id)
	var msg := ""
	match ach_id:
		"ach_first_blood":
			silver += 200
			msg = "200 两银两"
		"ach_wolf_slayer":
			add_item("material_enhance_stone", 1)
			msg = "强化石 ×1"
		"ach_boss_slayer":
			add_item("stone_diamond", 1)
			add_item("stone_cold_jade", 1)
			msg = "金刚石 ×1 + 寒玉石 ×1"
		"ach_liuzheng_guardian":
			add_item("material_luck_charm", 2)
			silver += 500
			msg = "幸运符 ×2 + 500 两银两"
		"ach_codex_collector":
			silver += 500
			msg = "500 两银两"
		"ach_codex_master":
			silver += 1500
			add_item("material_enhance_stone", 3)
			add_item("material_luck_charm", 2)
			msg = "1500 两 + 强化石 ×3 + 幸运符 ×2"
	return {"ok": true, "reward": msg}


static func _class_skill_profile(class_id: String, fallback_cn: String) -> Dictionary:
	var presets := {
		"sword": {
			"s1": ["teaching_sword_first", "清风剑法·一式", 12, 2.5, 1.85, 3.2, 0.0, 0, 0.05],
			"s2": ["adv01_sword_aoe", "长虹贯日·二式", 22, 5.0, 2.45, 3.8, 3.0, 0, 0.05],
			"s3l": ["adv02_lawful_sword", "太极剑气·正", 30, 7.0, 3.1, 4.5, 3.6, 40, 0.05],
			"s3e": ["adv02_evil_sword", "狂魔血斩·邪", 30, 7.0, 3.55, 4.5, 3.6, 0, 0.08],
			"s4l": ["adv03_lawful_sword", "天外飞仙·正", 42, 9.0, 4.2, 5.2, 4.2, 80, 0.08],
			"s4e": ["adv03_evil_sword", "灭世魔狱·邪", 42, 9.0, 4.8, 5.2, 4.2, 0, 0.1],
		},
		"blade": {
			"s1": ["teaching_blade_first", "力劈华山·一式", 13, 2.6, 1.95, 3.2, 2.2, 0, 0.0],
			"s2": ["adv01_blade_aoe", "狂风刀法·二式", 24, 5.2, 2.65, 3.6, 3.4, 0, 0.0],
			"s3l": ["adv02_lawful_blade", "霸王裂地斩·正", 32, 7.2, 3.25, 4.3, 3.8, 45, 0.0],
			"s3e": ["adv02_evil_blade", "血魔狂刀·邪", 32, 7.2, 3.7, 4.3, 3.8, 0, 0.05],
			"s4l": ["adv03_lawful_blade", "天罡破军刀·正", 44, 9.2, 4.35, 5.0, 4.5, 85, 0.05],
			"s4e": ["adv03_evil_blade", "修罗灭世斩·邪", 44, 9.2, 4.95, 5.0, 4.5, 0, 0.08],
		},
		"spear": {
			"s1": ["teaching_spear_first", "金蛇狂舞·一式", 12, 2.4, 2.0, 3.8, 0.0, 0, 0.05],
			"s2": ["adv01_spear_aoe", "追魂夺命枪·二式", 22, 4.8, 2.6, 4.4, 2.8, 0, 0.05],
			"s3l": ["adv02_lawful_spear", "盘龙七探·正", 30, 6.8, 3.25, 4.8, 3.5, 35, 0.08],
			"s3e": ["adv02_evil_spear", "幽冥血枪·邪", 30, 6.8, 3.7, 4.8, 3.5, 0, 0.1],
			"s4l": ["adv03_lawful_spear", "百鸟朝凤·正", 42, 8.8, 4.35, 5.4, 4.1, 70, 0.1],
			"s4e": ["adv03_evil_spear", "噬魂魔枪·邪", 42, 8.8, 4.9, 5.4, 4.1, 0, 0.12],
		},
		"physician": {
			"s1": ["teaching_physician_first", "回春术·一式", 12, 2.4, 1.75, 4.8, 0.0, 25, 0.0],
			"s2": ["adv01_physician_aoe", "妙手仁心·二式", 20, 4.8, 2.25, 5.0, 3.2, 45, 0.0],
			"s3l": ["adv02_lawful_physician", "太极回生诀·正", 28, 6.8, 2.9, 5.2, 3.8, 75, 0.0],
			"s3e": ["adv02_evil_physician", "五毒噬心术·邪", 28, 6.8, 3.35, 5.2, 3.6, 35, 0.05],
			"s4l": ["adv03_lawful_physician", "九转还魂阵·正", 38, 8.8, 3.9, 5.6, 4.4, 115, 0.05],
			"s4e": ["adv03_evil_physician", "万蛊焚心诀·邪", 38, 8.8, 4.55, 5.6, 4.2, 50, 0.08],
		},
	}
	var alias_map := {
		"han_feiguan": ["blade", "火龙狂斩·一式", "火龙焚天·二式", 2.05],
		"tan_hualing": ["sword", "伏魔剑诀·一式", "伏魔剑阵·二式", 2.0],
		"lu_fenglang": ["spear", "破军枪·一式", "裂空枪影·二式", 2.1],
		"dongling_shennv": ["physician", "神女降临·一式", "圣光普照·二式", 1.9],
		"archer": ["spear", "落日箭·一式", "流星箭雨·二式", 1.9],
		"assassin": ["sword", "影袭·一式", "瞬影杀·二式", 1.95],
		"musician": ["physician", "清心音·一式", "破阵曲·二式", 1.85],
		"fighter": ["blade", "寸拳·一式", "崩山拳·二式", 1.95],
		"mei_liuzhen": ["spear", "玄武破魔·一式", "玄武啸月·二式", 1.95],
		"zhen_fengbai": ["sword", "太极霹雳·一式", "八卦震岳·二式", 1.95],
	}
	var base_key: String = class_id if presets.has(class_id) else str(alias_map.get(class_id, ["sword"])[0])
	var raw: Dictionary = presets[base_key].duplicate(true)
	if alias_map.has(class_id):
		var ov: Array = alias_map[class_id]
		raw["s1"][0] = "teaching_%s_first" % class_id
		raw["s1"][1] = ov[1]
		raw["s1"][4] = ov[3]
		raw["s2"][0] = "adv01_%s_aoe" % class_id
		raw["s2"][1] = ov[2]
		if class_id == "archer":
			raw["s1"][5] = 6.0
			raw["s2"][5] = 6.2
		elif class_id in ["musician", "mei_liuzhen", "dongling_shennv"]:
			raw["s1"][5] = 5.0
			raw["s2"][5] = 5.2
		elif class_id == "assassin":
			raw["s1"][3] = 2.0
			raw["s2"][3] = 4.2
	elif not presets.has(class_id):
		raw["s1"][0] = "teaching_%s_first" % class_id
		raw["s1"][1] = "%s初式" % fallback_cn
	return {
		"skill_1": _build_skill_dict(raw["s1"]),
		"skill_2": _build_skill_dict(raw["s2"]),
		"skill_3_lawful": _build_skill_dict(raw["s3l"]),
		"skill_3_evil": _build_skill_dict(raw["s3e"]),
		"skill_4_lawful": _build_skill_dict(raw["s4l"]),
		"skill_4_evil": _build_skill_dict(raw["s4e"]),
	}


static func _class_ascension_profile(class_id: String, chosen_route: String) -> Dictionary:
	var is_lawful := chosen_route == "lawful"
	if class_id in ["blade", "han_feiguan", "fighter"]:
		return {
			"id_tag": "blade",
			"base_name": "霸王天罡斩" if is_lawful else "修罗血海斩",
			"range": 5.6,
			"aoe_radius": 5.2,
			"heal_base": 120 if is_lawful else 0,
		}
	if class_id in ["spear", "lu_fenglang", "archer", "mei_liuzhen"]:
		return {
			"id_tag": "spear",
			"base_name": "苍龙破军枪" if is_lawful else "幽冥噬魂枪",
			"range": 6.2,
			"aoe_radius": 4.6,
			"heal_base": 110 if is_lawful else 0,
		}
	if class_id in ["physician", "dongling_shennv", "musician"]:
		return {
			"id_tag": "physician",
			"base_name": "九转济世诀" if is_lawful else "万毒焚天咒",
			"range": 6.4,
			"aoe_radius": 5.0,
			"heal_base": 160 if is_lawful else 80,
		}
	return {
		"id_tag": "sword",
		"base_name": "九天玄剑" if is_lawful else "血魔灭世",
		"range": 5.8,
		"aoe_radius": 4.8,
		"heal_base": 120 if is_lawful else 0,
	}


static func _build_skill_dict(spec: Array) -> Dictionary:
	var d := {
		"id": str(spec[0]),
		"name": str(spec[1]),
		"mp_cost": int(spec[2]),
		"cooldown": float(spec[3]),
		"damage_multiplier": float(spec[4]),
		"range": float(spec[5]),
	}
	if float(spec[6]) > 0.0:
		d["aoe_radius"] = float(spec[6])
	if int(spec[7]) > 0:
		d["heal_hp"] = int(spec[7])
	if float(spec[8]) > 0.0:
		d["crit_bonus"] = float(spec[8])
	return d


func apply_customization_draft(draft: Dictionary) -> Dictionary:
	var changed := false
	var next_identity := identity.duplicate(true)
	if draft.has("name"):
		var new_name := str(draft["name"]).strip_edges()
		if new_name != str(identity.get("name", "")):
			next_identity["name"] = new_name
			changed = true
	if draft.has("class_id"):
		var new_class := str(draft["class_id"])
		if new_class != str(identity.get("class_id", "")):
			next_identity["class_id"] = new_class
			if new_class == "dongling_shennv":
				next_identity["appearance"]["body_type"] = "female"
			elif new_class in ["lu_fenglang", "zhen_fengbai"]:
				next_identity["appearance"]["body_type"] = "male"
			changed = true
	if draft.has("body_type"):
		var new_body := str(draft["body_type"])
		if new_body != str(next_identity.get("appearance", {}).get("body_type", "")):
			next_identity["appearance"]["body_type"] = new_body
			changed = true
	var id_check := IDENTITY_VALIDATOR.validate(next_identity)
	if not id_check.get("ok", false):
		return {"ok": false, "error": str(id_check.get("error", "身份参数无效"))}

	var next_level := level
	if draft.has("level"):
		var lv := int(draft["level"])
		if lv < 1 or lv > 180:
			return {"ok": false, "error": "等级必须在 1 到 180 之间。"}
		next_level = lv
	var next_rank := rank
	if draft.has("rank"):
		var rk := int(draft["rank"])
		if rk < 0 or rk > 12:
			return {"ok": false, "error": "转职阶数必须在 0 到 12 之间。"}
		next_rank = rk
	var next_route := route
	if draft.has("route"):
		var rt := str(draft["route"])
		if not rt in ["", "zheng", "xie"]:
			return {"ok": false, "error": "正邪路线无效：%s" % rt}
		next_route = rt
	if next_rank < 2:
		next_route = ""

	var int_checks := {
		"xp": draft.get("xp", xp),
		"silver": draft.get("silver", silver),
		"warehouse_silver": draft.get("warehouse_silver", warehouse_silver),
		"martial_merit": draft.get("martial_merit", martial_merit),
		"qigong_points": draft.get("qigong_points", qigong_points),
	}
	for k: String in int_checks:
		var v := int(int_checks[k])
		if v < 0 or v > MAX_CUSTOM_INT:
			return {"ok": false, "error": "%s 必须为 0～%d 的整数。" % [k, MAX_CUSTOM_INT]}

	var next_explicit: Dictionary = customization.get("explicit", {}).duplicate(true)
	if draft.has("explicit") and draft["explicit"] is Dictionary:
		for k: Variant in draft["explicit"]:
			var ks := str(k)
			if not ks in ["max_hp", "max_mp", "max_sp", "attack", "defense"]:
				return {"ok": false, "error": "未知属性覆盖字段：%s" % ks}
			var val: Variant = draft["explicit"][k]
			if val == null:
				if next_explicit.has(ks):
					next_explicit.erase(ks)
					changed = true
			else:
				var iv := int(val)
				if iv < 0 or iv > MAX_CUSTOM_INT:
					return {"ok": false, "error": "覆盖值 %s 必须为非负整数。" % ks}
				if not next_explicit.has(ks) or int(next_explicit[ks]) != iv:
					next_explicit[ks] = iv
					changed = true

	var grant_item_id := str(draft.get("grant_item_id", ""))
	var grant_item_qty := int(draft.get("grant_item_qty", 0))
	if not grant_item_id.is_empty() and grant_item_qty > 0:
		if not ITEM_CATALOG.has(grant_item_id):
			return {"ok": false, "error": "未知物品 ID：%s" % grant_item_id}
		if grant_item_qty > 999:
			return {"ok": false, "error": "单次发放数量不能超过 999。"}

	# Commit validated changes
	var old_class: String = str(identity.get("class_id", "sword"))
	identity = id_check["identity"].duplicate(true)
	if str(identity["class_id"]) != old_class:
		var creation_res := CONFIG_LOADER.read_object(CREATION_CONFIG_PATH)
		if creation_res.get("ok", false):
			var classes: Dictionary = creation_res["data"].get("classes", {})
			var c_info: Dictionary = classes.get(identity["class_id"], {})
			if not c_info.is_empty():
				class_name_cn = str(c_info.get("name", class_name_cn))
				var base: Dictionary = c_info.get("base", {})
				base_stats["max_hp"] = int(base.get("max_hp", base_stats["max_hp"]))
				base_stats["max_mp"] = int(base.get("max_mana", base_stats["max_mp"]))
				base_stats["attack"] = int(base.get("attack", base_stats["attack"]))
				base_stats["defense"] = int(base.get("defense", base_stats["defense"]))
		var new_skills := _class_skill_profile(str(identity["class_id"]), class_name_cn)
		skill = new_skills["skill_1"].duplicate(true)
		if next_rank >= 1:
			skill_2 = new_skills["skill_2"].duplicate(true)
		qigong = {
			"changhong": 0, "hushen": 0, "yihua": 0,
			"jian_xin": 0, "kuang_dao": 0, "po_jun": 0, "miao_shou": 0,
		}

	if next_level != level:
		level = next_level
		xp_to_next = 100 + (level - 1) * 65
		changed = true
	if next_rank != rank:
		rank = next_rank
		changed = true
	if next_route != route:
		route = next_route
		changed = true
	for k: String in ["xp", "silver", "warehouse_silver", "martial_merit", "qigong_points"]:
		var nv := int(int_checks[k])
		if int(get(k)) != nv:
			set(k, nv)
			changed = true

	customization["explicit"] = next_explicit
	var eff := effective_stats()
	if draft.has("hp"):
		var nhp := clampi(int(draft["hp"]), 1, maxi(1, int(eff["max_hp"])))
		if nhp != hp:
			hp = nhp
			changed = true
	else:
		hp = clampi(hp, 1, maxi(1, int(eff["max_hp"])))
	if draft.has("mp"):
		var nmp := clampi(int(draft["mp"]), 0, int(eff["max_mp"]))
		if nmp != mp:
			mp = nmp
			changed = true
	else:
		mp = clampi(mp, 0, int(eff["max_mp"]))
	if draft.has("sp"):
		var nsp := clampi(int(draft["sp"]), 0, int(eff["max_sp"]))
		if nsp != sp:
			sp = nsp
			changed = true
	else:
		sp = clampi(sp, 0, int(eff["max_sp"]))

	if not grant_item_id.is_empty() and grant_item_qty > 0:
		add_item(grant_item_id, grant_item_qty)
		changed = true

	if changed:
		customization["revision"] = int(customization.get("revision", 0)) + 1
	return {"ok": true, "changed": changed, "revision": int(customization["revision"])}


func clear_all_stat_overrides() -> Dictionary:
	var exp_map: Dictionary = customization.get("explicit", {})
	if exp_map.is_empty():
		return {"ok": true, "changed": false}
	customization["explicit"] = {}
	customization["revision"] = int(customization.get("revision", 0)) + 1
	var eff := effective_stats()
	hp = clampi(hp, 1, maxi(1, int(eff["max_hp"])))
	mp = clampi(mp, 0, int(eff["max_mp"]))
	sp = clampi(sp, 0, int(eff["max_sp"]))
	return {"ok": true, "changed": true, "revision": int(customization["revision"])}


func export_customization_preset() -> Dictionary:
	return {
		"format_version": 1,
		"class_id": str(identity.get("class_id", "sword")),
		"body_type": str(identity.get("appearance", {}).get("body_type", "male")),
		"level": level,
		"rank": rank,
		"route": route,
		"xp": xp,
		"silver": silver,
		"warehouse_silver": warehouse_silver,
		"martial_merit": martial_merit,
		"qigong_points": qigong_points,
		"explicit": customization.get("explicit", {}).duplicate(true),
	}


func import_customization_preset(preset: Dictionary) -> Dictionary:
	if int(preset.get("format_version", 0)) != 1:
		return {"ok": false, "error": "配置方案 format_version 必须为 1。"}
	var allowed := ["format_version", "class_id", "body_type", "level", "rank", "route", "xp", "silver", "warehouse_silver", "martial_merit", "qigong_points", "explicit"]
	for k: Variant in preset:
		if not str(k) in allowed:
			return {"ok": false, "error": "配置方案包含未知或禁止字段：%s" % str(k)}
	var draft := preset.duplicate(true)
	draft.erase("format_version")
	return apply_customization_draft(draft)


func apply_element_stone(slot: String, element_type: String) -> Dictionary:
	if not slot in ["weapon", "body", "inner_armor", "boots", "cape"]:
		return {"ok": false, "error": "该槽位不支持属性石赋予。"}
	if str(equipment.get(slot, "")).is_empty():
		return {"ok": false, "error": "该槽位未穿戴装备。"}
	if not element_type in ["fire", "poison"]:
		return {"ok": false, "error": "仅支持火属性（fire）或毒属性（poison）。"}
	var stone_id := "material_fire_stone" if element_type == "fire" else "material_poison_stone"
	if get_item_quantity(stone_id) < 1:
		return {"ok": false, "error": "缺少%s。" % ("火属性石" if element_type == "fire" else "毒属性石")}
	var cur: Dictionary = equipment_element.get(slot, {"type": "", "level": 0})
	var cur_lv := int(cur.get("level", 0)) if str(cur.get("type", "")) == element_type else 0
	if cur_lv >= 10:
		return {"ok": false, "error": "属性等级已达上限（10阶）。"}
	if silver < 300:
		return {"ok": false, "error": "属性赋予需要 300 两银两。"}
	remove_item(stone_id, 1)
	silver -= 300
	equipment_element[slot] = {"type": element_type, "level": cur_lv + 1}
	return {"ok": true, "slot": slot, "type": element_type, "level": cur_lv + 1}


func awaken_equipment(slot: String, deity: String) -> Dictionary:
	if not slot in ["weapon", "body", "cape"]:
		return {"ok": false, "error": "仅武器、衣甲或披风支持四神觉醒。"}
	if str(equipment.get(slot, "")).is_empty():
		return {"ok": false, "error": "该槽位未穿戴装备。"}
	if not deity in ["qinglong", "baihu", "zhuque", "xuanwu"]:
		return {"ok": false, "error": "未知四神类型：%s" % deity}
	if get_item_quantity("material_awakening_stone") < 1:
		return {"ok": false, "error": "缺少四神觉醒石。"}
	var cur: Dictionary = equipment_awakening.get(slot, {"stage": 0, "deity": ""})
	var cur_stage := int(cur.get("stage", 0))
	if cur_stage >= 5:
		return {"ok": false, "error": "觉醒已达最高 5 阶。"}
	var cost := (cur_stage + 1) * 400
	if silver < cost:
		return {"ok": false, "error": "觉醒需要 %d 两银两。" % cost}
	remove_item("material_awakening_stone", 1)
	silver -= cost
	equipment_awakening[slot] = {"stage": cur_stage + 1, "deity": deity}
	return {"ok": true, "slot": slot, "stage": cur_stage + 1, "deity": deity}


func socket_qiyu_jade(slot: String, attr_type: String) -> Dictionary:
	if not slot in ["weapon", "body", "inner_armor", "boots"]:
		return {"ok": false, "error": "该槽位不支持奇玉镶嵌。"}
	if str(equipment.get(slot, "")).is_empty():
		return {"ok": false, "error": "该槽位未穿戴装备。"}
	if not attr_type in ["atk", "def", "hp"]:
		return {"ok": false, "error": "奇玉属性须为 atk / def / hp。"}
	if get_item_quantity("material_jade_qiyu") < 1:
		return {"ok": false, "error": "缺少奇玉。"}
	if silver < 350:
		return {"ok": false, "error": "奇玉镶嵌需要 350 两银两。"}
	remove_item("material_jade_qiyu", 1)
	silver -= 350
	equipment_jade[slot] = attr_type
	return {"ok": true, "slot": slot, "attr_type": attr_type}


func evolve_equipment(slot: String) -> Dictionary:
	if not slot in ["weapon", "body"]:
		return {"ok": false, "error": "仅武器或防具支持二阶进化。"}
	if str(equipment.get(slot, "")).is_empty():
		return {"ok": false, "error": "该槽位未穿戴装备。"}
	var cur_evo := int(equipment_evolution.get(slot, 0))
	if cur_evo >= 2:
		return {"ok": false, "error": "该装备已进化至最高 2 阶。"}
	if get_item_quantity("material_evolution_core") < 1:
		return {"ok": false, "error": "缺少进化结晶。"}
	var cost := (cur_evo + 1) * 1000
	if silver < cost:
		return {"ok": false, "error": "进化需要 %d 两银两。" % cost}
	remove_item("material_evolution_core", 1)
	silver -= cost
	equipment_evolution[slot] = cur_evo + 1
	return {"ok": true, "slot": slot, "evolution": cur_evo + 1}


func use_tianchi_elixir() -> Dictionary:
	if tianchi_stacks >= 4:
		return {"ok": false, "error": "天池神丹已达最高 4 层叠加。"}
	if get_item_quantity("consumable_tianchi_elixir") < 1:
		return {"ok": false, "error": "背包中没有天池神丹。"}
	remove_item("consumable_tianchi_elixir", 1)
	tianchi_stacks += 1
	return {"ok": true, "stacks": tianchi_stacks}


func equip_orb(orb_index: int, orb_id: String) -> Dictionary:
	if orb_index < 0 or orb_index >= 6:
		return {"ok": false, "error": "宝珠位索引须为 0～5。"}
	if not ITEM_CATALOG.has(orb_id) or str(ITEM_CATALOG[orb_id].get("category", "")) != "orb":
		return {"ok": false, "error": "无效的宝珠 ID：%s" % orb_id}
	if get_item_quantity(orb_id) < 1:
		return {"ok": false, "error": "背包中缺少该宝珠。"}
	var prev := orb_slots[orb_index]
	remove_item(orb_id, 1)
	if not prev.is_empty():
		add_item(prev, 1)
	orb_slots[orb_index] = orb_id
	return {"ok": true, "orb_index": orb_index, "orb_id": orb_id}


func decompose_orb(orb_index: int) -> Dictionary:
	if orb_index < 0 or orb_index >= 6:
		return {"ok": false, "error": "宝珠位索引须为 0～5。"}
	var orb_id := orb_slots[orb_index]
	if orb_id.is_empty():
		return {"ok": false, "error": "该宝珠位为空。"}
	var tier := int(ITEM_CATALOG.get(orb_id, {}).get("orb_tier", 1))
	var stones := tier * 2
	orb_slots[orb_index] = ""
	add_item("material_enhance_stone", stones)
	return {"ok": true, "orb_id": orb_id, "returned_stones": stones}
