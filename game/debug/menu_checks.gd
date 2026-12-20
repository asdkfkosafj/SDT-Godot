extends RefCounted
## Checks of the in-game menu (src/menu): every section builds, the controls change the game state through its
## owners, settings (side, pause), extension settings
## pages and controls added by extensions, the dialogue editor, the hotkey editor. Run by tools/regress.sh (main.gd
## --driver); prints "MENU CHECKS: n passed, m failed" and quits.

var _pass := 0
var _fail := 0
var _phase := 0
var _t0 := 0
var menu: SDTMenu


func _check(name: String, ok: bool, detail := "") -> void:
	if ok:
		_pass += 1
	else:
		_fail += 1
	print("CHECK %s %s%s" % ["ok  " if ok else "FAIL", name, "" if ok or detail == "" else " (%s)" % detail])


func step(_frame: int) -> void:
	if not Extensions.started:
		return
	match _phase:
		0:
			Flash.stage.getChildAt(0).playClicked()
			_t0 = Flash.tick_count
			_phase = 1
		1:
			if Flash.tick_count > _t0 + 10:
				menu = SDTMenu.instance
				_open_checks()
				_section_checks()
				_control_checks()
				_settings_checks()
				_fold_checks()
				_modlist_checks()
				_dev_mode_checks()
				_behaviour_checks()
				_extension_checks()
				_dialogue_editor_checks()
				_hotkey_panel_checks()
				_credits_checks()
				_characters_panel_checks()
				_backup_checks()
				_dialogue_picker_checks()
				_code_mod_checks()
				_mod_list_place_checks()
				_detached_package_checks()
				_phase = 2
		2:
			menu.open_menu("clothes")
			_pick_clothes()
			_phase = 3
		3:   # (a frame later)
			_check("modlist: a clothes list stays open after a pick", menu.section == ModPickList.SECTION, menu.section)
			menu.show_section("clothes")
			menu.build_now()
			_t0 = Flash.tick_count
			_phase = 4
		4, 5, 6, 7, 8, 9:   # (a few frames each: the containers sort, the page's height reaches the scroll bar)
			if Flash.tick_count > _t0 + 3:
				_t0 = Flash.tick_count
				_scroll_checks(_phase)
				_phase += 1
		10:
			_finish()


## The menu closed and opened again is on the same page, scrolled to where it was; another page starts at its top.
func _scroll_checks(part: int) -> void:
	match part:
		4:
			menu._scroll.scroll_vertical = 300
			menu.close_menu()
			menu.open_menu()
		5:
			_check("opened again: scrolled to where it was", menu.section == "clothes" and menu._scroll.scroll_vertical == 300,
				str(menu._scroll.scroll_vertical))
			menu.close_menu()
			menu.invalidate()   # (its rows are made again)
			menu.open_menu("clothes")
			menu.build_now()
		6:
			_check("opened again with its rows made again: the same place", menu._scroll.scroll_vertical == 300,
				str(menu._scroll.scroll_vertical))
			menu.close_menu()
			menu.open_menu("her")
		7:
			_check("opened on another page: at its top", menu._scroll.scroll_vertical == 0, str(menu._scroll.scroll_vertical))
			menu.show_section("clothes")
		8:
			_check("a page chosen in the menu: at its top", menu._scroll.scroll_vertical == 0, str(menu._scroll.scroll_vertical))
			menu.show_section("behaviour")
			menu.build_now()
		9:
			_help_checks()
			menu.close_menu()


## The help line describes the row under the mouse, also over its slider; no tooltip repeats it.
func _help_checks() -> void:
	menu.build_now()
	var repeated: Array = []
	var rows := 0
	for v in menu._cache.values():
		for row in v.get_meta("rows"):
			if not row.has_meta("spec") or row.get_meta("spec").get("type") == "colors":   # (a name per button)
				continue
			rows += 1
			menu._show_help(row.get_meta("spec"))
			for c in [row] + row.find_children("*", "Control", true, false):
				if c.tooltip_text != "" and not c is OptionButton and menu._help.text.contains(c.tooltip_text):
					repeated.append([row.get_meta("spec").get("label", ""), c.tooltip_text])
	_check("no tooltip repeats the help line (%d rows)" % rows, rows > 100 and repeated.is_empty(), str(repeated))
	for s in menu._cache["behaviour"].find_children("*", "HSlider", true, false):
		if not s.is_visible_in_tree():
			continue
		menu._show_help(null)
		var ev := InputEventMouseMotion.new()
		ev.position = s.get_global_transform_with_canvas() * (s.size / 2.0)
		ev.global_position = ev.position
		if not menu._scroll.get_global_rect().has_point(s.get_global_rect().get_center()):
			continue
		menu.get_viewport().push_input(ev, true)
		menu._help_hovered()
		var row: Node = s
		while not row.has_meta("spec"):
			row = row.get_parent()
		_check("the help line describes the row of the slider under the mouse",
			menu._help.text.begins_with(row.get_meta("spec")["label"]), menu._help.text)
		return
	_check("a slider to point at", false)


## Opens the list page of her panties and picks another of the game's own.
func _pick_clothes() -> void:
	var cfg := MenuSchema._element_list("Panties", func(): return g.characterControl.pantiesControl)
	ModPickList.open(cfg)
	menu.build_now()
	var tree := _find_tree(menu._cache.get(ModPickList.SECTION))
	tree.get_parent().get_meta("refresh").call()
	var before: int = cfg["index"].call()
	var row: TreeItem = tree.get_root().get_child(0) if before != 0 else tree.get_root().get_child(1).get_child(0)
	ModPickList._choose(row)
	_check("modlist: a pick on a clothes list puts it on", cfg["index"].call() != before, str(before))


func _finish() -> void:
	print("MENU CHECKS: %d passed, %d failed" % [_pass, _fail])
	Flash.get_tree().quit(1 if _fail > 0 else 0)
	_phase = 99


## The spec with this label in a section (searched in the merged groups, like the menu shows them).
func _spec(section: String, label: String) -> Dictionary:
	for grp in menu._groups_of(menu._find_section(section)):
		for c in grp["controls"]:
			if c.get("label", "") == label:
				return c
			for sub in c.get("colors", []):
				if sub.get("label", "") == label:
					return sub
	return {}


func _open_checks() -> void:
	_check("new menu active", SDTMenu.active())
	Hotkeys.pressed(KEY_Y, false, false, false)
	_check("Y opens the menu on Her", menu.is_open and menu.section == "her")
	_check("the menu pauses the game", g.gamePaused)
	Hotkeys.pressed(KEY_Y, false, false, false)
	_check("Y again closes it", not menu.is_open and not g.gamePaused)
	Hotkeys.pressed(KEY_Y, false, false, false)
	var press := func(p: Vector2, b := MOUSE_BUTTON_LEFT) -> InputEventMouseButton:
		var e := InputEventMouseButton.new()
		e.button_index = b
		e.pressed = true
		e.position = p
		return e
	var inside: Vector2 = menu._dock.get_global_rect().get_center()
	var outside := Vector2(inside.x - menu._dock.size.x if not SDTMenu.on_left() else inside.x + menu._dock.size.x, inside.y)
	_check("a click on the dock keeps it open", not menu.outside_click(press.call(inside)))
	_check("the wheel outside keeps it open", not menu.outside_click(press.call(outside, MOUSE_BUTTON_WHEEL_UP)))
	_check("a click outside the dock closes it", menu.outside_click(press.call(outside)))
	menu.close_menu()
	Hotkeys.pressed(KEY_O, false, false, false)
	_check("O opens Settings", menu.is_open and menu.section == "settings")


func _section_checks() -> void:
	for s in menu.sections:
		menu.show_section(s["id"])
		menu.build_now()
		_check("section %s builds" % s["id"], menu._rows.size() > 0, str(menu._rows.size()))
		var w: float = menu._dock.get_combined_minimum_size().x
		_check("section %s fits the dock" % s["id"], w <= SDTMenu.WIDTH + 0.5, "needs %.0f of %d px" % [w, SDTMenu.WIDTH])
	menu.query = "spit"
	menu._show()
	menu.build_now()
	_check("search finds options in other sections", menu._rows.size() >= 2 and "spit" in menu._heading.text,
		"%d %s" % [menu._rows.size(), menu._heading.text])
	menu.show_section("her")


