class_name MenuWidgets
extends RefCounted
## Port addition (not in the original game): builds the Godot controls of the new menu (SDTMenu) from control
## specs (Dictionaries, see MenuSchema). Every row gets a "refresh" meta Callable that re-reads the value with the
## spec's get(), so the menu shows changes made elsewhere (hotkeys, dialogue, character loads).
##
## Spec keys: type, id, label, tip, owner (extension id: shown as a tag), get / set, and per type:
##   toggle   get() -> bool, set(bool)
##   choice   options (Array or Callable -> Array of String), get() -> String, set(String). Up to 4 short options
##            show as buttons, more as a dropdown. side: [text, Callable, tip], a small button beside it
##   pick     options, index() -> int, pick(i): a dropdown (costume slots, hair, ...); with list() -> a ModPickList
##            config, a button that opens that list page instead
##   slider   get() -> float, set(float), min / max (default 0..1), step, release() when let go, reset() for the
##            reset button, format(v) -> String for the value label
##   actions  buttons: Array of [text, Callable]
##   text     get() -> String, set(String) on Enter / focus loss (live: on every change), placeholder
##   color    get() -> {r, g, b, a} (0..255, a 0..1), set(dict) while dragging, release(), alpha (bool)
##   colors   colors: Array of color specs (each may have visible()), shown side by side
##   hsl      get() -> {h, s, l, c}, set(dict), release(), remove()
##   chips    options, get() -> String, set(String): a wrapping row of buttons (moods, backgrounds)
##   note     text
##   hotkey   action: a Hotkeys action id. A key button (click, then press the key; Esc cancels, Delete clears it),
##            a reset button while it is not the default; a key another action also uses shows in WARN
##   custom   build() -> Control (its own refresh: give the Control a "refresh" meta Callable)
##   pair     cells: two specs (slider / toggle / choice), heads: their column names. One row for one thing done in two
##            places ("Wince": in her throat | hilted): the label line, then a control per column side by side; the
##            label line's back-to-the-default button resets both. MenuSchema.pair builds it.
##   heads    heads: the column names, a line over the pair rows that follow (one in the Fine-tune fold too)
## Optional for all: visible() -> bool, enabled() -> bool, wide (label above the control), scope ("character": a
## (or a Callable returning it, for a value saved with the character only while a setting says so, SDTExtension.scope_if)
## small person mark after the label, the value is saved with each character; "global" / "position": no mark),
## level ("detail": the row goes under its card's "Fine-tune" fold, SDTMenu; "main" or none: always shown),
## swatch (a color spec, or an Array of them: colour buttons at the end of the label line, so a thing's amount or
## shape and its colour share one row; each sub-spec's label is its tooltip).

const ROW_H := 18
const ROW_GAP := 7   # between a card's option rows (a thin line in its middle: _draw_divider)
const CONTROL_W := 120


