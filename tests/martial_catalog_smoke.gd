extends SceneTree

const Catalog := preload("res://scripts/gameplay/martial_catalog.gd")
const Loader := preload("res://scripts/config_loader.gd")


func _initialize() -> void:
	var result := Loader.read_object(Catalog.PATH, Catalog.validate)
	if not result.ok:
		push_error(result.error)
		quit(1)
		return
	var actual := {}
	for cid: String in result.data:
		for row: Dictionary in result.data[cid]:
			actual[row.id] = {"class_id": cid, "entry": row}
	var count := 0
	for source: String in ["六职业普通武功", "乐师格斗普通武功", "英雄普通武功", "升天武功与秘籍"]:
		var contract: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://docs/contracts/%s.v1.json" % source))
		var manuals := {}
		for book: Dictionary in contract.get("manuals", []):
			manuals[book.ability_id] = book
		for ability: Dictionary in contract.abilities:
			var id: String = ability.ability_id
			var entry := {
				"id": id, "name": ability.name, "rank": int(ability.minimum_rank),
				"level": int(ability.get("source_learning_level", ability.get("minimum_level"))),
				"phases": int(ability.maximum_phase),
				"route": "lawful" if ability.required_route == "righteous" else ability.required_route,
			}
			if ability.has("ascension_tier"):
				entry.manual = manuals[id].name
				entry.price = int(manuals[id].unit_price)
			if ability.has("phases") and ability.phases[0].has("external_phase_ref"):
				entry.initial = true
			if ability.get("requires_context") == "explicitNPCmartial_duel":
				entry.duel = true
			if actual.get(id) != {"class_id": ability.class_id, "entry": entry} or not _matches_requirements(entry):
				push_error("Martial catalog mismatch: " + id)
				quit(1)
				return
			actual.erase(id)
			count += 1
	if count != 716 or not actual.is_empty():
		push_error("Martial catalog coverage mismatch")
		quit(1)
		return
	print("PASS martial_catalog_smoke.gd")
	quit(0)


func _matches_requirements(row: Dictionary) -> bool:
	var side: String = "unselected" if row.route == "any" else row.route
	if Catalog.requirements(row, row.level, row.rank, side) != "基础条件已满足":
		return false
	if "等级" not in Catalog.requirements(row, row.level - 1, row.rank, side):
		return false
	if row.rank > 0 and "转数" not in Catalog.requirements(row, row.level, row.rank - 1, side):
		return false
	return row.route == "any" or "派别" in Catalog.requirements(row, row.level, row.rank, "evil" if side == "lawful" else "lawful")