func _control_checks() -> void:
	var chars := _spec("her", "Character")   # first: changing her look makes her a custom character
	var names: Array = chars["options"].call()
	_check("character list", names.size() >= 20 and chars["index"].call() >= 0 and names[chars["index"].call()] == "SD chan",
		"%d %d" % [names.size(), chars["index"].call()])
	chars["pick"].call(names.find("Misty"))
	_check("character pick", g.characterControl.currentName == "Misty" or names[chars["index"].call()] == "Misty",
		str(chars["index"].call()))
	chars["pick"].call(names.find("SD chan"))

	var spit := _spec("effects", "Spit")
	spit["set"].call(false)
	_check("toggle: Spit off", not g.spit and not spit["get"].call())
	spit["set"].call(true)
	_check("toggle: Spit on", g.spit and spit["get"].call())

	# Show his body (ToggleHim): off leaves only his penis, keeps his skin, keeps balls hidden when they change; on
	# brings back exactly what showed
	var him: Him = g.him
	var body := _spec("him", "Show his body")
	var shown := func() -> Array:
		var out := []
		for i in him.numChildren:
			if him.getChildAt(i).visible:
				out.append(him.getChildAt(i))
		return out
	var before: Array = shown.call()
	var skin: int = him.currentBody.currentSkinID
	var balls: int = him.currentBalls
	body["set"].call(false)
	var hidden: Array = shown.call()
	him.setBalls(1)
	_check("Show his body off: only his penis", hidden == [him.penis] and not body["get"].call() and not him.balls.visible
		and not him.armContainer.visible and him.currentBody.currentSkinID == skin, str(hidden))
	him.setBalls(balls)
	body["set"].call(true)
	_check("Show his body on: as before", shown.call() == before and body["get"].call() and him.armContainer.visible,
		"%s %s" % [before, shown.call()])

	var res := _spec("behaviour", "Resistance")
	res["set"].call(0.25)
	res["release"].call()
	var want: float = 25.0
	_check("slider: resistance", absf(res["get"].call() - 0.25) < 0.01 and absf(g.introResistance - want) < 0.5,
		"%s %s" % [res["get"].call(), g.introResistance])
	res["reset"].call()
	_check("slider: reset to the default", absf(g.introResistance - g.defaultResistance) < 0.5, str(g.introResistance))

	var iris := _spec("her", "Iris")
	iris["pick"].call(2)
	_check("arrow list: iris 3", g.characterControl.currentIris == 2 and iris["index"].call() == 2,
		str(g.characterControl.currentIris))
	iris["pick"].call(0)
	_check("arrow list: back to iris 1", g.characterControl.currentIris == 0)

	var top := _spec("clothes", "Top")
	top["pick"].call(1)
	var tc: CharacterElementHelper = g.characterControl.topControl
	_check("costume slot: top", tc.selection == 1 and top["index"].call() == 1, str(tc.selection))
	var col := _spec("clothes", "Top colour")
	col["set"].call({"r": 10, "g": 20, "b": 30, "a": 1.0})
	_check("costume colour", tc.rgb1.r == 10 and tc.rgb1.g == 20 and tc.rgb1.b == 30, str(tc.rgb1))
	top["pick"].call(0)

	var lip := _spec("her", "Lipstick")
	lip["set"].call({"r": 200, "g": 10, "b": 10, "a": 0.5})
	_check("colour: lipstick", g.characterControl.lipstickRGB.r == 200 and is_equal_approx(g.characterControl.lipstickRGB.a, 0.5),
		str(g.characterControl.lipstickRGB))

	var auto := _spec("scene", "Auto mode")
	auto["set"].call(true)
	_check("auto mode on", g.autoModeOn)
	auto["set"].call(false)
	_check("auto mode off", not g.autoModeOn)

	var mood: Dictionary = {}
	for grp in menu._groups_of(menu._find_section("behaviour")):
		if grp["title"] == "Mood":
			mood = grp["controls"][0]
	_check("mood list has the extension moods", "Smug" in mood["options"].call() and "Ahegao" in mood["options"].call())
	mood["set"].call("Smug")
	_check("mood: Smug", Moods.current() == "Smug")
	mood["set"].call("Happy")
	_check("mood: Happy", Moods.current() == "Happy")
	mood["set"].call("Normal")

	var msaa := _spec("settings", "MSAA")
	msaa["set"].call("Off")
	_check("choice: MSAA off", Flash.get_tree().root.msaa_2d == Viewport.MSAA_DISABLED and msaa["get"].call() == "Off")
	msaa["set"].call("2x")

	var bg := _spec("scene", "Background")
	bg["pick"].call(0)
	_check("background picker", g.bgID == 1 and bg["options"].call()[0] == "Lab", str(g.bgID))

	# refreshing every visible row (what the menu does while open) reads all getters without errors
	for s in menu.sections:
		menu.show_section(s["id"])
		menu.build_now()
		menu._refresh_rows()
	_check("all rows refresh", true)
	var no_reset := []   # every slider has its back-to-the-default button
	for s in menu.sections + MenuSchema.extension_pages():
		for grp in menu._groups_of(s):
			for c in grp["controls"]:
				if c.get("type", "") == "slider" and not c.has("reset"):
					no_reset.append(c.get("label", ""))
	_check("every slider can go back to its default", no_reset.is_empty(), str(no_reset))
	g.characterControl.setBreasts(20)
	g.characterControl.chooseBreasts(g.characterControl.defaultBreastSize())
	var cc = g.characterControl
	_check("breast size back to the character's", cc.currentChar >= g.baseCharNum
		or cc.breastSize == cc.characters[cc.currentChar].breastSize, "%d %d" % [cc.breastSize, cc.currentChar])

	# the character code field: Load (a button that takes no focus) reads what was pasted while the field still has
	# focus; Generate shows its code in the focused field, so losing focus does not write the old text back
	var code_row := MenuWidgets.build(_spec("characters", "Code"))
	menu.add_child(code_row)
	var le: LineEdit = code_row.find_children("*", "LineEdit", true, false)[0]
	le.grab_focus()
	le.text = "charName:pasted"
	le.text_changed.emit(le.text)
	_check("code field: pasted text reaches Load", CharacterCode.codeText == "charName:pasted",
		CharacterCode.codeText.left(40))
	CharacterCode.generateText()
	code_row.get_meta("refresh").call()
	le.release_focus()
	_check("code field: Generate shown while focused", le.text.begins_with("charName:") and le.text != "charName:pasted"
		and CharacterCode.codeText == le.text, le.text.left(40))
	code_row.queue_free()

	# sliders and dropdowns: the label always on a line of its own (short or long); other controls: a label that does
	# not fit beside its control goes above it (a toggle's label wraps), short ones stay on one line
	var fits := []
	var opts := ["One", "Two", "Three", "Four", "Five"]
	for spec in [{"type": "slider", "label": "Short", "get": func(): return 0.5, "set": func(_v): pass},
			{"type": "pick", "label": "Short", "options": opts, "index": func(): return 0, "pick": func(_i): pass},
			{"type": "choice", "label": "Short", "options": opts, "get": func(): return "One", "set": func(_v): pass},
			{"type": "text", "label": "Short", "get": func(): return "", "set": func(_v): pass},
			{"type": "text", "label": "A long text field label that cannot fit", "get": func(): return "", "set": func(_v): pass},
			{"type": "toggle", "label": "A long toggle label that cannot fit at all", "get": func(): return true, "set": func(_v): pass}]:
		var r := MenuWidgets.build(spec)
		menu.add_child(r)
		r.size = Vector2(200, MenuWidgets.ROW_H)
		if not r is VBoxContainer:   # (a row of two lines from the start fits as it is)
			MenuWidgets._fit(r, r.get_child(1), spec["type"])
		var l: Label = r.get_child(0).get_child(0)
		fits.append([r.vertical, l.autowrap_mode != TextServer.AUTOWRAP_OFF])
		r.free()
	_check("labels: sliders and dropdowns on two lines; long ones two lines / wrapped, short ones one line",
		fits == [[true, false], [true, false], [true, false], [false, false], [true, false], [false, true]], str(fits))