## A row: its meta "spec" is what the menu's help line describes while the mouse is over it (SDTMenu._help_hovered), so
## it has no tooltip of its own; buttons and marks in it have one for what that line does not say.
static func build(spec: Dictionary) -> Control:
	var t: String = spec.get("type", "note")
	var row: BoxContainer
	# (a slider or a dropdown: its label always on a line of its own, the control below at full width; all alike, short
	# label or long)
	var dropdown := t == "choice" and _is_dropdown(spec)   # (its options read once: they can be a folder listing)
	var wide: bool = spec.get("wide", spec.get("label", "") != "" and (t in ["chips", "note", "custom", "actions", "slider",
		"pick"] or dropdown))
	if t in ["note", "heads", "pair"] or (t in ["actions", "custom", "chips"] and spec.get("label", "") == ""):
		row = VBoxContainer.new()
		wide = true
	elif wide:
		row = VBoxContainer.new()
	else:
		row = BoxContainer.new()   # one line, or two when the label does not fit (_fit)
	row.add_theme_constant_override("separation", 3 if wide else 6)
	row.custom_minimum_size.y = ROW_H
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var label_text: String = spec.get("label", "")
	var refreshers: Array = []
	if label_text != "" and t != "note":
		row.add_child(_label_row(spec, not wide, refreshers))
	var ctl: Control = null
	match t:
		"toggle":
			ctl = _toggle(spec, refreshers)
		"choice":
			ctl = _choice(spec, refreshers, dropdown)
			if spec.has("side"):   # a small button beside the list: [text, fn, tip]
				var h := HBoxContainer.new()
				h.add_theme_constant_override("separation", 4)
				ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				h.add_child(ctl)
				var b := _icon_button(spec["side"][0], spec["side"][2])
				b.pressed.connect(spec["side"][1])
				h.add_child(b)
				ctl = h
		"pick":
			ctl = _pick(spec, refreshers, wide)
		"slider":
			ctl = _slider(spec, refreshers)
		"actions":
			ctl = _actions(spec)
		"text":
			ctl = _text(spec, refreshers)
		"color":
			ctl = _color(spec, refreshers)
			if label_text != "":
				ctl.tooltip_text = ""   # (its label is beside it)
		"colors":
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 3)
			for sub in spec["colors"]:
				var one := _color(sub, refreshers)
				var sv: Callable = sub.get("visible", Callable())
				if sv.is_valid():
					refreshers.append(func(): one.visible = sv.call())
				h.add_child(one)
			ctl = h
		"hsl":
			ctl = _hsl(spec, refreshers)
		"chips":
			ctl = _chips(spec, refreshers)
		"note":
			var l := Label.new()
			l.text = spec.get("text", "")
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.add_theme_color_override("font_color", MenuTheme.MUTED)
			ctl = l
		"custom":
			ctl = spec["build"].call()
			if ctl.has_meta("refresh"):
				refreshers.append(ctl.get_meta("refresh"))
		"pair":
			ctl = _pair(spec, refreshers)
			if label_text != "" and spec.has("restore"):
				var r := _icon_button("↺", "Back to the defaults (both)")
				r.pressed.connect(func():
					spec["restore"].call()
					for f in refreshers:
						f.call())
				row.get_child(0).add_child(r)
		"heads":
			ctl = _heads(spec)
	if ctl != null:
		ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL if wide else Control.SIZE_SHRINK_END
		row.add_child(ctl)
		if not wide and row.get_child_count() == 2:
			row.resized.connect(func(): _fit(row, ctl, t))
	var vis: Callable = spec.get("visible", Callable())
	var en: Callable = spec.get("enabled", Callable())
	row.set_meta("refresh", func():
		if vis.is_valid():
			row.visible = vis.call()
			if not row.visible:
				return
		var on: bool = en.call() if en.is_valid() else true
		_set_enabled(row, on)
		for r in refreshers:
			r.call())
	row.set_meta("spec", spec)
	row.draw.connect(_draw_divider.bind(row))
	row.tree_entered.connect(func():   # (the line comes and goes as rows above it are shown and hidden)
		var p := row.get_parent()
		if p is Container and not p.sort_children.is_connected(row.queue_redraw):
			p.sort_children.connect(row.queue_redraw))
	return row


## A thin line in the gap above a row whose nearest shown row above is another option (none under a card's title).
static func _draw_divider(row: Control) -> void:
	var p := row.get_parent()
	if p == null:
		return
	for i in range(row.get_index() - 1, -1, -1):
		var c := p.get_child(i) as Control
		if c == null or not c.visible:
			continue
		if c.has_meta("spec"):
			var y := -0.5 * float((p as Control).get_theme_constant("separation"))
			row.draw_line(Vector2(0, y), Vector2(row.size.x, y), MenuTheme.LINE, 1.0)
		return


