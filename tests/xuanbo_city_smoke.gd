extends SceneTree

const MODEL_PATH := "res://assets/models/characters/fang_chen.glb"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var city_scene := load("res://scenes/xuanbo_city.tscn") as PackedScene
	if not _require(city_scene != null, "泫勃派场景不存在。"):
		return
	var city := city_scene.instantiate() as Control
	root.add_child(city)
	await process_frame
	var portrait := city.find_child("CharacterPortrait", true, false) as SubViewportContainer
	var model := city.get("_model_pivot") as Node3D
	var overlay := city.find_child("GamePanel", true, false) as PanelContainer
	if not _require(
		(
			(DisplayServer.get_name() == "headless"
				and portrait == null
				and model == null
				and ResourceLoader.exists(MODEL_PATH))
			or (portrait != null and portrait.get_child_count() == 1 and model != null)
		) and overlay != null,
		"泫勃派人物或游戏面板未正确创建。"
	):
		return
	var status := city.find_child("PlayerStatus", true, false) as PanelContainer
	var status_text := status.get_child(0) as VBoxContainer if status != null else null
	if not _require(
		status_text != null
			and not (status_text.get_child(0) as Label).text.contains("方尘")
			and city.has_signal("settings_requested"),
		"首屏包含未验证的角色数据或未提供设置入口。"
	):
		return
	if model != null:
		var sword := model.find_child("Sword", true, false) as MeshInstance3D
		if not _require(sword != null, "人物持剑模型未加载。"):
			return
		var edge := sword.get_surface_override_material(3) as StandardMaterial3D
		if not _require(edge != null and edge.emission_enabled, "人物武器刃口特效材质缺失。"):
			return
	root.size = Vector2i(1280, 720)
	_press("open_quests")
	await process_frame
	await process_frame
	var preview = city.get("_preview")
	if not _require(
		preview != null and preview.visible and overlay.visible
			and root.get_visible_rect().encloses(overlay.get_global_rect()),
		"未试配时任务入口没有打开角色试配。%s %s %s %s" % [
			city.get("_overlay_title").text, city.get("_overlay_body").text,
			overlay.get_global_rect(), root.get_visible_rect()
		]
	):
		return
	var classes: OptionButton = preview._choices["class_id"]
	var body: OptionButton = preview._choices["body_type"]
	var apply := preview.get_node("ApplyPreview") as Button
	if not _require(classes.item_count == 14 and apply is Button, "职业或应用入口缺失。"):
		return
	preview._name_input.text = "一"
	apply.pressed.emit()
	if not _require(preview.selection.is_empty() and overlay.visible, "非法姓名被接受。"):
		return
	preview._name_input.text = "  清风  "
	for index: int in range(classes.item_count):
		_press("open_character")
		classes.select(index)
		classes.item_selected.emit(index)
		var id: String = classes.get_item_metadata(index)
		body.select(0)
		if id == "dongling_shennv":
			var before: Dictionary = preview.selection
			apply.pressed.emit()
			if not _require(preview.selection == before and overlay.visible, "不兼容体型被接受。"):
				return
			body.select(1)
		apply.pressed.emit()
		if not _require(
			preview.selection["class_id"] == id and preview.selection["name"] == "清风"
				and not overlay.visible and city.get("_character_status").text.contains(classes.get_item_text(index)),
			"职业预览未生效：%s" % id
		):
			return
		_press("open_inventory")
		var inventory: String = city.get("_overlay_body").text
		if not _require(
			inventory.contains("2000") and inventory.contains("金创药（小）    × 5")
				and inventory.contains("人参    × 5") and inventory.contains("见习短衫")
				and (id != "sword" or inventory.contains("木剑")),
			"初始背包或装备不符：%s" % id
		):
			return
		_press("open_skills")
		var skills: String = city.get("_overlay_body").text
		if not _require(
			skills.contains("1 阶") and skills.contains("消耗内力") and skills.contains("冷却")
				and (id != "sword" or skills.contains("消耗内力 3    距离 2.2 米    冷却 0.8 秒"))
				and (id != "physician" or (
					skills.contains("凝息弹") and skills.contains("运气疗伤")
					and skills.contains("消耗内力 6    距离 15.0 米    冷却 3.0 秒")
				)),
			"初始武学不符：%s" % id
		):
			return
		_press("open_quests")
		var quests: String = city.get("_overlay_body").text
		if not _require(
			city.get("_overlay_title").text == "任务预览" and quests.contains("向曹斌报到")
				and quests.count("进行中") == 1 and quests.count("后开放") == 4
				and quests.contains("80 经验    3 两    2 份金创药（小）")
				and quests.contains("Q005  寒石古道    交付 Q004 后开放")
				and quests.contains("500 经验    25 两    3 份金创药（小）"),
			"初始主线预览不符：%s %s" % [id, quests]
		):
			return
	await process_frame
	await process_frame
	if not _require(root.get_visible_rect().encloses(overlay.get_global_rect()), "任务预览超出视口。"):
		return
	city.call("_on_action", "market")
	if not _require(
		overlay.visible and str(city.get("_overlay_title").text) == "交易市场",
		"交易市场入口无法打开对应界面。"
	):
		return
	city.queue_free()
	await process_frame
	print("泫勃派场景、人物、武器与交易面板检查通过。")
	quit(0)


func _press(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event)


func _require(condition: bool, message: String) -> bool:
	if condition:
		return true
	push_error(message)
	quit(1)
	return false
