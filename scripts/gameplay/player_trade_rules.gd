extends RefCounted

const JSON_CODEC := preload("res://scripts/canonical_json.gd")
# Only unbound, stackable supplies represented by the current playable inventory.
const MATERIALS := [
	"material_enhance_stone", "material_luck_charm", "gather_spirit_herb", "gather_bamboo_shoot",
	"gather_iron_ore", "material_fire_stone", "material_poison_stone", "material_awakening_stone",
	"material_jade_qiyu", "material_evolution_core",
]
const MAX_SILVER := 9007199254740991
const MAX_STACK := 9999
const BAG_SLOTS := 60
const PUBLIC_MAPS := ["xuanbo_world", "qianzhu_ridge", "liuzheng_pass"]


static func wallet(pc: PlayableCharacter) -> Dictionary:
	var stock := {}
	var slots := 0
	for entry: Dictionary in pc.inventory:
		var item: String = entry.item_id
		if PlayableCharacter.ITEM_CATALOG[item].category in ["material", "consumable", "manual"]:
			slots += 1
		if item in MATERIALS:
			# Rich instances and split stacks need explicit source IDs before transfer.
			if entry.size() != 2 or stock.has(item):
				return {}
			stock[item] = entry.quantity
	return {"silver": pc.silver, "stock": stock, "slots": slots,
		"fingerprint": JSON_CODEC.sha256([pc.silver, pc.inventory, pc.customization.revision]).digest}


static func valid_wallet(w: Dictionary) -> bool:
	if not w.get("stock") is Dictionary or not w.get("silver") is int or not w.get("slots") is int or not w.get("fingerprint") is String:
		return false
	if w.silver < 0 or w.silver > MAX_SILVER or w.slots < w.stock.size() or w.slots > BAG_SLOTS:
		return false
	for item: Variant in w.stock:
		if item not in MATERIALS or not w.stock[item] is int or w.stock[item] < 1 or w.stock[item] > MAX_STACK:
			return false
	return true


static func valid_offer(offer: Dictionary, w: Dictionary) -> bool:
	if offer.size() != 2 or not offer.get("silver") is int or not offer.get("items") is Dictionary:
		return false
	if offer.silver < 0 or offer.silver > w.silver or offer.items.size() > 8:
		return false
	for item: Variant in offer.items:
		var qty: Variant = offer.items[item]
		if not qty is int or qty <= 0 or qty > w.stock.get(item, 0):
			return false
	return true


static func project(w: Dictionary, outgoing: Dictionary, incoming: Dictionary) -> Dictionary:
	var silver: int = w.silver - outgoing.silver + incoming.silver
	if silver > MAX_SILVER:
		return {}
	var stock: Dictionary = w.stock.duplicate()
	for item: String in outgoing.items:
		stock[item] -= outgoing.items[item]
		if stock[item] == 0:
			stock.erase(item)
	for item: String in incoming.items:
		stock[item] = stock.get(item, 0) + incoming.items[item]
		if stock[item] > MAX_STACK:
			return {}
	var slots: int = w.slots - w.stock.size() + stock.size()
	if slots > BAG_SLOTS:
		return {}
	return {"silver": silver, "stock": stock, "slots": slots}


static func digest(plan: Dictionary) -> String:
	return JSON_CODEC.sha256(plan).get("digest", "")


static func check_plan(plan: Dictionary) -> bool:
	if not plan.get("ids") is Array or plan.ids.size() != 2 or plan.ids[0] == plan.ids[1]:
		return false
	var empty := true
	for cid: String in plan.ids:
		if not valid_wallet(plan.before[cid]) or not valid_offer(plan.offers[cid], plan.before[cid]):
			return false
		if plan.offers[cid].silver > 0 or not plan.offers[cid].items.is_empty():
			empty = false
	for i in 2:
		var cid: String = plan.ids[i]
		var after := project(plan.before[cid], plan.offers[cid], plan.offers[plan.ids[1-i]])
		if after.is_empty() or after != plan.after.get(cid):
			return false
	return not empty


static func apply_result(pc: PlayableCharacter, plan: Dictionary) -> void:
	var cid: String = pc.identity.character_id
	var other: String = plan.ids[1] if cid == plan.ids[0] else plan.ids[0]
	for item: String in plan.offers[cid].items:
		pc.remove_item(item, plan.offers[cid].items[item])
	for item: String in plan.offers[other].items:
		pc.add_item(item, plan.offers[other].items[item])
	pc.silver = plan.after[cid].silver