## A one-line row whose label does not fit beside its control: the label on its own line, the control below it at
## full width (a toggle's label wraps instead). Decided by the row's width, which the two lines do not change.
static func _fit(row: BoxContainer, ctl: Control, t: String) -> void:
	var lr: Control = row.get_child(0)
	var l: Label = lr.get_child(0)
	var need := l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		l.get_theme_font_size("font_size")).x
	for c in lr.get_children():
		if c != l:
			need += c.get_combined_minimum_size().x + lr.get_theme_constant("separation")
	need += ctl.get_combined_minimum_size().x + 6
	var two := need > row.size.x
	if t == "toggle":   # the switch stays beside it, the label wraps
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if two else TextServer.AUTOWRAP_OFF
		l.clip_text = not two   # (clipping or "…" would give the wrapped label no height)
		l.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING if two else TextServer.OVERRUN_TRIM_ELLIPSIS
	elif two != row.vertical:
		row.vertical = two
		row.add_theme_constant_override("separation", 3 if two else 6)
		ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL if two else Control.SIZE_SHRINK_END


static func _label_row(spec: Dictionary, expand: bool, refreshers: Array) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if expand:
		h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var l := Label.new()
	l.text = spec.get("label", "")
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL   # clip_text: without expanding it would get no width
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(l)
	if per_character(spec) or spec.get("scope") is Callable:
		var mark := person_mark()
		h.add_child(mark)
		if spec.get("scope") is Callable:   # (comes and goes with the setting)
			refreshers.append(func(): mark.visible = per_character(spec))
	if spec.get("owner", "") != "" and not spec.get("tagless", false):
		h.add_child(marker())   # a dot, so the label keeps its width; the help line names the extension
	for sw in swatches(spec):   # (after the marks, as a colour row's button)
		var b := _color(sw, refreshers)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(b)
	return h


const CHARACTER_TIP := "Saved with this character."


## A row's colour buttons on its label line (spec "swatch": one color spec or an Array of them).
static func swatches(spec: Dictionary) -> Array:
	var s = spec.get("swatch")
	if s == null:
		return []
	return s if s is Array else [s]


## A row whose value each character keeps (spec "scope": "character").
static func per_character(spec: Dictionary) -> bool:
	var s = spec.get("scope", "")
	return (s.call() if s is Callable else s) == "character"


## The per-character mark: a small head and shoulders in the muted colour (drawn: the menu font has no such glyph).
static func person_mark() -> Control:
	var m := Control.new()
	m.custom_minimum_size = Vector2(7, 8)
	m.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	m.mouse_filter = Control.MOUSE_FILTER_PASS
	m.tooltip_text = CHARACTER_TIP
	m.draw.connect(func():
		var c := MenuTheme.MUTED
		m.draw_circle(Vector2(3.5, 2.0), 2.0, c, true, -1.0, true)
		var pts := PackedVector2Array()
		for i in 9:   # the shoulders: the top half of an ellipse, flat at the bottom
			var a := PI + PI * i / 8.0
			pts.append(Vector2(3.5 + 3.5 * cos(a), 8.0 + 3.5 * sin(a)))
		m.draw_colored_polygon(pts, c))
	return m


## An extension's row: a small dot in the tag colour (a group of its own has the full tag on its heading).
static func marker() -> Panel:
	var m := Panel.new()
	m.custom_minimum_size = Vector2(6, 6)
	m.add_theme_stylebox_override("panel", MenuTheme.box(MenuTheme.PLUGIN, Color(0, 0, 0, 0), 3, 0, 0))
	m.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return m


static func tag(text: String) -> Label:
	var t := Label.new()
	t.text = text
	t.add_theme_font_size_override("font_size", MenuTheme.SMALL)
	t.add_theme_color_override("font_color", MenuTheme.PLUGIN_INK)
	t.add_theme_stylebox_override("normal", MenuTheme.box(MenuTheme.PLUGIN, Color(0, 0, 0, 0), 2, 3, 0))
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


static func _set_enabled(node: Node, on: bool) -> void:
	for c in node.get_children():
		if c is BaseButton:
			c.disabled = not on
		elif c is Slider:
			c.editable = on
		elif c is LineEdit:
			c.editable = on
		if c.get_child_count() > 0:
			_set_enabled(c, on)
	if node is Control:
		node.modulate.a = 1.0 if on else 0.55