## Behaviour's cards fold (MenuFold): all open at first; the button and a click on the heading; the state kept; none
## in search results.
func _fold_checks() -> void:
	menu.open_menu()
	menu.show_section("behaviour")
	menu.build_now()
	var cards := {}
	for card in menu._cache["behaviour"].get_children():
		if not card is PanelContainer:
			continue
		var cv: VBoxContainer = card.get_child(0)
		var h: HBoxContainer = cv.get_child(0)
		cards[(h.get_child(1).get_child(0) as Label).text] = [h, cv.get_child(1)]   # fold, title box (title, count, tag), reset
	_check("fold: Behaviour cards have a fold button", cards.has("RESISTANCE") and cards.has("THROAT")
		and (cards["THROAT"][0].get_child(0) as Button).text in ["▸", "▾"], str(cards.keys()))
	var all_open := true
	for k in cards:
		if not cards[k][1].visible:
			all_open = false
	_check("fold: every card open at first", all_open)
	var fold_btn: Button = cards["THROAT"][0].get_child(0)
	fold_btn.pressed.emit()
	_check("fold: the button folds it, and it is kept", not cards["THROAT"][1].visible and fold_btn.text == "▸"
		and PortSettings.get_value("menu_fold", "behaviour/Throat", false) == true)
	var count: Label = cards["THROAT"][0].get_child(1).get_child(1)
	_check("fold: a folded card shows how many settings it holds", count.visible and count.text.begins_with("("))
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	cards["THROAT"][0].gui_input.emit(click)
	_check("fold: a click on the heading opens it again", cards["THROAT"][1].visible and fold_btn.text == "▾"
		and PortSettings.get_value("menu_fold", "behaviour/Throat", true) == false)
	# a card's reset: change a game checkbox, a game slider and extension settings in Throat, the collar's stiffness in
	# Resistance and the swallow queue in Swallowing; ↺ once only asks, twice sets Throat back and leaves the others
	var x = Extensions.get_extension("throatcumbulge")
	if g.gagging:
		GameOptions.setGagging(false)
	x.set_setting("cum_bulge", true)
	x.set_setting("follow_size", true)
	x.set_setting("queue", 3)
	GameOptions.setThroatBulge(1.0)
	var bulge0: float = g.throatBulgeAmount
	GameOptions.setThroatBulge(1.35, false)
	ThroatRings.set_stiffness(0.9)
	var hx: HBoxContainer = cards["THROAT"][0]
	var r: Button = hx.get_child(hx.get_child_count() - 1)
	r.pressed.emit()
	_check("card reset: the first press only asks", r.text == "Reset?" and not g.gagging and x.get_setting("cum_bulge"))
	r.pressed.emit()
	_check("card reset: the second sets Throat back (game checkbox, game slider, extension settings)", g.gagging
		and not x.get_setting("cum_bulge") and not x.get_setting("follow_size") and is_equal_approx(g.throatBulgeAmount, bulge0)
		and r.text == "↺", "gagging %s cum bulge %s follow %s bulge %s/%s" % [g.gagging, x.get_setting("cum_bulge"),
		x.get_setting("follow_size"), g.throatBulgeAmount, bulge0])
	_check("card reset: the other cards stay", is_equal_approx(ThroatRings.stiffness, 0.9) and x.get_setting("queue") == 3)
	# the game's throat bulge: per character while throatcumbulge is on (its code field), saved with her
	var tb := _spec("behaviour", "Throat bulge")
	_check("throat bulge: per character with throatcumbulge on", MenuWidgets.per_character(tb))
	tb["set"].call(1.2 / 1.5)
	tb["release"].call()
	_check("throat bulge: saved in her code", "throatvanillabulge:1.20000" in str(g.saveData._d("lastCharData")),
		str(g.saveData._d("lastCharData")).right(60))
	Extensions.set_enabled("throatcumbulge", false)
	_check("throat bulge: everyone's with throatcumbulge off", not MenuWidgets.per_character(tb))
	Extensions.set_enabled("throatcumbulge", true)
	x = Extensions.get_extension("throatcumbulge")
	tb["reset"].call()
	x.set_setting("queue", 0)
	var hr: HBoxContainer = cards["RESISTANCE"][0]
	var rr: Button = hr.get_child(hr.get_child_count() - 1)
	rr.pressed.emit()
	rr.pressed.emit()
	_check("card reset: Resistance back, the collar's stiffness too", is_equal_approx(ThroatRings.stiffness,
		ThroatRings.DEFAULT_STIFFNESS))
	# a "detail" row goes under its card's Fine-tune line (folded at first, kept); a per-character row has the mark
	var probe_shown := [true]
	var probe := {"type": "toggle", "label": "Fine-tune probe", "section": "behaviour", "group": "Throat",
		"level": "detail", "scope": "character", "get": func(): return false, "set": func(_on: bool): pass,
		"visible": func(): return probe_shown[0]}
	SDTMenu.add_control(probe)
	menu._show()
	menu.build_now()
	menu._refresh_rows()
	var fine: Button = null
	var probe_row: Control = null
	for n in menu._cache["behaviour"].find_children("*", "", true, false):
		if n.has_meta("spec") and n.get_meta("spec").get("label") == "Fine-tune probe":
			probe_row = n
	if probe_row != null and probe_row.get_parent().has_meta("line"):
		fine = probe_row.get_parent().get_meta("line")
	var fine_count := func() -> int: return fine.text.get_slice("(", 1).to_int()
	_check("fine-tune: a detail row is under a folded Fine-tune line", fine != null and probe_row != null
		and fine.text.begins_with("▸ Fine-tune (") and not probe_row.is_visible_in_tree(), str(fine.text if fine else null))
	if fine != null and probe_row != null:
		var n0: int = fine_count.call()
		probe_shown[0] = false
		menu._refresh_rows()
		menu._refresh_rows()   # (the line counts before its rows refresh)
		_check("fine-tune: a hidden detail row is not counted", fine_count.call() == n0 - 1, "%d -> %d" % [n0, fine_count.call()])
		probe_shown[0] = true
		menu._refresh_rows()
		menu._refresh_rows()
		fine.pressed.emit()
		_check("fine-tune: the line opens it, and it is kept", probe_row.is_visible_in_tree() and fine.text == "▾ Fine-tune"
			and PortSettings.get_value("menu_fine_tune", "behaviour/Throat", false) == true)
		_check("scope: a per-character row has the mark and says so", probe_row.get_child(0).get_child_count() == 2
			and probe_row.get_child(0).get_child(1).tooltip_text == MenuWidgets.CHARACTER_TIP)
		fine.pressed.emit()
	menu.query = "fine-tune probe"
	menu._show()
	menu.build_now()
	var shown := false
	var fine_found := false
	for n in menu._search_view.find_children("*", "", true, false):
		if n.has_meta("spec") and n.get_meta("spec").get("label") == "Fine-tune probe":
			shown = n.is_visible_in_tree()
		if n is Button and n.text.contains("Fine-tune"):
			fine_found = true
	_check("fine-tune: search shows detail rows, no Fine-tune line", shown and not fine_found)
	SDTMenu._ext_controls.erase(probe)
	SDTMenu._controls_version += 1
	PortSettings.set_value("menu_fine_tune", "behaviour/Throat", false)
	menu.query = "swallow queue"
	menu._show()
	var found := 0
	for b in menu._content.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text in ["▸", "▾"]:
			found += 1
	_check("fold: none in search results", found == 0)
	# the new-character / character-code switches: one table (Mods), not on the extensions' own pages
	var parts: Array = MenuOptOuts.rows().map(func(r): return "%s:%s:%s:%s" % [r[0].id, r[1], r[2] != "", r[3] != ""])
	_check("opt-outs: one table row per extension part", "moremoods:eye roll:false:true" in parts
		and "gaggeddialog::false:true" in parts, str(parts))
	var gd_page: Dictionary = MenuSchema.extension_page("gaggeddialog")
	var gd_labels: Array = []
	for grp in gd_page["groups"]:
		gd_labels.append_array(grp["controls"].map(func(c): return c.get("label", "")))
	_check("opt-outs: not on the extension's page", not "Save the modes in the character code" in gd_labels
		and not gd_labels.is_empty(), str(gd_labels))
	var gd = Extensions.get_extension("gaggeddialog")
	var gd_spec: Dictionary = MenuOptOuts.specs().filter(func(s): return s.get("owner") == "gaggeddialog")[0]
	gd_spec["set"].call(false)
	_check("opt-outs: the table's switch sets the setting", gd.get_setting("enablevanillasaving") == false)
	var speech: Dictionary = SDTMenu._ext_controls.filter(func(s): return s.get("label") == "Speech when gagged")[0]
	_check("opt-outs: Code off leaves the field out at once, and the mark", not CharacterCode.make(false).contains("gaggeddialog:")
		and not MenuWidgets.per_character(speech))
	gd_spec["set"].call(true)
	_check("opt-outs: Code on puts it back, and the mark", CharacterCode.make(false).contains("gaggeddialog:")
		and MenuWidgets.per_character(speech))
	menu.query = ""
	menu._show()
	menu.close_menu()


func _settings_checks() -> void:
	var side := _spec("settings", "Menu side")
	side["set"].call("Left")
	_check("menu on the left", menu._dock.anchor_left == 0.0 and menu._dock.offset_left == 0.0)
	side["set"].call("Right")
	_check("menu on the right", menu._dock.anchor_left == 1.0)

	var pause := _spec("settings", "Pause while the menu is open")
	pause["set"].call(false)
	_check("pause off resumes the game", not g.gamePaused)
	menu.close_menu()
	menu.open_menu("settings")
	_check("pause off: open menu keeps playing", menu.is_open and not g.gamePaused)
	pause["set"].call(true)
	_check("pause on pauses", g.gamePaused)

	# "Open at the screen edge" (the original's hover options): the mouse stays at the edge, the menu opens; it
	# leaves, a menu opened that way closes; one opened otherwise stays
	menu.close_menu()
	var hover_was: bool = g.hoverOptions
	_spec("settings", "Open at the screen edge")["set"].call(true)
	var edge := Vector2(menu._root.get_global_rect().end.x - 2, menu._root.get_global_rect().get_center().y)
	var away := menu._root.get_global_rect().get_center() - Vector2(300, 0)
	var run := func(at: Vector2, secs: float):
		menu.test_mouse = at
		for i in roundi(secs / 0.05):
			menu._process(0.05)
	run.call(edge + Vector2(200, 0), 1.0)
	_check("hover: a mouse past the window's edge (a drag) does not open it", not menu.is_open)
	run.call(edge, 0.3)
	var early := menu.is_open
	run.call(edge, 0.4)
	_check("hover: the menu opens after a moment at the edge", not early and menu.is_open)
	run.call(edge + Vector2(-60, 0), 1.0)
	_check("hover: it stays open with the mouse on it", menu.is_open)
	run.call(away, 1.0)
	_check("hover: it closes when the mouse leaves", not menu.is_open)
	menu.open_menu("settings")
	run.call(away, 1.0)
	_check("hover: a menu opened otherwise stays open", menu.is_open)
	menu.close_menu()
	_spec("settings", "Open at the screen edge")["set"].call(false)
	run.call(edge, 1.0)
	_check("hover: off, the edge only shows the tab", not menu.is_open)
	menu.test_mouse = null
	GameOptions.setHoverOptions(hover_was)
	menu.open_menu("settings")
	# bukkake mode: a Him row, not saved
	var bm := _spec("him", "Bukkake mode")
	bm["set"].call(true)
	_check("bukkake mode: the Him row switches it", g.bukkakeMode and bm["get"].call())
	bm["set"].call(false)

	# colour popups: swatches and recent colours are kept between runs
	var cp := ColorPicker.new()
	menu.add_child(cp)
	MenuWidgets._load_swatches(cp)
	cp.add_preset(Color(0.2, 0.4, 0.6))
	cp.add_recent_preset(Color(0.6, 0.4, 0.2))
	MenuWidgets._save_swatches(cp)
	_check("colours: a swatch and a recent colour are saved",
		Color(0.2, 0.4, 0.6).to_html(true) in PortSettings.get_value(MenuWidgets.SWATCH_CFG, "swatches", [])
		and Color(0.6, 0.4, 0.2).to_html(true) in PortSettings.get_value(MenuWidgets.SWATCH_CFG, "recent", []))
	cp.erase_preset(Color(0.2, 0.4, 0.6))
	cp.erase_recent_preset(Color(0.6, 0.4, 0.2))
	MenuWidgets._save_swatches(cp)
	cp.queue_free()

	_check("no Classic menu setting", _spec("settings", "Classic menu").is_empty())
	menu.close_menu()
	Hotkeys.pressed(KEY_O, false, false, false)
	_check("the game's O key opens the menu", menu.is_open and menu.section == "settings")
	Extensions.set_vanilla_mode(true)
	menu.apply_mode()
	_check("Vanilla mode keeps the menu", SDTMenu.active() and menu.is_open)
	Extensions.set_vanilla_mode(false)
	menu.apply_mode()
	_check("leaving Vanilla mode", SDTMenu.active())


