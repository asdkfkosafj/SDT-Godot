extends CanvasLayer
## Port addition (not in the original game): a small notice in a bottom corner of the scene while ModCatalog looks
## at the mods folders ("Loading mods 37 / 142"), with the name of a mod being converted for the first time (the slow
## part). It sits on the side away from the menu, shows only if the scan takes longer than SHOW_AFTER (a collection
## that is all cached and small never shows it), and fades out and frees itself when the scan is done.
## After the scan it also shows a mod put on that converts first ("Putting on X", the seconds it has waited) and the
## mods from an older converter converted again in the background ("Updating old mods 3 / 37", small line only).

const SHOW_AFTER := 0.5   # seconds
const FADE := 0.4         # seconds
const MARGIN := 6.0

var catalog   # ModCatalog
var _age := 0.0
var _pill := PanelContainer.new()
var _count := Label.new()
var _detail := Label.new()


func _ready() -> void:
	layer = 60   # above the menu (50), under the FPS counter (100)
	_pill.theme = MenuTheme.get_theme()
	_pill.add_theme_stylebox_override("panel", MenuTheme.box(Color(MenuTheme.PANEL, 0.85), MenuTheme.LINE, 8, 8, 4))
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill.modulate.a = 0.0
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill.add_child(v)
	_count.add_theme_font_size_override("font_size", MenuTheme.FONT_SIZE)
	_count.add_theme_color_override("font_color", MenuTheme.TEXT)
	v.add_child(_count)
	_detail.add_theme_font_size_override("font_size", MenuTheme.SMALL)
	_detail.add_theme_color_override("font_color", MenuTheme.MUTED)
	_detail.visible = false
	v.add_child(_detail)
	add_child(_pill)


func _process(delta: float) -> void:
	_age += delta
	var p: Dictionary = catalog.progress()
	if p["finished"]:
		_pill.modulate.a -= delta / FADE
		if _pill.modulate.a <= 0.0:
			queue_free()
		_place()
		return
	if _age < SHOW_AFTER:
		return
	_pill.modulate.a = minf(1.0, _pill.modulate.a + delta / FADE)
	var main := ""
	var detail := ""
	var converting: Array = p["converting"]
	var pending: Array = p["pending"]
	if not p["scanned"]:
		main = "Loading mods  %d / %d" % [p["done"], p["total"]]
		if not converting.is_empty():
			detail = "Converting %s%s" % [converting[0], _more(converting.size())]
		elif not pending.is_empty():
			detail = "Putting on %s%s" % [pending[0][0], _more(pending.size())]
	elif not pending.is_empty():
		var first := Time.get_ticks_msec()
		for q in pending:
			first = mini(first, q[1])
		main = "Putting on %s%s" % [pending[0][0], _more(pending.size())]
		detail = "Converting the mod first, %d s" % ((Time.get_ticks_msec() - first) / 1000)
	elif p["refresh_total"] > 0:
		detail = "Updating old mods  %d / %d" % [p["refresh_done"], p["refresh_total"]]
	_count.text = main
	_count.visible = main != ""
	_detail.text = detail
	_detail.visible = detail != ""
	_place()


static func _more(n: int) -> String:
	return " (+%d)" % (n - 1) if n > 1 else ""


## Bottom corner on the side away from the menu.
func _place() -> void:
	_pill.reset_size()
	var view := _pill.get_viewport_rect().size
	var x := view.x - _pill.size.x - MARGIN if SDTMenu.on_left() else MARGIN
	_pill.position = Vector2(x, view.y - _pill.size.y - MARGIN)