static func _options(spec: Dictionary) -> Array:
	var o = spec.get("options", [])
	return o.call() if o is Callable else o


# ---------------------------------------------------------------- widgets

static func _toggle(spec: Dictionary, refreshers: Array) -> Control:
	var b := CheckButton.new()
	b.focus_mode = Control.FOCUS_NONE
	b.toggled.connect(func(on: bool): spec["set"].call(on))
	refreshers.append(func(): b.set_pressed_no_signal(bool(spec["get"].call())))
	return b


## A choice shown as a list (else as a row of buttons: a few short options).
static func _is_dropdown(spec: Dictionary) -> bool:
	var opts := _options(spec)
	return spec.get("dropdown", false) or opts.size() > 4 or not opts.all(func(o): return str(o).length() <= 12)


static func _choice(spec: Dictionary, refreshers: Array, dropdown: bool) -> Control:
	if not dropdown:
		var opts := _options(spec)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 1)
		var group := ButtonGroup.new()
		var buttons: Array = []
		for o in opts:
			var b := Button.new()
			b.text = str(o)
			b.toggle_mode = true
			b.button_group = group
			b.focus_mode = Control.FOCUS_NONE
			b.add_theme_font_size_override("font_size", MenuTheme.SMALL + 1)
			b.pressed.connect(func(): spec["set"].call(str(o)))
			h.add_child(b)
			buttons.append(b)
		refreshers.append(func():
			var v := str(spec["get"].call())
			for b in buttons:
				b.set_pressed_no_signal(b.text == v))
		return h
	var ob := _dropdown(CONTROL_W)
	# the list is filled when it opens (options can change: mods loaded, extension moods); until then the button
	# only shows the current value
	ob.button_down.connect(func():
		var v := str(spec["get"].call())
		ob.clear()
		for o in _options(spec):
			ob.add_item(str(o))
			if str(o) == v:
				ob.select(ob.item_count - 1))
	ob.item_selected.connect(func(i: int): spec["set"].call(ob.get_item_text(i)))
	refreshers.append(func():
		var v := str(spec["get"].call())
		if ob.text != v:
			ob.text = v)
	return ob


static func _dropdown(w: float) -> OptionButton:
	var ob := OptionButton.new()
	ob.custom_minimum_size.x = w
	ob.fit_to_longest_item = false
	ob.clip_text = true
	ob.focus_mode = Control.FOCUS_NONE
	var pop := ob.get_popup()
	pop.about_to_popup.connect(func(): _keep_on_screen.call_deferred(pop))
	return ob


## The dock is at the window's edge: a list wider than the room to its right opens shifted left, whole names visible.
static func _keep_on_screen(pop: Window) -> void:
	var room: Vector2 = pop.get_parent().get_viewport().get_visible_rect().size if pop.get_parent() else Vector2()
	if room.x <= 0:
		return
	var p := pop.position
	p.x = clampi(p.x, 0, maxi(0, int(room.x) - pop.size.x))
	p.y = clampi(p.y, 0, maxi(0, int(room.y) - pop.size.y))
	pop.position = p


static func _pick(spec: Dictionary, refreshers: Array, wide: bool) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 1)
	if spec.has("list"):   # its own page (ModPickList): search, folders, Move to; no arrows
		return _pick_list(spec, refreshers, wide, h)
	var ob := _dropdown(CONTROL_W)
	if wide:   # label above: the list takes the row (long mod names)
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ob.resized.connect(_fit_text.bind(ob))
	# options are read only when needed (they can mean a folder listing): when the list opens, and when the
	# index changes
	var names := [[]]
	var shown := [-2]
	var show := func():
		var i: int = spec["index"].call()
		if i == shown[0]:
			return
		shown[0] = i
		if i >= names[0].size():
			names[0] = _options(spec)
		var t := str(names[0][i]) if i >= 0 and i < names[0].size() else ""
		if ob.text != t:
			ob.text = t
			ob.tooltip_text = t   # the whole name if it is still too long
			_fit_text(ob)
	ob.button_down.connect(func():
		names[0] = _options(spec)
		ob.clear()
		for o in names[0]:
			ob.add_item(str(o))
		var i: int = spec["index"].call()
		ob.select(i if i < ob.item_count else -1))
	ob.item_selected.connect(func(i: int): spec["pick"].call(i); shown[0] = -2; show.call())
	h.add_child(ob)
	refreshers.append(show)
	return h