## Developer mode: off by default and never built then; a collapsed panel with the menu's layout on the other side;
## both panels open together; the FPS counter beside a left panel; switched off and remembered.
func _dev_mode_checks() -> void:
	menu.close_menu()
	_check("developer mode off by default", not SDTMenu.dev_mode_enabled() and SDTMenu.dev == null)
	_check("developer mode off: no behaviour vetoes or observers, no event log", not DevBehaviour._active
		and DevBehaviour._watch_fns.is_empty() and not Journal.active and not Journal._tick_fn.is_valid())
	var side := _spec("settings", "Menu side")
	side["set"].call("Right")
	_spec("settings", "Developer mode")["set"].call(true)
	var dev = SDTMenu.dev
	_check("developer panel made", dev is DevMenu and dev._root != null)
	_check("developer mode remembered", bool(PortSettings.get_value("developer", "enabled", false)))
	_check("developer panel starts collapsed", not dev.is_open and not dev._dock.visible)
	_check("developer panel: search, sections, help line", dev._search != null and dev._nav_buttons.size() == 9)
	_check("developer tab says DEBUG", dev._tab.text.replace("\n", "") == "DEBUG")
	_check("menu right: developer panel left", dev._left() and not menu._left())
	dev.open_menu()
	dev.build_now()
	var w: float = dev._root.size.x
	_check("developer panel at the left edge", is_zero_approx(dev._dock.get_global_rect().position.x))
	_check("developer panel does not pause", not g.gamePaused)
	_check("FPS counter beside a left panel", is_equal_approx(SDTMenu.left_inset(), SDTMenu.WIDTH))
	dev.query = "frame rate"
	dev._show()
	_check("developer search finds its own options", dev._heading.text.begins_with("1 option"), dev._heading.text)
	dev.query = ""
	dev._show()
	menu.open_menu()
	var inside := _press(dev._dock.get_global_rect().get_center())
	var scene := _press(Vector2(w * 0.5, 200))
	_check("clicking the developer panel keeps the menu open", not menu.outside_click(inside) and not dev.outside_click(inside))
	_check("clicking the scene closes both", menu.outside_click(scene) and dev.outside_click(scene))
	menu.close_menu()
	side["set"].call("Left")
	_check("menu left: developer panel right", not dev._left() and is_equal_approx(dev._dock.get_global_rect().end.x, w))
	_check("FPS counter at the left with nothing open there", is_zero_approx(SDTMenu.left_inset()))
	Extensions.set_vanilla_mode(true)
	menu.apply_mode()
	_check("Vanilla mode hides the developer panel", not dev.is_open and not dev._tab.visible)
	Extensions.set_vanilla_mode(false)
	menu.apply_mode()
	_spec("settings", "Developer mode")["set"].call(false)
	_check("developer mode off closes it and hides its tab", not dev.is_open and not dev._tab.visible)
	_check("developer mode off remembered", not bool(PortSettings.get_value("developer", "enabled", true)))
	side["set"].call("Right")


func _press(pos: Vector2) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = pos
	return e


## Behaviour tabs (DevBehaviour): a row per behaviour, automation off = a veto that the panel's own call passes,
## freeze / restore, remembering, and nothing left behind when Developer mode goes off or Vanilla mode comes on.
func _behaviour_checks() -> void:
	var her = g.her
	_spec("settings", "Developer mode")["set"].call(true)
	var dev = SDTMenu.dev
	_check("behaviour tabs: Eyes, Mouth, Fluids, State, Him", ["dev_eyes", "dev_mouth", "dev_fluids", "dev_state", "dev_him"]
		.all(func(id): return dev._nav_buttons.has(id)))
	_check("developer mode on: observers on every behaviour", DevBehaviour._active
		and DevBehaviour._watch_fns.size() == DevBehaviour.hooks().size())
	dev.open_menu("dev_mouth")
	dev.build_now()
	_check("Mouth tab: All off / on, 10 rows, 3 hand settings", dev._rows.size() == 14, str(dev._rows.size()))
	_check("everything on at first", DevBehaviour.off_count() == 0)
	var was := [her.swallowing, her.cumInMouth]
	DevBehaviour.set_auto(&"Her.swallow", false)
	her.swallowing = false
	her.swallow()
	_check("Swallow off: she does not swallow by herself", not her.swallowing)
	_check("Swallow off: the status names the veto", DevBehaviour.status(&"Her.swallow").contains("vetoed by Developer mode"),
		DevBehaviour.status(&"Her.swallow"))
	var free: bool = not her.passedOut and not her.speaking
	DevBehaviour.call_now(&"Her.swallow", func(): her.swallow())
	_check("Swallow off: the call button still works", not free or her.swallowing)
	_check("the button's call shows as called from here", not free or DevBehaviour.status(&"Her.swallow").contains("called from here"),
		DevBehaviour.status(&"Her.swallow"))
	DevBehaviour.set_auto(&"Her.swallow", true)
	her.swallowing = was[0]
	her.cumInMouth = 10
	var winces := [0]
	var count := func(_c): winces[0] += 1
	Hooks.add_before(&"Her.wince", count, "menu_checks")
	DevBehaviour.call_now(&"", func(): DevBehaviour._gulp_without_squint(her))
	_check("Gulp, no squint: a gulp without her wince", winces[0] == 0 and her.cumInMouth < 10
		and not Hooks.has_value(&"Her.swallowWince"), "%d %d" % [winces[0], her.cumInMouth])
	Hooks.remove_owner("menu_checks")
	her.cumInMouth = was[1]
	_teeth_tongue_checks()
	_spurt_checks()
	_journal_checks()
	DevTuning.set_clench_time(5.0)
	DevTuning.set_spam_j(true)
	var tools: Array = dev.sections.filter(func(sec): return sec["id"] == "dev_tools")[0]["groups"]
	var air := {}
	for c in tools.filter(func(grp): return grp["title"] == "Her")[0]["controls"]:
		air[c.get("label", "")] = c
	_check("Tools > Her: Air, Oxygen, and their now", ["Air", "Oxygen", "Air now", "Oxygen now"].all(func(k): return air.has(k)))
	air["Air"]["set"].call(100.0)
	air["Oxygen"]["set"].call(80.0)
	_check("Air 100: out of breath at half of it; Oxygen 80", g.breathLevelMax == 100.0 and g.outOfBreathPoint == 50.0
		and g.her.passOutMax == 80.0)
	# a mood's lowered breath, as moremoods does it: a share of her base air
	var mood_air := Hooks.add_modifier(&"Her.breathMax", {"phase": Hooks.MOOD, "op": "fn",
		"fn": func(v, _her): return v * 4.0 / g.BREATH_MAX}, "menu_checks")
	g.resolveBreath()
	_check("Air by hand is her base, a mood scales it (moremoods' lowered breath: 4 of 50)", g.breathLevelMax == 8.0,
		str(g.breathLevelMax))
	_check("The Air slider shows her base, not the mood's", air["Air"]["get"].call() == 100.0, str(air["Air"]["get"].call()))
	DevBehaviour.set_all(false)
	_check("Freeze all switches off every behaviour", DevBehaviour.off_count() == DevBehaviour.hooks().size())
	DevBehaviour.set_all(true, "eyes")
	_check("All on in one tab", not DevBehaviour.is_off(&"Her.blink") and DevBehaviour.is_off(&"Her.swallow"))
	DevBehaviour.set_all(true)
	_check("Restore all", DevBehaviour.off_count() == 0)
	DevBehaviour.set_remember(true)
	DevBehaviour.set_auto(&"Him.ejaculate", false)
	_check("Remember on: switched-off automation saved", "Him.ejaculate" in PortSettings.get_value("dev_behaviour", "off", []))
	DevBehaviour.set_remember(false)
	_check("Remember off: nothing saved, the session keeps it", PortSettings.get_value("dev_behaviour", "off", ["x"]).is_empty()
		and DevBehaviour.is_off(&"Him.ejaculate"))
	Extensions.set_vanilla_mode(true)
	menu.apply_mode()
	_check("Vanilla mode: no vetoes or observers", not DevBehaviour._active and DevBehaviour._watch_fns.is_empty())
	Extensions.set_vanilla_mode(false)
	menu.apply_mode()
	_check("Vanilla mode off again: the session's switches return", DevBehaviour._active and DevBehaviour.is_off(&"Him.ejaculate"))
	DevBehaviour.set_all(true)
	dev.close_menu()
	_spec("settings", "Developer mode")["set"].call(false)
	_check("Developer mode off: no vetoes or observers left", not DevBehaviour._active and DevBehaviour._watch_fns.is_empty())
	_check("Developer mode off: hand settings back to the game's", DevTuning._mods.is_empty() and not DevTuning._spam_fn.is_valid()
		and DevTuning.clench_s == 0.0 and not Hooks.has_value(&"Her.clenchTime"))
	_check("Developer mode off: a mood's air stays", g.breathLevelMax == 4.0 and g.outOfBreathPoint == 2.0,
		"%s %s" % [g.breathLevelMax, g.outOfBreathPoint])
	Hooks.remove_modifier(mood_air)
	g.resolveBreath()
	_check("Developer mode off: her air and oxygen the game's again", g.breathLevelMax == 50.0 and g.outOfBreathPoint == 25.0
		and g.her.passOutMax == 40.0)
	_check("Developer mode off: the event log stops, no hooks or tick of its own", not Journal.active
		and not Journal._tick_fn.is_valid() and not Flash.tick_after.any(func(f): return f == Journal._tick_fn))
	var n0: int = Journal.lines.size()
	Journal.log("other", "nothing")
	_check("Developer mode off: Journal.log does nothing", Journal.lines.size() == n0)


## The event log (Journal): folding, swallow lines, vetoes, a state change held HOLD ticks, hidden groups.
func _journal_checks() -> void:
	var her = g.her
	_check("log: on with Developer mode", Journal.active and Journal._tick_fn.is_valid())
	var was := [her.swallowing, her.speaking, her.passedOut, her.cumInMouth, her.breathing]
	Journal.clear()
	Journal.log("other", "a")
	Journal.log("other", "a")
	Journal.log("other", "b")
	_check("log: the same line again is folded", Journal.lines.size() == 2 and Journal.lines[0][3] == 2
		and Journal.as_text().contains("a  x2"), Journal.as_text())
	Journal.clear()
	her.swallowing = false
	her.speaking = false
	her.passedOut = false
	her.cumInMouth = 20
	her.swallow(0.8, false)
	her.swallow(0.8, false)
	her.gulp()
	Journal._tick()
	var t := Journal.as_text()
	_check("log: swallow starts, a dropped request, the gulp", t.contains("Swallow starts (strength 0.80, 20 in her mouth)")
		and t.contains("Asked to swallow: dropped, already swallowing") and t.contains("Gulp: took ")
		and t.find("Swallow starts") < t.find("dropped") and t.find("dropped") < t.find("Gulp"), t)
	Journal.clear()
	DevBehaviour.set_auto(&"Her.cough", false)
	her.cough()
	Journal._tick()
	DevBehaviour.set_auto(&"Her.cough", true)
	_check("log: a veto names who", Journal.as_text().contains("Cough vetoed by Developer mode"), Journal.as_text())
	Journal.clear()
	Journal._prev.clear()
	Journal._tick()
	her.breathing = not was[4]
	Journal._tick()
	_check("log: a state change waits HOLD ticks", not Journal.as_text().contains("breath"), Journal.as_text())
	Journal._since["breathing"][1] -= Journal.HOLD   # as if HOLD ticks went by
	Journal._tick()
	t = Journal.as_text()
	_check("log: then one line", t.contains("Holds her breath") or t.contains("Breathes again"), t)
	Journal.shown["breath"] = false
	_check("log: hidden groups are left out of the text", not Journal.as_text().contains("breath")
		and Journal.as_text(false).contains("breath"))
	Journal.shown["breath"] = true
	Journal.clear()
	her.swallowing = was[0]
	her.speaking = was[1]
	her.passedOut = was[2]
	her.cumInMouth = was[3]
	her.breathing = was[4]


