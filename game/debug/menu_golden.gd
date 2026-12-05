extends RefCounted
## Safety net for reworking the new menu and removing the classic one (notes kept by the developers): text dumps of
## what every menu row shows and does, compared with tests/golden/ by tools/regress.sh. Run with main.gd --driver,
## --out=<folder> and --menu-golden=main|restart:
##   main     menugold_rows.txt   every row of every page (and extension settings page): key, type, visible, value,
##                                options, for the starting character
##            menugold_chars.txt  every row's value for each built-in character and each code in tests/menu/codes.txt
##                                (one line per row, one column per character), plus each character's code
##            menugold_probe.txt  per row that can be set: a different value is set (and released), then what changed:
##                                the save data (which keys: lastCharData = saved with the character), the character
##                                code fields, extensions.cfg, port.cfg, other rows; then the old value is set back and
##                                anything that did not come back is listed
##            menugold_codes.txt  each code of tests/menu/codes.txt loaded (Code field + Load), then the generated
##                                code; loaded again: whether it stays the same
##            then sets every probed row to its probe value, saves, writes the row values into the save folder
##            (menugold_before.txt) and quits: the "restart" run starts from that save
##   restart  menugold_restart.txt the rows whose value after a restart differs from before it
## Row keys are "<page id>/<group>/<label>" ("#2" for a second row with the same label); rows of extension settings
## pages are under "ext:<id>". Pages for tools (the position editor, the mod list page, the developer panel) are
## left out.

const SKIP_SECTIONS := ["positions_edit", "modlist", "dev_tools"]
## Rows not probed: they change the window, open tools or switch the whole character (the chars table covers that).
const NO_PROBE := ["her/Character/Character", "settings/Window/Window size", "settings/Window/Fullscreen",
	"settings/Menu/Developer mode", "settings/Menu/Menu side", "settings/Graphics/Render scale", "settings/Graphics/MSAA",
	"settings/Graphics/FPS limit", "characters/Character code/Code"]
const CODES_FILE := "res://../tests/menu/codes.txt"

var _mode := "main"
var _out := ""
var _started := false
var menu: SDTMenu


func step(_frame: int) -> void:
	if _started or not Extensions.started:
		return
	_started = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--menu-golden="):
			_mode = a.substr(14)
		elif a.begins_with("--out="):
			_out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _run() -> void:
	Flash.stage.getChildAt(0).playClicked()
	await _frames(20)
	menu = SDTMenu.instance
	g.gamePaused = true
	g.autoModeOn = false
	if _mode == "restart":
		_write("menugold_restart.txt", _restart_diff())
	else:
		_write("menugold_rows.txt", _rows_table())
		_write("menugold_chars.txt", await _chars_table())
		await _pick_character(0)
		_write("menugold_probe.txt", await _probe_all())
		_write("menugold_codes.txt", await _codes())
		await _pick_character(0)
		await _restart_setup()
	print("MENU GOLDEN done (%s)" % _mode)
	Flash.get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await Flash.get_tree().process_frame