## A pick whose button opens its list page (spec "list" -> a ModPickList config) instead of a dropdown.
static func _pick_list(spec: Dictionary, refreshers: Array, wide: bool, h: HBoxContainer) -> Control:
	var ob := Button.new()
	ob.theme_type_variation = "OptionButton"   # looks like the dropdowns
	ob.custom_minimum_size.x = CONTROL_W
	ob.alignment = HORIZONTAL_ALIGNMENT_LEFT
	ob.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ob.clip_text = true
	ob.focus_mode = Control.FOCUS_NONE
	ob.icon = MenuTheme.get_theme().get_icon("arrow", "OptionButton")
	if wide:
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ob.resized.connect(_fit_text.bind(ob))
	var shown := [-2, ""]
	var show := func():
		var i: int = spec["index"].call()
		if i == shown[0]:
			return
		shown[0] = i
		var names := _options(spec)   # (a costume slot's names: a short list in memory)
		var t := str(names[i]) if i >= 0 and i < names.size() else ""
		if ob.text != t:
			ob.text = t
			ob.tooltip_text = t + "
Click for the list: search, folders, and right-click a mod or a folder to move it."
			_fit_text(ob)
	ob.pressed.connect(func(): ModPickList.open(spec["list"].call()))
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(ob)
	refreshers.append(show)
	return h


## Long names (mods: a set's name, the piece and its variant) wrap onto a second line in the list button instead of
## being cut; shorter ones stay on one line.
static func _fit_text(ob: Button) -> void:
	if ob.size.x <= 0:
		return   # fitted once it has its size (resized)
	var font := ob.get_theme_font("font")
	var arrow: Texture2D = ob.get_theme_icon("arrow")
	var room := ob.size.x - (arrow.get_width() if arrow else 16) - 16.0   # the arrow and the margins
	var wrap: bool = font.get_string_size(ob.text, HORIZONTAL_ALIGNMENT_LEFT, -1, ob.get_theme_font_size("font_size")).x > room
	var mode := TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	if ob.autowrap_mode != mode:
		ob.autowrap_mode = mode
		ob.clip_text = not wrap


