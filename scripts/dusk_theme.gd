extends RefCounted

const TEXT := Color("#fff3df")
const MUTED := Color("#c3ccdf")
const GOLD := Color("#ffdaa1")
const EDGE := Color("#c8aa8177")
const PANEL := Color("#101c30ed")
const INK := Color("#17263cec")
const HOVER := Color("#314665")
const DARK := Color("#0b1424ed")
const ROSE := Color("#ffae9d")


static func box(fill: Color, edge: Color = EDGE, padding: float = 10) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = padding
	style.content_margin_right = padding
	style.content_margin_top = padding * 0.55
	style.content_margin_bottom = padding * 0.55
	return style


static func make(size: int) -> Theme:
	var ui := Theme.new()
	ui.default_font = load("res://assets/fonts/NotoSansCJKsc-Regular.otf")
	ui.default_font_size = size
	ui.set_color("font_color", "Label", TEXT)
	ui.set_color("default_color", "RichTextLabel", TEXT)
	ui.set_stylebox("panel", "PanelContainer", box(PANEL, EDGE, 14))
	ui.set_stylebox("panel", "AcceptDialog", box(PANEL, EDGE, 18))
	ui.set_color("title_color", "Window", GOLD)
	var frame := box(DARK, GOLD)
	frame.expand_margin_top = 36
	ui.set_stylebox("embedded_border", "Window", frame)
	ui.set_stylebox("embedded_unfocused_border", "Window", frame)
	ui.set_stylebox("panel", "PopupMenu", box(PANEL))
	ui.set_stylebox("hover", "PopupMenu", box(HOVER))
	ui.set_color("font_color", "PopupMenu", TEXT)
	ui.set_color("font_hover_color", "PopupMenu", GOLD)
	ui.set_stylebox("normal", "LineEdit", box(DARK))
	ui.set_color("font_color", "LineEdit", TEXT)
	ui.set_color("font_placeholder_color", "LineEdit", MUTED)
	var focus := box(Color.TRANSPARENT, GOLD)
	focus.draw_center = false
	ui.set_stylebox("focus", "LineEdit", focus)
	for kind: String in ["Button", "OptionButton"]:
		ui.set_stylebox("normal", kind, box(INK))
		ui.set_stylebox("hover", kind, box(HOVER, GOLD))
		ui.set_stylebox("pressed", kind, box(DARK, GOLD))
		ui.set_stylebox("disabled", kind, box(Color("#101a2ad9"), Color("#7e879644")))
		ui.set_stylebox("focus", kind, focus)
		ui.set_color("font_color", kind, TEXT)
		ui.set_color("font_hover_color", kind, GOLD)
		ui.set_color("font_pressed_color", kind, GOLD)
		ui.set_color("font_disabled_color", kind, Color("#8d98ab"))
	ui.set_stylebox("slider", "HSlider", box(DARK, EDGE, 3))
	ui.set_stylebox("grabber_area", "HSlider", box(GOLD, GOLD, 3))
	ui.set_stylebox("grabber_area_highlight", "HSlider", box(ROSE, ROSE, 3))
	return ui