## Her teeth (Her.releaseTeeth, Her.clenchTime, Her.clenchTaps through the hand settings) and her tongue's rows
## (Tongue.startMovingTongue: the Tongue out switch vetoes only "out").
func _teeth_tongue_checks() -> void:
	var her = g.her
	var was := [her.gagged, her.mouthFull]
	her.gagged = false
	her.mouthFull = false
	her.clenchTeeth = false
	var taps := [0]
	var tap := func(_c): taps[0] += 1
	Hooks.add_before(&"Her.tapHands", tap, "menu_checks")
	her.startClenchingTeeth()
	_check("teeth: the game's clench time (2 to 6 s) and its taps", her.clenchTeeth and her.clenchedTeethTime >= 60
		and her.clenchedTeethTime < 180 and taps[0] == 1)
	her.releaseTeeth()
	_check("teeth: Release teeth unclenches them now", not her.clenchTeeth)
	DevTuning.set_clench_time(5.0)
	DevTuning.set_clench_taps(false)
	her.startClenchingTeeth()
	_check("teeth: Clench time 5 s = 150 ticks, no tap with Taps off", her.clenchedTeethTime == 150 and taps[0] == 1)
	var veto := func(c): c.cancel()
	Hooks.add_before(&"Her.releaseTeeth", veto, "menu_checks")
	her.releaseTeeth()
	_check("teeth: Her.releaseTeeth can be vetoed", her.clenchTeeth)
	Hooks.remove_owner("menu_checks")
	her.releaseTeeth()
	DevTuning.reset()
	_check("teeth: hand settings back to the game's, no modifiers", not Hooks.has_value(&"Her.clenchTime")
		and not Hooks.has_value(&"Her.clenchTaps"))
	her.gagged = was[0]
	her.mouthFull = was[1]
	var t = her.tongue
	DevBehaviour.set_auto(&"Tongue.startMovingTongue", false)
	t.startMovingTongue("out")
	var out_vetoed: bool = DevBehaviour._seen[&"Tongue.startMovingTongue"][0].cancelled
	t.startMovingTongue("in")
	var in_vetoed: bool = DevBehaviour._seen[&"Tongue.startMovingTongue"][0].cancelled
	DevBehaviour.set_auto(&"Tongue.startMovingTongue", true)
	_check("Tongue out off: vetoes her tongue coming out, not going in", out_vetoed and not in_vetoed)


## His spurts: J adds a spurt while he cums (a before handler on Him.ejaculate); Spurt now.
func _spurt_checks() -> void:
	var him = g.him
	var was := [him.ejaculating, him.ejaculation.duplicate()]
	him.ejaculating = true
	him.ejaculation = []
	DevTuning.set_spam_j(true)
	him.ejaculate()
	_check("J adds a spurt: one more each press while he cums", him.ejaculation.size() == 1)
	DevTuning.add_spurt()
	_check("Spurt now: one more", him.ejaculation.size() == 2)
	DevTuning.set_spam_j(false)
	him.ejaculate()
	_check("J adds a spurt off: the game's (nothing while he cums)", him.ejaculation.size() == 2)
	him.ejaculating = was[0]
	him.ejaculation = was[1]


func _extension_checks() -> void:
	menu.open_menu("ext:moremoods")
	menu.build_now()
	_check("moremoods settings page", menu._rows.size() > 20 and menu._heading.text != "", str(menu._rows.size()))
	var mm: SDTExtension = Extensions.get_extension("moremoods")
	var spec := MenuSchema.setting_control(mm, "alphabetizemoods")
	var before: bool = mm.get_setting("alphabetizemoods")
	spec["set"].call(not before)
	_check("setting toggle changes the setting", mm.get_setting("alphabetizemoods") == (not before))
	spec["set"].call(before)
	var sl := MenuSchema.setting_control(mm, "biteoccurancedivisor")
	sl["set"].call(500.0)
	_check("setting slider", is_equal_approx(float(mm.get_setting("biteoccurancedivisor")), 500.0))
	sl["set"].call(float(mm._settings["biteoccurancedivisor"]["default"]))

	# moremoods' modes in Her > Face and Behaviour > Biting
	var roll := _spec("her", "Eye roll")
	_check("eye roll control in Her", roll.get("group", "") == "Face" and roll.get("owner", "") == "moremoods")
	var roll_before: int = mm.face.eyeroll_mode
	roll["set"].call("Roll")
	_check("eye roll control sets the mode", mm.face.eyeroll_mode == 1 and roll["get"].call() == "Roll")
	mm.ui.set_eyeroll(roll_before)
	var lid_before: int = mm.face.eyelid_mode
	_spec("her", "Upper eyelids")["set"].call("Normal")
	var limit := _spec("her", "Eyelid limit")
	_check("eyelid limit hidden unless limited", not limit["visible"].call())
	_spec("her", "Upper eyelids")["set"].call("Both")
	_check("eyelid limit shown with Both", mm.face.eyelid_mode == 3 and limit["visible"].call())
	mm.ui.set_eyelid(lid_before)
	var bite := _spec("behaviour", "Biting")
	var bite_before: int = mm.behaviour.bite_mode
	bite["set"].call("By slider")
	_check("biting control sets the mode", mm.behaviour.bite_mode == 2 and _spec("behaviour", "Bite chance")["visible"].call())
	mm.ui.set_bite(bite_before)
	Extensions.set_enabled("moremoods", false)
	_check("moremoods off removes its controls", _spec("her", "Eye roll").is_empty())
	Extensions.set_enabled("moremoods", true)
	_check("moremoods on adds them once", menu._groups_of(menu._find_section("her")).filter(func(gr): return gr["title"] == "Face")[0]["controls"].filter(func(c): return c.get("label", "") == "Eye roll").size() == 1)

	SDTMenu.add_control({"type": "toggle", "label": "Test toggle", "owner": "moremoods", "section": "her",
		"group": "Face", "get": func(): return true, "set": func(_v): pass})
	menu.show_section("her")
	var found := _spec("her", "Test toggle")
	_check("extension control in a vanilla group", not found.is_empty())
	# its row is marked by a dot, not the full tag, so the label keeps its width; the help line names the extension
	var ext_row := MenuWidgets.build(found)
	_check("extension row: a dot, the label whole", ext_row.find_children("*", "Panel", true, false).size() == 1
		and ext_row.find_children("*", "Label", true, false).size() == 1)
	ext_row.free()
	menu._show_help(found)
	_check("extension row: the help line names the extension", menu._help.text.contains("(moremoods)"), menu._help.text)
	Extensions.set_enabled("moremoods", false)
	menu.show_section("her")
	menu.build_now()
	var shown := menu._rows.any(func(r): return r.get_meta("spec", {}).get("label", "") == "Test toggle")
	_check("extension off: its controls are hidden", not shown)
	Extensions.set_enabled("moremoods", true)
	SDTMenu.remove_owner("moremoods")
	_check("remove_owner", _spec("her", "Test toggle").is_empty())
	menu.close_menu()