static func _icon_button(text: String, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(16, 16)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", MenuTheme.box(MenuTheme.FIELD, MenuTheme.LINE, 4, 3, 0))
	MenuTheme.pad_states(b, 3, 0)
	return b


static func _slider(spec: Dictionary, refreshers: Array) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	var s := HSlider.new()
	s.min_value = spec.get("min", 0.0)
	s.max_value = spec.get("max", 1.0)
	s.step = spec.get("step", 0.0)
	s.custom_minimum_size = Vector2(64, 14)   # (room for the label and the back-to-the-default button)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL   # the whole width when the row has two lines
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_NONE
	var val := Label.new()
	val.custom_minimum_size.x = 24
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val.add_theme_font_size_override("font_size", MenuTheme.SMALL)
	val.add_theme_color_override("font_color", MenuTheme.MUTED)
	var fmt: Callable = spec.get("format", func(v):
		var span: float = s.max_value - s.min_value
		return "%d%%" % roundi((v - s.min_value) / span * 100.0) if span > 0 else str(v))
	var dragging := [false]
	s.drag_started.connect(func(): dragging[0] = true)
	s.drag_ended.connect(func(_changed):
		dragging[0] = false
		if spec.has("release"):
			spec["release"].call())
	s.value_changed.connect(func(v: float):
		spec["set"].call(v)
		val.text = fmt.call(v)
		if not dragging[0] and spec.has("release"):
			spec["release"].call())
	h.add_child(s)
	h.add_child(val)
	if spec.has("reset"):
		var r := _icon_button("↺", "Back to the default")
		r.pressed.connect(func(): spec["reset"].call(); s.set_value_no_signal(spec["get"].call()); val.text = fmt.call(s.value))
		h.add_child(r)
	refreshers.append(func():
		if dragging[0]:
			return
		s.set_value_no_signal(float(spec["get"].call()))
		val.text = fmt.call(s.value))
	return h


## A pair row's controls: one per column, each half the row. A cell's tooltip names its column; pointing at it shows
## its own description in the help line.
static func _pair(spec: Dictionary, refreshers: Array) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var heads: Array = spec.get("heads", [])
	var cells: Array = spec["cells"]
	for i in cells.size():
		var sub: Dictionary = cells[i].duplicate()
		sub.erase("reset")   # (one button on the label line for both)
		var c: Control
		match str(sub.get("type", "")):
			"slider":
				c = _slider(sub, refreshers)
			"toggle":
				c = _toggle(sub, refreshers)
			"choice":
				c = _choice(sub, refreshers, _is_dropdown(sub))
			_:
				c = Control.new()
		var cell := HBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.size_flags_stretch_ratio = 1.0
		cell.custom_minimum_size.x = 40
		cell.mouse_filter = Control.MOUSE_FILTER_PASS
		var head: String = str(heads[i]) if i < heads.size() else ""
		if head != "":
			sub["label"] = "%s, %s" % [spec.get("label", ""), head.to_lower()]
		cell.set_meta("help", sub)   # (the help line describes the cell, not the row)
		if c is OptionButton:
			c.custom_minimum_size.x = 0
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL if sub.get("type") != "toggle" else Control.SIZE_SHRINK_BEGIN
		cell.add_child(c)
		h.add_child(cell)
	return h


## Whether a spec is a column-name line (not counted as a setting).
static func is_heads(spec: Dictionary) -> bool:
	return spec.get("type", "") == "heads"


## The column names over pair rows, each over its column.
static func _heads(spec: Dictionary) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for t in spec.get("heads", []):
		var l := Label.new()
		l.text = str(t)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.add_theme_font_size_override("font_size", MenuTheme.HEADING)
		l.add_theme_color_override("font_color", MenuTheme.MUTED)
		h.add_child(l)
	return h


static func _actions(spec: Dictionary) -> Control:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 4)
	f.add_theme_constant_override("v_separation", 4)
	for a in spec.get("buttons", []):
		var b := Button.new()
		b.text = a[0]
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(a[1])
		if a.size() > 2:
			b.tooltip_text = a[2]
		f.add_child(b)
	return f


static func _text(spec: Dictionary, refreshers: Array) -> Control:
	var e := LineEdit.new()
	e.custom_minimum_size.x = CONTROL_W
	e.placeholder_text = spec.get("placeholder", "")
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.focus_entered.connect(func(): g.inTextField = true)
	var live: bool = spec.get("live", false)
	var commit := func():
		if not live:   # a live field has already sent it
			spec["set"].call(e.text)
	e.focus_exited.connect(func(): g.inTextField = false; commit.call())
	e.text_submitted.connect(func(_t): commit.call(); e.release_focus())
	if live:
		e.text_changed.connect(func(t): spec["set"].call(t))
	# a live field already holds the value, so one that differs was set elsewhere (Generate): shown even while typing,
	# or losing focus would write the old text back
	refreshers.append(func():
		var v := str(spec["get"].call())
		if (live or not e.has_focus()) and e.text != v:
			e.text = v)
	return e


