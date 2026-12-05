class_name MenuOptOuts
extends RefCounted
## Port addition (not in the original game): one table (Mods › New characters and codes) for the switches many
## extensions repeat: whether a feature starts on for new characters, and whether its state is saved in the
## character code. An extension declares them with setting(key, bool, {"optout": "new" | "code", "part": "eye roll"})
## ("part": which of its features, when it has several); they are left off its settings page and its menu rows.

const HELP := "New: the feature starts on for characters that do not say otherwise. Code: the character code (and the stored character) keeps whether it is on."


## The opt-out settings of extensions that are on: [[extension, part, new key or "", code key or ""], ...].
static func rows() -> Array:
	var out: Array = []
	for ext in Extensions.all:
		if not Extensions.is_on(ext.id):
			continue
		var by_part := {}   # part -> [new key, code key]
		var order: Array = []
		for s in ext.settings():
			var kind: String = s.get("optout", "")
			if kind == "" or not s["default"] is bool:
				continue
			var part: String = s.get("part", "")
			if not by_part.has(part):
				by_part[part] = ["", ""]
				order.append(part)
			by_part[part][0 if kind == "new" else 1] = s["key"]
		for part in order:
			out.append([ext, part, by_part[part][0], by_part[part][1]])
	return out


## Whether a setting belongs in this table (not on the extension's own page).
static func is_opt_out(s: Dictionary) -> bool:
	return s.get("optout", "") != ""


## The toggle specs of the table, for tests (MenuSchema-style specs on the extensions' settings).
static func specs() -> Array:
	var out: Array = []
	for r in rows():
		for key in [r[2], r[3]]:
			if key != "":
				out.append(MenuSchema.setting_control(r[0], key, {"owner": r[0].id}))
	return out


## The table: a row per extension (and part), a switch for New and one for Code where it has them.
static func build() -> Control:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 4)
	var refreshers: Array = []
	for t in ["", "New", "Code"]:
		var h := Label.new()
		h.text = t
		h.add_theme_font_size_override("font_size", MenuTheme.HEADING)
		h.add_theme_color_override("font_color", MenuTheme.MUTED)
		h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		grid.add_child(h)
	for r in rows():
		var ext: SDTExtension = r[0]
		var l := Label.new()
		var title: String = ext.title if ext.title != "" else ext.id
		l.text = title + (": " + r[1] if r[1] != "" else "")
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		l.tooltip_text = title + (" (" + r[1] + ")" if r[1] != "" else "")
		grid.add_child(l)
		for key in [r[2], r[3]]:
			if key == "":
				grid.add_child(Control.new())
				continue
			var spec := MenuSchema.setting_control(ext, key)
			var sw := MenuWidgets._toggle(spec, refreshers)
			sw.tooltip_text = spec.get("label", "")
			sw.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			grid.add_child(sw)
	if grid.get_child_count() == 3:
		var none := Label.new()
		none.text = "No extension that is on has these switches."
		none.add_theme_color_override("font_color", MenuTheme.MUTED)
		return none
	grid.set_meta("refresh", func():
		for f in refreshers:
			f.call())
	return grid