func _write(name: String, lines: PackedStringArray) -> void:
	var f := FileAccess.open(_out.path_join(name), FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	print("MENU GOLDEN wrote %s (%d lines)" % [name, lines.size()])


# ---------------------------------------------------------------- rows

## [key, spec] of every row the menu has (merged groups, as the menu shows them), in page order. Colour rows with
## several swatches give one row per swatch.
func _all_rows() -> Array:
	var out: Array = []
	var pages: Array = menu.sections.filter(func(s): return not s["id"] in SKIP_SECTIONS)
	pages += MenuSchema.extension_pages()
	for s in pages:
		var seen := {}
		for grp in menu._groups_of(s):
			for c in grp["controls"]:
				var base := "%s/%s/%s" % [s["id"], grp["title"], str(c.get("label", c.get("text", "")))]
				var key := base
				seen[base] = seen.get(base, 0) + 1
				if seen[base] > 1:
					key = "%s#%d" % [base, seen[base]]
				if c.get("type") == "colors":
					for sub in c.get("colors", []):
						out.append([key + "/" + str(sub.get("label", "")), sub])
				else:
					out.append([key, c])
					for sub in MenuWidgets.swatches(c):   # a colour on the row's label line
						out.append([key + "/" + str(sub.get("label", "")), sub])
					var cells = c.get("cells")   # a pair row's two settings, by column
					if cells is Array:
						for j in cells.size():
							out.append([key + "/" + str(c["heads"][j]), cells[j]])
					var subs = c.get("specs")   # a custom control's own rows (MenuOptOuts)
					if subs is Callable:
						for sub in subs.call():
							out.append([key + "/" + str(sub.get("owner", "")) + "/" + str(sub.get("label", "")), sub])
	return out


func _rows_table() -> PackedStringArray:
	var lines: PackedStringArray = []
	for r in _all_rows():
		var spec: Dictionary = r[1]
		var t: String = spec.get("type", "note")
		var line := "%s [%s]%s = %s" % [r[0], t, "" if _visible(spec) else " hidden", _value(spec)]
		var opts := _options(spec)
		if not opts.is_empty():
			line += "  of " + _short(", ".join(opts), 300)
		if spec.has("owner"):
			line += "  <%s>" % spec["owner"]
		if MenuWidgets.per_character(spec):
			line += "  @character"
		lines.append(line)
	return lines


func _visible(spec: Dictionary) -> bool:
	var v = spec.get("visible")
	return not (v is Callable) or bool(v.call())


func _options(spec: Dictionary) -> PackedStringArray:
	var o = spec.get("options")
	if o is Callable:
		o = o.call()
	var out: PackedStringArray = []
	if o is Array:
		for x in o:
			out.append(str(x))
	return out


## A row's value as text ("-" for rows without one).
func _value(spec: Dictionary) -> String:
	match spec.get("type", "note"):
		"toggle", "slider", "choice", "chips", "text", "hsl", "color":
			var gf = spec.get("get")
			return _fmt(gf.call()) if gf is Callable else "-"
		"pick":
			var i: int = spec["index"].call()
			var opts := _options(spec)
			return "%d %s" % [i, opts[i] if i >= 0 and i < opts.size() else "?"]
	return "-"


func _fmt(v) -> String:
	if v is bool:
		return "on" if v else "off"
	if v is float:   # whole numbers as integers: some rows give 137, others 137.0 for the same value
		return str(int(v)) if v == roundf(v) and absf(v) < 1e15 else str(snappedf(v, 0.0001))
	if v is Color:
		return v.to_html()
	if v is Object and "r" in v and "g" in v and "b" in v:   # AlphaRGBObject
		return _fmt(_rgb(v))
	if v is Dictionary:
		var keys: Array = v.keys()
		keys.sort()
		return "{" + ", ".join(keys.map(func(k): return "%s=%s" % [k, _fmt(v[k])])) + "}"
	if v is Array:
		return "[" + ", ".join(v.map(func(x): return _fmt(x))) + "]"
	return str(v)


## A colour as the colour rows set it: {r, g, b, a} (from an AlphaRGBObject, a dictionary or nothing).
func _rgb(v) -> Dictionary:
	if v == null:
		return {"r": 0, "g": 0, "b": 0, "a": 1.0}
	if v is Dictionary:
		return {"r": int(v.get("r", 0)), "g": int(v.get("g", 0)), "b": int(v.get("b", 0)), "a": float(v.get("a", 1.0))}
	return {"r": int(v.r), "g": int(v.g), "b": int(v.b), "a": float(v.a)}


func _short(s: String, n: int) -> String:
	return s if s.length() <= n else s.substr(0, n) + "…(%d)" % s.length()


## Every row's value (visible or not) by key.
func _snapshot() -> Dictionary:
	var d := {}
	for r in _all_rows():
		d[r[0]] = ("" if _visible(r[1]) else "(hidden) ") + _value(r[1])
	return d


# ---------------------------------------------------------------- characters

func _char_spec() -> Dictionary:
	for grp in menu._groups_of(menu._find_section("her")):
		for c in grp["controls"]:
			if c.get("label") == "Character":
				return c
	return {}


func _pick_character(i: int) -> void:
	_char_spec()["pick"].call(i)
	await _frames(3)


func _load_code(code: String) -> void:
	CharacterCode.codeText = code
	CharacterCode.applyText()
	await _frames(3)


func _fixture_codes() -> Array:
	var out: Array = []   # [name, code]
	var f := FileAccess.open(ProjectSettings.globalize_path(CODES_FILE), FileAccess.READ)
	if f == null:
		push_error("menu golden: no %s" % CODES_FILE)
		return out
	var name := ""
	for line in f.get_as_text().split("\n"):
		line = line.strip_edges()
		if line.begins_with("# "):
			name = line.substr(2)
		elif line != "" and not line.begins_with("#"):
			out.append([name, line])
	return out


func _chars_table() -> PackedStringArray:
	var cols: Array = []   # [name, snapshot, code]
	var names: Array = _char_spec()["options"].call()
	for i in names.size():
		await _pick_character(i)
		cols.append([names[i], _snapshot(), CharacterCode.make()])
	for fx in _fixture_codes():
		await _pick_character(0)
		await _load_code(fx[1])
		cols.append(["code: " + fx[0], _snapshot(), CharacterCode.make()])
	var lines: PackedStringArray = ["characters: " + " | ".join(cols.map(func(c): return c[0]))]
	for key in cols[0][1]:
		lines.append("%s = %s" % [key, " | ".join(cols.map(func(c): return c[1].get(key, "(none)")))])
	for c in cols:
		lines.append("code %s = %s" % [c[0], c[2]])
	return lines


# ---------------------------------------------------------------- probe

## Rows that can be set, with the value the probe gives them: [key, spec, value]. Null value: not probed.
func _probe_rows() -> Array:
	var out: Array = []
	for r in _all_rows():
		if r[0] in NO_PROBE:
			continue
		var v = _probe_value(r[1])
		if v != null:
			out.append([r[0], r[1], v])
	return out


func _probe_value(spec: Dictionary):
	match spec.get("type", "note"):
		"toggle":
			return not bool(spec["get"].call())
		"slider":
			var lo: float = spec.get("min", 0.0)
			var hi: float = spec.get("max", 1.0)
			var cur: float = spec["get"].call()
			var v := cur + 0.25 * (hi - lo) if cur < (lo + hi) / 2.0 else cur - 0.25 * (hi - lo)
			var st: float = spec.get("step", 0.0)
			return snappedf(v, st) if st > 0.0 else v
		"choice", "chips":
			var opts := _options(spec)
			if opts.size() < 2:
				return null
			return opts[(opts.find(str(spec["get"].call())) + 1) % opts.size()]
		"pick":
			var n := _options(spec).size()
			if n < 2:
				return null
			return (int(spec["index"].call()) + 1) % n
		"color":
			var c := _rgb(spec["get"].call())
			c["r"] = (int(c["r"]) + 64) % 256
			return c
		"hsl":
			var h: Dictionary = spec["get"].call().duplicate()
			for k in h:
				if h[k] is float or h[k] is int:
					h[k] = float(h[k]) + 0.2 if float(h[k]) < 0.5 else float(h[k]) - 0.2
					break
			return h
		"text":
			return "Probe"
	return null


func _apply(spec: Dictionary, v) -> void:
	if spec.get("type") == "pick":
		spec["pick"].call(v)
	else:
		spec["set"].call(v)
	var rel = spec.get("release")
	if rel is Callable and rel.is_valid():
		rel.call()


## What the game keeps: the save data, the character code, extensions.cfg, port.cfg.
func _state() -> Dictionary:
	var save := {}
	for k in g.saveData.sdtSave.data:
		if k != "lastCharData":
			save[k] = _fmt(g.saveData.sdtSave.data[k])
	save["lastCharData"] = str(g.saveData.sdtSave.data.get("lastCharData", ""))
	return {"save": save, "code": _fields(CharacterCode.make()), "ext": _cfg(Extensions._config),
		"port": _cfg(PortSettings._cfg)}


func _cfg(c: ConfigFile) -> Dictionary:
	var d := {}
	if c != null:
		for s in c.get_sections():
			for k in c.get_section_keys(s):
				d["%s.%s" % [s, k]] = _fmt(c.get_value(s, k))
	return d


## A character code as {field: value} (a field's name is the text before its first ':').
func _fields(code: String) -> Dictionary:
	var d := {}
	for p in code.split(";"):
		var i := p.find(":")
		var k := p if i < 0 else p.substr(0, i)
		d[k] = "" if i < 0 else p.substr(i + 1)
	return d


func _diff(a: Dictionary, b: Dictionary, show_values := true) -> PackedStringArray:
	var out: PackedStringArray = []
	var keys: Array = a.keys()
	for k in b:
		if not a.has(k):
			keys.append(k)
	for k in keys:
		var x = a.get(k, "(none)")
		var y = b.get(k, "(none)")
		if x != y:
			out.append("%s: %s -> %s" % [k, _short(str(x), 60), _short(str(y), 60)] if show_values else str(k))
	return out


func _state_diff(a: Dictionary, b: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = []
	var save_keys := _diff(a["save"], b["save"], false)
	if not save_keys.is_empty():
		out.append("save " + ", ".join(save_keys))
	for part in ["code", "ext", "port"]:
		var d := _diff(a[part], b[part])
		if not d.is_empty():
			out.append(part + " " + "; ".join(d))
	return out


func _probe_all() -> PackedStringArray:
	var lines: PackedStringArray = []
	for pr in _probe_rows():
		var spec: Dictionary = pr[1]
		var before_rows := _snapshot()
		var before := _state()
		var old = spec["index"].call() if spec.get("type") == "pick" else spec["get"].call()
		if spec.get("type") == "color":
			old = _rgb(old)
		elif old is Dictionary:
			old = old.duplicate()
		_apply(spec, pr[2])
		await _frames(2)
		var after := _state()
		var after_rows := _snapshot()
		lines.append("%s := %s (was %s)" % [pr[0], _fmt(pr[2]), _fmt(old)])
		lines.append("  now " + after_rows.get(pr[0], "?"))
		for d in _state_diff(before, after):
			lines.append("  " + d)
		var others := _diff(before_rows, after_rows)
		others = PackedStringArray(Array(others).filter(func(s: String): return not s.begins_with(pr[0] + ":")))
		if not others.is_empty():
			lines.append("  rows " + "; ".join(others))
		_apply(spec, old)
		await _frames(2)
		var back := _state_diff(before, _state())
		var back_rows := _diff(before_rows, _snapshot())
		if not back.is_empty() or not back_rows.is_empty():
			lines.append("  NOT BACK " + "; ".join(back + back_rows))
	return lines


# ---------------------------------------------------------------- codes

func _codes() -> PackedStringArray:
	var lines: PackedStringArray = []
	for fx in _fixture_codes():
		await _pick_character(0)
		await _load_code(fx[1])
		var once: String = CharacterCode.make()
		await _load_code(once)
		var twice: String = CharacterCode.make()
		lines.append("%s => %s" % [fx[0], once])
		if twice != once:
			lines.append("  NOT STABLE: " + "; ".join(_diff(_fields(once), _fields(twice))))
	return lines


# ---------------------------------------------------------------- restart

func _restart_setup() -> void:
	for pr in _probe_rows():
		if OS.get_environment("MG_TRACE") != "":
			print("MG apply ", pr[0])
		_apply(pr[1], pr[2])
	await _frames(5)
	g.saveData.storeCurrentData()
	FlashSharedObject.flush_all()
	var lines: PackedStringArray = ["#saved code\t" + str(g.saveData.sdtSave.data.get("lastCharData", "")),
		"#live code\t" + CharacterCode.make()]
	var snap := _snapshot()
	for k in snap:
		lines.append("%s\t%s" % [k, snap[k]])
	var f := FileAccess.open(FlashSharedObject.save_dir.path_join("menugold_before.txt"), FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()


func _restart_diff() -> PackedStringArray:
	var before := {}
	var f := FileAccess.open(FlashSharedObject.save_dir.path_join("menugold_before.txt"), FileAccess.READ)
	if f == null:
		push_error("menu golden: no menugold_before.txt in the save folder (run --menu-golden=main first)")
		return PackedStringArray(["no before file"])
	for line in f.get_as_text().split("\n"):
		var t := line.split("\t")
		if t.size() == 2:
			before[t[0]] = t[1]
	var lines: PackedStringArray = []
	var saved: String = before.get("#saved code", "")
	var live: String = before.get("#live code", "")
	before.erase("#saved code")
	before.erase("#live code")
	if saved != live:
		lines.append("saved code differs from the live one before the restart: " + "; ".join(_diff(_fields(live), _fields(saved))))
	lines.append("code fields that differ after a restart (before -> after):")
	lines.append_array(_diff(_fields(live), _fields(CharacterCode.make())))
	lines.append("rows that differ after a restart (before -> after):")
	lines.append_array(_diff(before, _snapshot()))
	return lines