static func _color(spec: Dictionary, refreshers: Array) -> Control:
	var b := Button.new()
	b.custom_minimum_size = Vector2(30, 16)
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = spec.get("label", "")
	if spec.has("label_fn"):   # a swatch whose colour is chosen when shown (MenuSchema._guests)
		refreshers.append(func(): b.tooltip_text = spec["label_fn"].call())
	var sw := ColorRect.new()
	sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sw.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sw.offset_left = 3
	sw.offset_top = 3
	sw.offset_right = -3
	sw.offset_bottom = -3
	b.add_child(sw)
	var to_color := func(c) -> Color:
		return Color(c.r / 255.0, c.g / 255.0, c.b / 255.0, float(c.a)) if c != null else Color(0, 0, 0, 0)
	b.pressed.connect(func():
		var pop := PopupPanel.new()
		var cp := ColorPicker.new()
		var a = spec.get("alpha", true)
		cp.edit_alpha = a.call() if a is Callable else a
		cp.color_modes_visible = false
		cp.edit_intensity = false   # (an HDR brightness slider: game colours are plain RGB)
		# the classic picker's presets and eyedropper: swatches the player adds ("+"), the recent colours, and a
		# colour picked from the screen; the hex field copies and pastes
		cp.presets_visible = true
		cp.can_add_swatches = true
		cp.sampler_visible = true
		_load_swatches(cp)
		cp.preset_added.connect(func(_c): _save_swatches(cp))
		cp.preset_removed.connect(func(_c): _save_swatches(cp))
		cp.color = to_color.call(spec["get"].call())
		var start := cp.color
		cp.color_changed.connect(func(c: Color):
			spec["set"].call({"r": roundi(c.r * 255), "g": roundi(c.g * 255), "b": roundi(c.b * 255), "a": snappedf(c.a, 0.001)})
			sw.color = c)
		pop.add_child(cp)
		pop.popup_hide.connect(func():
			SDTMenu.open_popups -= 1
			if cp.color != start:   # (a bare ColorPicker does not add its colour to the recent ones itself)
				cp.add_recent_preset(cp.color)
			_save_swatches(cp)
			if spec.has("release"):
				spec["release"].call()
			pop.queue_free())
		b.add_child(pop)
		SDTMenu.open_popups += 1
		pop.popup(Rect2i(_popup_pos(b, Vector2(230, 420)), Vector2i(0, 0)))
		pop.position = _popup_pos(b, Vector2(pop.size)))   # (again with its real size: beside the dock)
	refreshers.append(func(): sw.color = to_color.call(spec["get"].call()))
	if not spec.has("reset"):
		return b
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	h.add_child(b)
	var r := _icon_button("↺", "Back to the default")
	r.pressed.connect(func():
		spec["reset"].call()
		sw.color = to_color.call(spec["get"].call())
		if spec.has("release"):
			spec["release"].call())
	h.add_child(r)
	return h


const SWATCH_CFG := "menu_colours"
static var _swatches_loaded := false


## The saved swatches and recent colours, into the colour pickers' shared lists (once: Godot keeps them for every
## picker while the game runs).
static func _load_swatches(cp: ColorPicker) -> void:
	if _swatches_loaded:
		return
	_swatches_loaded = true
	for h in PortSettings.get_value(SWATCH_CFG, "swatches", []):
		cp.add_preset(Color.html(str(h)))
	var recent: Array = PortSettings.get_value(SWATCH_CFG, "recent", [])
	for i in range(recent.size() - 1, -1, -1):   # (each one goes to the front)
		cp.add_recent_preset(Color.html(str(recent[i])))


static func _save_swatches(cp: ColorPicker) -> void:
	var to_html := func(c: Color) -> String: return c.to_html(true)
	PortSettings.set_value(SWATCH_CFG, "swatches", Array(cp.get_presets()).map(to_html))
	PortSettings.set_value(SWATCH_CFG, "recent", Array(cp.get_recent_presets()).map(to_html))