## The dialogue editor (Dialogue > Edit…): loads every line, leaves an unchanged dialogue alone, edits reach the
## game's dialogue, [ / * suggestions, undo, play and back.
func _dialogue_editor_checks() -> void:
	var before: String = g.dialogueControl.exportDialogue()
	MenuSchema.close_then(DialogueEditorPanel.open_editor)
	var p := DialogueEditorPanel.instance
	_check("dialogue editor opens", p != null and p.is_open and g.gamePaused)
	var n := 0
	var dlg: Dictionary = g.dialogueControl.getCurrentDialogue()
	for k in dlg:
		if dlg[k] != null:
			n += dlg[k].size()
	for k in g.dialogueControl.getCurrentFinishes().values():
		n += k.size()
	_check("dialogue editor: every line", p.entries.size() == n, "%d of %d" % [p.entries.size(), n])
	p.close()
	_check("dialogue editor: closing unchanged keeps the dialogue", not g.gamePaused
		and g.dialogueControl.exportDialogue() == before)

	p.open()
	p.current_type = "general"
	p._select([])
	p._add_line()
	p._text.text = "[BLINK] Hello *YOU*"
	p._text_changed()   # (TextEdit reports text changes at the end of the frame)
	_check("dialogue editor: add a line and type", p._sel.size() == 1 and p._sel[0].trigger == "general"
		and p._sel[0].phrase == "[BLINK] Hello *YOU*" and p.dirty)
	p._set_on_selection(func(e): e._put("mood", Her.HAPPY_MOOD))
	g.her.setMood(Her.NORMAL_MOOD)
	_check("dialogue editor: can't play now (mood)", DialogueEditorPanel.why_not(p._sel[0]) == "not now: mood")
	_check("dialogue editor: variables parsed", str(DialogueEditorPanel.parse_vars("a=1, b=>=3, c=x")) == str({"a": 1, "b": ">=3", "c": "x"}))

	p._text.grab_focus()
	p._text.text = "x [BL"
	p._text.set_caret_column(5)
	p._complete()
	_check("dialogue editor: [ suggests actions", p._ac.visible and p._ac_items[0]["insert"] == "[BLINK]")
	p._ac_accept(0)
	_check("dialogue editor: a suggestion replaces what was typed", p._text.text == "x [BLINK]")
	p._text.text = "x *YO"
	p._text.set_caret_column(5)
	p._complete()
	_check("dialogue editor: * suggests wildcards", p._ac_items.any(func(a): return a["insert"] == "*YOU*"))
	p._text.text = "[BLINK] Hello *YOU*"
	p._text_changed()
	p._typing_snapshot = false
	p._text.text = "ZZZ"
	p._text_changed()
	p.undo()
	_check("dialogue editor: undo", p.entries.any(func(e): return e.phrase == "[BLINK] Hello *YOU*")
		and not p.entries.any(func(e): return e.phrase == "ZZZ"))
	p.close()
	_check("dialogue editor: the edit reaches the game",
		g.dialogueControl.exportDialogue().contains("general:\"[BLINK] Hello *YOU*\"{\"mood\":\"Happy\"}"))

	p.open()
	var mine: Array = p.entries.filter(func(e): return e.phrase == "[BLINK] Hello *YOU*")
	_check("dialogue editor: reopened with the line", mine.size() == 1)
	p._select(mine)
	p._play_clicked()
	_check("dialogue editor: play hides it and plays the line", p.playing and not g.gamePaused and p.blocks_mouse()
		and g.dialogueControl.sayingPhrase == "[BLINK] Hello *YOU*")
	var mood_before := Moods.current()
	var arms_before := [g.her.currentLeftArmPosition, g.her.currentRightArmPosition]
	var hold_before: int = g.him.currentArmPosition
	var store: Dictionary = g.dialogueControl.advancedController._dialogueDataStore
	var had_var := store.has("dlgedit_check")
	# as [ANGRY_MOOD] [ARMS_HIS_LEGS] [RELEASE] / [HOLD] [ADD_TEARS] and a "set" in the line would
	g.her.setMood(Her.ANGRY_MOOD if mood_before != Her.ANGRY_MOOD else Her.HAPPY_MOOD)
	g.her.setArmPosition(2 if arms_before[0] != 2 else 1)
	g.him.setArmPosition(1 - hold_before)
	g.her.tears.addTears()
	store["dlgedit_check"] = 1.0
	p._input(_press(Vector2(10, 10)))
	_check("dialogue editor: a click brings it back", not p.playing and g.gamePaused)
	_check("dialogue editor: a played line's mood does not last", Moods.current() == mood_before)
	_check("dialogue editor: a played line's arms, hold, tears and variables do not last",
		[g.her.currentLeftArmPosition, g.her.currentRightArmPosition] == arms_before
		and g.him.currentArmPosition == hold_before and store.has("dlgedit_check") == had_var
		and g.her.tears.tearSpotList.size() == p._before["tears"][4].size())
	p._search.text = "hello"
	p.query = "hello"
	p._show_lines()
	_check("dialogue editor: search finds the line", p._shown.has(mine[0]))
	p._delete()
	p.close()
	_check("dialogue editor: delete", not g.dialogueControl.exportDialogue().contains("Hello *YOU*"))


func _credits_checks() -> void:
	var credits: Array = MenuSchema._help()["groups"].filter(func(gr): return gr["title"] == "Credits")
	_check("credits: in Help", credits.size() == 1)
	var lines: Array = credits[0]["controls"].map(func(c): return c["text"])
	_check("credits: the game and the mods' authors", lines[0] == "Original game: Konashion" and lines[1].begins_with("Mods: "))


func _characters_panel_checks() -> void:
	MenuSchema.close_then(CharactersPanel.open_editor)
	var p: CharactersPanel = CharactersPanel.instance
	_check("characters: panel opens and locks the game's keys", p != null and p.is_open and g.controlLocked)
	if p == null:
		return
	var base := MenuCharacters.count()
	var rows := func(): return p._rows.get_children().filter(func(r): return not r.is_queued_for_deletion())
	_check("characters: every character listed", rows.call().size() == base)
	var unpictured := range(base).filter(func(i): return g.characterList.entries[i].isBaseChar and MenuCharacters.picture(i) == null)
	_check("characters: the game's own have pictures", unpictured.is_empty(), str(unpictured))
	var worn := CharacterCode.make(false)
	for i in base:
		if MenuCharacters.has_clothes(i):
			MenuCharacters.load_costume(i)
			break
	_check("characters: clothes only runs", CharacterCode.make(false) != "" and worn != "")
	p._name.text = "Check! One"
	p.save_new()
	_check("characters: saved under a clean name", MenuCharacters.count() == base + 1
		and MenuCharacters.names()[base] == "Check One" and g.storedChars.back().charData != "")
	_check("characters: the new one is selected", MenuCharacters.index() == base)
	g.saveData.saveCharData(false, 0, false)
	_check("characters: a save held for her mods keeps her selected", MenuCharacters.index() == base)
	_check("characters: saved in the save file", g.saveData._d("customCharNames").has("Check One"))
	p._name.text = "Check Two"
	p.save_new()
	var one: CustomCharacter = MenuCharacters.stored(base)
	var two: CustomCharacter = MenuCharacters.stored(base + 1)
	two.dialogue = "two's dialogue"
	g.saveData.saveCustomChar(two.ID)
	var data := one.charData
	p.rename(one, "Check Three")
	_check("characters: rename keeps the look", MenuCharacters.names()[base] == "Check Three" and one.charData == data
		and g.saveData._d("customCharNames").has("Check Three"))
	var sel := MenuCharacters.index()
	p.rename(MenuCharacters.stored(sel), "Check Five")
	_check("characters: renaming the selected one", sel >= base and MenuCharacters.names()[sel] == "Check Five"
		and MenuCharacters.index() == sel)
	p.rename(MenuCharacters.stored(sel), "Check Two")
	p.query = "three"
	_check("characters: search", p.shown_characters() == [base])
	p.query = ""
	MenuCharacters.move(base + 1, 0)
	_check("characters: moved to the top", MenuCharacters.names()[0] == "Check Two" and MenuCharacters.stored(0) == two)
	_check("characters: position saved", two.menuPosition == 0 and g.saveData._d("customCharOrder").size() == g.storedChars.size())
	MenuCharacters.move(0, base + 1)
	p.update(one)
	_check("characters: update keeps the name and count", one.charName == "Check Three" and MenuCharacters.count() == base + 2)
	p.delete(one)
	_check("characters: delete asks first", MenuCharacters.count() == base + 2 and p.confirming == one)
	p.delete(one)
	_check("characters: deleted", MenuCharacters.count() == base + 1 and not g.storedChars.has(one) and two.ID == 0)
	_check("characters: the next one keeps its dialogue", g.saveData._d("customCharDialogue")[0] == "two's dialogue",
		str(g.saveData._d("customCharDialogue")))
	_check("characters: saved order stays valid", g.saveData._d("customCharOrder").size() == g.storedChars.size())
	p.confirming = two
	p.delete(two)
	_check("characters: back to the game's own", MenuCharacters.count() == base and g.storedChars.is_empty())
	p._name.text = "Check Four"
	p.save_new()
	var first: String = MenuCharacters.names()[0]
	p._hide.button_pressed = true
	_check("characters: hiding leaves the first and the stored ones", p.shown_characters() == [0, base]
		and MenuCharacters.shown_names() == [first, "Check Four"])
	_check("characters: hiding is saved", bool(PortSettings.get_value("characters", "hide_defaults", false)))
	_check("characters: Her > Character follows", MenuCharacters.shown_index() == 1)
	var seen := []
	for i in 4:
		g.characterList.selectNextCharacter()
		seen.append(g.characterList.lastSelectedID)
	_check("characters: next character skips the hidden ones", seen == [0, base, 0, base], str(seen))
	g.characterList.selectPrevCharacter()
	_check("characters: previous character too", g.characterList.lastSelectedID == 0)
	MenuCharacters.select_shown(1)
	_check("characters: picking from the shown list", MenuCharacters.index() == base)
	p._hide.button_pressed = false
	_check("characters: all back with the switch off", p.shown_characters().size() == base + 1)
	p.confirming = MenuCharacters.stored(base)
	p.delete(MenuCharacters.stored(base))
	p.close()
	_check("characters: closing gives the keys back", not g.controlLocked and not g.inTextField)


## The backup file (CharacterBackups): a saved list loads back without doubles, the list order entry is not a
## character, "overwrite list" puts the file's characters in place of the list; C / X after the list was cleared.
func _backup_checks() -> void:
	var cl = g.characterList
	var base := MenuCharacters.count()
	var code := CharacterCode.make(false)
	cl.loadCustomChars([{"name": "Backup One", "data": code}, {"name": "Backup Two", "data": code + ";mood:Happy"}])
	_check("backup: two stored", g.storedChars.size() == 2 and MenuCharacters.count() == base + 2)
	var out := []
	for c in g.storedChars:
		out.append(c.saveFileObject())
	out.append(cl.getCharOrderObject())
	var bytes := AMF3.encode(out)
	_check("backup: characters without a picture are saved", out.size() == 3 and out[0]["shotBytes"].is_empty())
	g.overwriteCharList = false
	_check("backup: loads", CharacterBackups._loaded(bytes, ""), AMF3.lastError)
	_check("backup: no doubles, order entry not a character", g.storedChars.size() == 2,
		str(g.storedChars.map(func(c): return c.charName)))
	MenuCharacters.select(base + 1)
	_check("backup: last stored one selected", MenuCharacters.index() == base + 1 and cl.lastSelectedID == base + 1)
	g.overwriteCharList = true
	_check("backup: overwrite loads", CharacterBackups._loaded(bytes, ""), AMF3.lastError)
	g.overwriteCharList = false
	_check("backup: overwrite puts the file's characters in place", g.storedChars.size() == 2
		and g.storedChars.map(func(c): return c.charName) == ["Backup One", "Backup Two"]
		and g.storedChars[1].charData == code + ";mood:Happy")
	_check("backup: saved in the save file", g.saveData._d("customCharNames").size() == 2)
	MenuCharacters.select(base + 1)
	cl.clearStoredChars()
	_check("clear list: the place of C / X stays in the list", cl.lastSelectedID == base - 1, str(cl.lastSelectedID))
	cl.lastSelectedID = base + 1   # (as a stored one selected before the clear left it)
	cl.selectPrevCharacter()
	_check("X after a clear: the last of the game's own", cl.lastSelectedID == base - 1, str(cl.lastSelectedID))
	cl.selectNextCharacter()
	_check("C after a clear: back to the first", cl.lastSelectedID == 0, str(cl.lastSelectedID))
	cl.loadCustomChars([])   # (the save file too)
	_check("backup: list back to the game's own", MenuCharacters.count() == base
		and g.saveData._d("customCharNames").is_empty())