## Where a popup of `size` opens for a button: beside the menu dock that holds it (over the scene, not the rows),
## level with the button.
static func _popup_pos(anchor: Control, size: Vector2) -> Vector2i:
	var r := anchor.get_global_rect()
	var vp := anchor.get_viewport_rect().size
	var side := r
	var m := SDTMenu.instance
	if m != null and m._dock != null and m._dock.is_ancestor_of(anchor):
		side = m._dock.get_global_rect()
	var p := Vector2(side.position.x - size.x - 8, r.position.y - 40)
	if p.x < 4:
		p.x = side.end.x + 8
	p.y = clampf(p.y, 4, vp.y - size.y - 4)
	return Vector2i(p)


const HSL_ROWS := [["Hue", "h", -180.0, 180.0], ["Saturation", "s", 0.0, 4.0], ["Lightness", "l", 0.0, 4.0],
	["Contrast", "c", 0.0, 4.0]]


static func _hsl(spec: Dictionary, refreshers: Array) -> Control:
	var b := Button.new()
	b.text = "Adjust…"
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func():
		var pop := PopupPanel.new()
		var v := VBoxContainer.new()
		v.custom_minimum_size.x = 200
		var cur: Dictionary = spec["get"].call().duplicate()
		var sliders := {}
		for r in HSL_ROWS:
			var h := HBoxContainer.new()
			var l := Label.new()
			l.text = r[0]
			l.custom_minimum_size.x = 62
			var s := HSlider.new()
			s.min_value = r[2]
			s.max_value = r[3]
			s.step = 0.0
			s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			s.value = float(cur.get(r[1], 0.0))
			var key: String = r[1]
			s.value_changed.connect(func(x: float):
				cur[key] = x
				spec["set"].call(cur.duplicate()))
			s.drag_ended.connect(func(_c): if spec.has("release"): spec["release"].call())
			sliders[key] = s
			h.add_child(l)
			h.add_child(s)
			v.add_child(h)
		if spec.has("remove"):
			var rm := Button.new()
			rm.text = "Remove tint"
			rm.pressed.connect(func():
				spec["remove"].call()
				var now: Dictionary = spec["get"].call()
				for k in sliders:
					sliders[k].set_value_no_signal(float(now.get(k, 0.0)))
				cur = now.duplicate())
			v.add_child(rm)
		pop.add_child(v)
		pop.popup_hide.connect(func(): SDTMenu.open_popups -= 1; pop.queue_free())
		b.add_child(pop)
		SDTMenu.open_popups += 1
		pop.popup(Rect2i(_popup_pos(b, Vector2(216, 110)), Vector2i(0, 0))))
	return b


static func _chips(spec: Dictionary, refreshers: Array) -> Control:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 3)
	f.add_theme_constant_override("v_separation", 3)
	var built := [[]]
	var rebuild := func():
		for c in f.get_children():
			c.queue_free()
		var opts := _options(spec)
		built[0] = opts
		var marked: Callable = spec.get("marked", Callable())
		for o in opts:
			var b := Button.new()
			b.text = str(o)
			b.toggle_mode = true
			b.focus_mode = Control.FOCUS_NONE
			b.add_theme_font_size_override("font_size", MenuTheme.SMALL + 1)
			if marked.is_valid() and marked.call(o):
				b.add_theme_stylebox_override("normal", MenuTheme.box(MenuTheme.FIELD, MenuTheme.PLUGIN.darkened(0.35), 8, 6, 1))
			else:
				b.add_theme_stylebox_override("normal", MenuTheme.box(MenuTheme.FIELD, MenuTheme.LINE, 8, 6, 1))
			b.add_theme_stylebox_override("pressed", MenuTheme.box(MenuTheme.ACCENT, MenuTheme.ACCENT, 8, 6, 1))
			b.add_theme_stylebox_override("hover", MenuTheme.box(MenuTheme.FIELD, MenuTheme.ACCENT, 8, 6, 1))
			b.pressed.connect(func(): spec["set"].call(str(o)))
			f.add_child(b)
	rebuild.call()
	refreshers.append(func():
		if _options(spec) != built[0]:
			rebuild.call()
		var v := str(spec["get"].call())
		for b in f.get_children():
			if b is Button and not b.is_queued_for_deletion():
				b.set_pressed_no_signal(b.text == v))
	return f