## Dialogue picker (Dialogue.chooseFile / fileChoice): follows the file, not its place in the folder; other loads,
## a cancelled load and an empty file. Writes in Mods/Dialogue, so only with the run's own --mods-dir.
func _dialogue_picker_checks() -> void:
	if not Array(OS.get_cmdline_user_args()).any(func(a): return a.begins_with("--mods-dir=")):
		_check("dialogue picker: skipped (needs --mods-dir)", true)
		return
	var d = g.dialogueControl
	var dir := Flash.mods_dir("Dialogue")
	DirAccess.make_dir_recursive_absolute(dir)
	var write := func(n: String, text: String):
		var f := FileAccess.open(dir.path_join(n), FileAccess.WRITE)
		f.store_string(text)
		f.close()
	write.call("m_check.txt", "general:\"Check line\"\n")
	var names: Array = Dialogue.fileNames()
	d.chooseFile(names.find("m_check"))
	_check("dialogue picker: file chosen", d.filePath.ends_with("m_check.txt")
		and Dialogue.fileNames()[d.fileChoice()] == "m_check")
	write.call("a_check.txt", "general:\"Other line\"\n")
	_check("dialogue picker: a new file before it keeps the choice", Dialogue.fileNames()[d.fileChoice()] == "m_check",
		str(d.fileChoice()))
	write.call("z_empty.txt", "")
	d.chooseFile(Dialogue.fileNames().find("z_empty"))
	_check("dialogue picker: an empty file does not change it", Dialogue.fileNames()[d.fileChoice()] == "m_check")
	var veto := func(c): c.cancel()
	Hooks.add_before(&"Dialogue.loadCustomDialogue", veto, "menu_checks")
	d.chooseFile(Dialogue.fileNames().find("a_check"))
	Hooks.remove(&"Dialogue.loadCustomDialogue", veto)
	_check("dialogue picker: a cancelled load does not change it", Dialogue.fileNames()[d.fileChoice()] == "m_check")
	d.loadCustomDialogue("general:\"From elsewhere\"\n")
	_check("dialogue picker: a dialogue from elsewhere shows Default", d.fileChoice() == 0 and d.filePath == "")
	d.chooseFile(Dialogue.fileNames().find("a_check"))
	_check("dialogue picker: second file chosen", Dialogue.fileNames()[d.fileChoice()] == "a_check")
	d.setupDialogueMod("check mod", false)
	_check("dialogue picker: a dialogue mod adding lines keeps the file", Dialogue.fileNames()[d.fileChoice()] == "a_check")
	d.setupDialogueMod("check mod", true)
	_check("dialogue picker: a dialogue mod replacing it shows Default", d.fileChoice() == 0)
	d.chooseFile(Dialogue.fileNames().find("a_check"))
	d.useDefault()
	_check("dialogue picker: Default", d.fileChoice() == 0 and d.filePath == "")
	_dialogue_mod_checks(d, dir)
	for n in ["m_check.txt", "a_check.txt", "z_empty.txt"]:
		DirAccess.remove_absolute(dir.path_join(n))


## Mods with only dialogue (recorded lines, line settings): in the dialogue list, kept while in use, gone from her code
## when another dialogue takes their place, no part of a costume.
func _dialogue_mod_checks(d, dir: String) -> void:
	var cel = g.customElementLoader
	var path := dir.path_join("spoken.swf")
	var root := ModPackage.new()
	root.setupDialogue("Spoken")
	var sound := FlashSound.new()
	root.registerMod(DialogueMod.new("held", "One", sound, 1.0, "{\"mood\":\"Happy\"}"))
	root.registerMod(DialogueMod.new("held", "Two", sound, 1.0, ""))
	root.registerMod(DialogueMod.new("start", "Three"))
	var cat := ModCatalog.catalog_of(root)
	_check("dialogue mod: known as voiced", cat.get("dialogue") == "voiced" and cat["items"].is_empty(), str(cat))
	g.modCatalog._add(path, cat)
	_check("dialogue mod: in the list", "spoken (voiced)" in Dialogue.fileNames(), str(Dialogue.fileNames()))
	var put_on := func():
		var pkg := LoadedModPackage.new("swfMod")
		pkg.setFilePath(path)
		pkg.filePathOkay = true
		cel.loadedModPackages.append(pkg)
		cel.loadingModPackage = pkg
		cel.parseMod(root)
		cel._keepDialoguePackage(root)
		cel.loadingModPackage = null
	put_on.call()
	var held: Array = d.library.getPhrases("held")
	_check("dialogue mod: lines, sounds and moods", held.map(func(l): return l.mood) == ["Happy", ""]
		and d.library.customAudio.size() == 2 and d.library.allCleared and d.getCurrentLibraryName() == "Spoken")
	_check("dialogue mod: the list shows it", Dialogue.fileNames()[d.fileChoice()] == "spoken (voiced)")
	cel.checkLoadedModPackages()
	_check("dialogue mod: stays in her code", cel.getSwfModsDataString().contains("spoken.swf"))
	d.chooseFile(Dialogue.fileNames().find("a_check"))
	_check("dialogue mod: a file takes its place", not cel.getSwfModsDataString().contains("spoken.swf")
		and d.library.customAudio.is_empty() and Dialogue.fileNames()[d.fileChoice()] == "a_check")
	cel.loadingModPackage = LoadedModPackage.new("swfMod")
	cel.onlyLoadingCostume = true
	cel.parseMod(root)
	cel.onlyLoadingCostume = false
	cel.loadingModPackage = null
	cel.instancedModElements = cel.instancedModElements.filter(func(m): return m.modType != ModTypes.DIALOGUE)
	_check("dialogue mod: a costume leaves her dialogue", Dialogue.fileNames()[d.fileChoice()] == "a_check"
		and d.library.getPhrases("held").all(func(l): return l.phrase != "One"))
	g.modCatalog.dialogues = g.modCatalog.dialogues.filter(func(x): return x["path"] != path)
	g.modCatalog._seen = g.modCatalog._seen.filter(func(x): return x[0] != path)
	d.useDefault()
	root.free()
	# a variable that starts as a class (an embedded sound): set in the constructor only
	var a := FlashAbc.new()
	a.multinames = [{}, {"name": "Pack_line1"}, {"name": "line1"}, {"name": "other"}]
	a.class_by_name = {"Pack": 0, "Pack_line1": 1}
	a.instances = [{"name": "Pack", "super": "", "iinit": 0, "traits": [{"kind": 0, "name": "line1"}]},
		{"name": "Pack_line1", "super": "", "iinit": 1, "traits": []}]
	a.bodies = {0: {"code": PackedByteArray([0xD0, 0x30, 0xD0, 0x60, 1, 0x68, 2, 0xD0, 0x60, 1, 0x68, 3, 0xD0, 0x49, 0, 0x47])}}
	_check("dialogue mod: embedded sounds by variable", a.class_vars("Pack") == {"line1": "Pack_line1"}, str(a.class_vars("Pack")))


## A Loader code mod (ModCatalog._apply_code: a package with only a placeholder piece) is not hers: not in her code,
## not a mod to store with her, and clearing her mods keeps it.
func _code_mod_checks() -> void:
	var cel = g.customElementLoader
	var before := CharacterCode.make(false)
	var pkg := LoadedModPackage.new("swfMod")
	pkg.loaderCode = true
	pkg.setFilePath("Code/check_code.swf")
	pkg.setModDetails("Check code", "")
	var lm := LoadedMod.new(pkg, {"modType": ModCatalog.CODE_TYPE}, null)
	cel.loadedModPackages.append(pkg)
	cel.instancedModElements.append(lm)
	pkg.addElement(lm)
	var code := CharacterCode.make(false)
	_check("code mod: not in her code", code == before, code.right(60))
	g.characterStore.populateMods()
	_check("code mod: not a mod to store with her", not g.characterStore.paths.any(func(p): return p.modPackage == pkg)
		and g.characterStore.allPathsFound)
	cel.clearInstancedMods()
	_check("code mod: clearing her mods keeps it", cel.loadedModPackages.has(pkg) and pkg.hasInstancedMods())
	lm.kill()
	cel.loadedModPackages.erase(pkg)
	cel.updateInstancedModElements()
	for p in g.characterStore.paths:
		p.kill()
	g.characterStore.paths = []


## Where the mod lists put a mod: a mod of pieces without a slot (a bottoms piece on a hair layer) in Body pieces;
## a Loader code mod in Mods > Code mods, movable only to the other code mods lists (Her, Him, Scene) and back.
func _mod_list_place_checks() -> void:
	var cat = g.modCatalog
	var tail_path := Flash.mods_dir("Clothing").path_join("check_tail.swf")
	var code_path := Flash.mods_dir("Clothing").path_join("check_code.swf")
	cat._add_entries(tail_path, {"items": [{"item": 0, "modType": ModTypes.BOTTOMS, "name": "tail",
		"targetElement": "dynamicHairUnder"}], "modName": "Check tail"})
	cat._add_entries(code_path, {"items": [], "code": true, "modName": "Check code"})
	var tail: Dictionary = cat.find(ModCatalog._relative(tail_path), [0])
	_check("a mod of pieces without a slot is in Body pieces", tail.get("picker") == ModCatalog.BODY_LIST
		and tail["companions"].is_empty(), str(tail))
	var code: Dictionary = cat.find(ModCatalog._relative(code_path), [])
	_check("a code mod is in Mods > Code mods", code.get("picker") == ModCatalog.CODE_LIST, str(code))
	_check("a code mod moves only to code mods lists", ModCatalog.targets_for(code) == ModCatalog.CODE_TARGETS
		and ModCatalog.targets_for(tail) == ModCatalog.MOVE_TARGETS)
	cat.move(code, "bottoms")
	_check("a code mod does not go to a clothes list", cat.find(code["path"], []).get("picker") == ModCatalog.CODE_LIST)
	cat.move(code, ModCatalog.CODE_HIM_LIST)
	var moved: Dictionary = cat.find(code["path"], [])
	_check("a code mod moves to his code mods", moved.get("picker") == ModCatalog.CODE_HIM_LIST
		and moved.get("moved", false) and cat.auto_id(moved) == ModCatalog.CODE_LIST
		and cat.picker_entries[ModCatalog.CODE_LIST].is_empty(), str(moved))
	cat.move(tail, ModCatalog.CODE_HIM_LIST)
	_check("other mods do not go to code mods lists", cat.find(tail["path"], [0]).get("picker") == ModCatalog.BODY_LIST)
	cat.move(moved, ModCatalog.CODE_LIST)
	_check("back to automatic", cat.find(code["path"], []).get("picker") == ModCatalog.CODE_LIST
		and not cat._moves_now().has(code["path"].to_lower()))
	cat._seen = cat._seen.filter(func(s): return s[0] != tail_path and s[0] != code_path)
	for e in [cat.find(tail["path"], [0]), cat.find(code["path"], [])]:
		cat.entries.erase(e)
		for k in cat.picker_entries:
			cat.picker_entries[k].erase(e)


## A costume-only clear takes a package with other pieces still on out of the list (as the original did); it is
## disposed (its scripts stop) once its last piece goes, by taking that piece off or by a full clear.
func _detached_package_checks() -> void:
	var cel = g.customElementLoader
	for full in [false, true]:
		var pkg := LoadedModPackage.new("swfMod")
		pkg.setFilePath("Clothing/check_detached.swf|0")
		pkg.filePathOkay = true
		pkg.modRoot = FlashSprite.new()
		var pieces := []
		for t in ["checkCostume", "checkOther"]:
			var lm := LoadedMod.new(pkg, {"modType": t}, FlashSprite.new())
			cel.instancedModElements.append(lm)
			pkg.addElement(lm)
			pieces.append(lm)
		cel.loadedModPackages.append(pkg)
		CharacterCode.onlyLoadCostume = true
		cel.clearInstancedMods()
		CharacterCode.onlyLoadCostume = false
		var tag := "full clear" if full else "last piece off"
		_check("detached (%s): out of the list, kept apart, still running" % tag, not cel.loadedModPackages.has(pkg)
			and cel.detachedPackages.has(pkg) and pkg.modRoot != null and not pieces[0].active and pieces[1].active)
		if full:
			cel.clearInstancedMods()
		else:
			cel.clearModTypes(["checkOther"])
		_check("detached (%s): disposed" % tag, not cel.detachedPackages.has(pkg) and pkg.modRoot == null
			and not pieces[1].active)


func _hotkey_panel_checks() -> void:
	var opened := false
	for grp in MenuSchema.hotkey_groups():
		for c in grp["controls"]:
			for btn in c.get("buttons", []):
				if btn[0] == "Edit hotkeys…":
					btn[1].call()
					opened = true
	var p: HotkeyPanel = HotkeyPanel.instance
	_check("hotkey editor: Settings › Hotkeys opens it", opened and p != null and p.is_open and g.controlLocked)
	if p == null:
		return
	_check("hotkey editor: every action listed", p.shown_actions().size() == Hotkeys.actions.size())
	p.group = Hotkeys.GAME
	p._show()
	_check("hotkey editor: the game's keys", p._rows.get_children().filter(func(r): return r.has_meta("action")).size()
		== Hotkeys.actions.filter(func(a): return a["owner"] == Hotkeys.GAME).size())
	p._key_clicked("game:mute")
	var e := InputEventKey.new()
	e.keycode = KEY_N
	e.pressed = true
	_check("hotkey editor: a key button waits for a key", Hotkeys.capturing() and Hotkeys.capture_event(e))
	_check("hotkey editor: the new key is kept", Hotkeys.binding("game:mute") == 78
		and int(PortSettings.get_value("hotkeys", "game:mute", 0)) == 78)
	p.group = HotkeyPanel.CHANGED
	_check("hotkey editor: changed keys", p.shown_actions().map(func(a): return a["id"]) == ["game:mute"])
	p.undo()
	_check("hotkey editor: undo", Hotkeys.binding("game:mute") == 77 and PortSettings.get_value("hotkeys", "game:mute", null) == null)
	p.query = "screenshot"
	_check("hotkey editor: search", p.shown_actions().map(func(a): return a["id"]) == ["game:screenshot"])
	p.query = ""
	p.group = HotkeyPanel.ALL
	p.close()
	_check("hotkey editor: closed, the game's keys back", not p.is_open and not g.controlLocked)


## The mod list page (ModPickList) with made-up entries: None at the top, folders inside folders (subfolders first,
## a folder with one subfolder and no mods of its own shares its row), counts with the subfolders, a folder's mods
## for its "Move all", the search, the current choice, a closed folder kept closed, the rows' places for the lines.
func _modlist_checks() -> void:
	var mk := func(path: String, title: String) -> Dictionary:
		return {"path": path, "title": title, "items": [0], "modTypes": ["Legwear"]}
	var entries := [mk.call("Mods/Clothing/e.swf", "E top level"), mk.call("Mods/Clothing/Legs/a.swf", "A leg"),
		mk.call("Mods/Clothing/Legs/Socks/b.swf", "B sock"), mk.call("Mods/Clothing/Legs/Socks/Thick/c.swf", "C thick"),
		mk.call("Mods/Clothing/Tops/Only/Deep/d.swf", "D deep")]
	var chosen := [0]
	menu.open_menu("clothes")
	ModPickList.open({"title": "Check list", "parent": "clothes", "builtins": func(): return ["None", "Skirt"],
		"entries": func(): return entries, "index": func(): return chosen[0], "pick": func(i: int): chosen[0] = i})
	menu.build_now()
	var tree := _find_tree(menu._cache.get(ModPickList.SECTION))
	if tree == null:
		_check("modlist: the page has its list", false)
		return
	var v: Control = tree.get_parent()
	v.get_meta("refresh").call()
	var top := tree.get_root().get_children()
	var names := top.map(func(it): return it.get_text(0))
	_check("modlist: None first, then Built-in and the Mods folders", names == ["None", "BUILT-IN", "CLOTHING"],
		str(names))
	_check("modlist: None is not in Built-in", top[1].get_text(1) == "1" and top[1].get_child(0).get_text(0) == "Skirt",
		top[1].get_text(1))
	var clothing: TreeItem = top[2]
	var kids := clothing.get_children().map(func(it): return it.get_text(0))
	_check("modlist: subfolders first, then the folder's mods; a folder chain shares a row",
		kids == ["LEGS", "TOPS › ONLY › DEEP", "E top level"], str(kids))
	_check("modlist: a folder counts its subfolders' mods", clothing.get_text(1) == "5"
		and clothing.get_child(0).get_text(1) == "3", clothing.get_text(1) + " " + clothing.get_child(0).get_text(1))
	var legs: TreeItem = clothing.get_child(0)
	var socks: TreeItem = legs.get_child(0)
	_check("modlist: folders inside folders", socks.get_text(0) == "SOCKS" and socks.get_child(0).get_text(0) == "THICK"
		and socks.get_child(1).get_text(0) == "B sock" and legs.get_child(1).get_text(0) == "A leg")
	_check("modlist: a folder's Move all has its subfolders' mods", legs.get_metadata(0)["mods"].size() == 3
		and clothing.get_metadata(0)["mods"].size() == 5)
	var tops: Dictionary = ModPickList._row_tops(tree)
	var margin: float = tree.get_theme_stylebox("panel").get_margin(SIDE_TOP)
	var bad := 0
	for it in tops:
		var r := tree.get_item_area_rect(it)
		if absf(r.position.y + margin - tops[it].x) > 0.01 or absf(r.size.y - tops[it].y) > 0.01:
			bad += 1
	_check("modlist: the rows' places (for the folder lines) are the Tree's", tops.size() == 13 and bad == 0,
		"%d rows, %d off" % [tops.size(), bad])
	ModPickList._filter(tree, "sock")
	var shown := func(it: TreeItem) -> bool:
		while it != null and it != tree.get_root():
			if not it.visible:
				return false
			it = it.get_parent()
		return true
	var a_leg: TreeItem = legs.get_child(1)
	_check("modlist: a search shows a matching folder's mods, subfolders too",
		shown.call(socks.get_child(1)) and shown.call(socks.get_child(0).get_child(0)) and not shown.call(a_leg)
		and not shown.call(top[0]) and not shown.call(clothing.get_child(1)))
	ModPickList._filter(tree, "")
	_check("modlist: an empty search shows everything again", shown.call(a_leg) and shown.call(top[0]))
	ModPickList._choose(a_leg)
	v.get_meta("refresh").call()
	_check("modlist: a click puts the mod on (built-ins first, then the list)", chosen[0] == 3, str(chosen[0]))
	_check("modlist: the current choice is the highlighted row", tree.get_meta("current", null) == a_leg)
	ModPickList._click(legs, tree)
	_check("modlist: a click on a folder closes it", legs.collapsed)
	entries.append(mk.call("Mods/Clothing/Legs/z.swf", "Z new"))
	v.get_meta("refresh").call()
	var legs2: TreeItem = tree.get_root().get_child(2).get_child(0)
	_check("modlist: a closed folder stays closed when the rows are made again", legs2.get_text(0) == "LEGS"
		and legs2.collapsed and legs2.get_text(1) == "4", legs2.get_text(0) + " " + legs2.get_text(1))
	ModPickList._click(legs2, tree)
	menu.show_section("clothes")


func _find_tree(n: Node) -> Tree:
	if n == null:
		return null
	if n is Tree:
		return n
	for c in n.get_children():
		var t := _find_tree(c)
		if t != null:
			return t
	return null
