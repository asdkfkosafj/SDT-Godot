class_name ModPickList
extends RefCounted
## Port addition (not in the original game): the new menu's page for a picker with mods (a clothes slot, the
## hairstyle) or an on / off mod list (Body mods, Body pieces). The picker's list button opens it (MenuWidgets._pick,
## spec key "list"). Built-in items first, then the mods grouped by their folder in Mods/, sorted by name
## (ModCatalog keeps the lists in that order). A search field shows only the rows that match (a folder's name matches
## all its mods). Click a row to put it on; right-click a mod (or the Menu key) for its menu: put on / take off,
## "Move to" another list, and "Back to automatic" for a moved one (ModCatalog.move). After a move, Undo.
##
## One page for all of them ("modlist", hidden, MenuSchema.mod_list_page): open() sets what it shows and the page to
## go back to.
##
## cfg keys: title, parent (section id for Back), entries() -> Array of catalog entries, and either
##   builtins() -> Array of names, index() -> int (built-ins first, then entries), pick(i)   (one choice)
##   or toggle(on, entry)                                                                (several can be on)

const SECTION := "modlist"
const HELP := "Right-click a mod: Move to
Built-in items cannot move"   # the menu's help line on this page
const ROW_H := 16

static var _folded: Dictionary = {}    # "<title>|<folder>" -> true: a folder the player closed (this session)
static var _icons: Array = []          # [current, none, on, off]
static var _filtering := false         # a search opens folders: not the player closing or opening them


## Shows the page for one picker or list.
static func open(c: Dictionary) -> void:
	var menu: SDTMenu = SDTMenu.instance
	if menu == null:
		return
	menu.set_meta("mod_list", c)   # (on the menu node, not a static var: its functions must go before the scripts)
	var s: Dictionary = menu._find_section(SECTION)
	s["name"] = c.get("title", "Mods")
	s["parent"] = c.get("parent", "clothes")
	menu.show_section(SECTION)


## The page's one control: search field, undo line, the list.
static func build() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	var search := LineEdit.new()
	search.placeholder_text = "Search by name or folder"
	search.clear_button_enabled = true
	search.add_theme_icon_override("clear", _icon_set()[6])
	search.focus_entered.connect(func(): g.inTextField = true)
	search.focus_exited.connect(func(): g.inTextField = false)
	v.add_child(search)
	var undo := HBoxContainer.new()
	undo.visible = false
	var ul := Label.new()
	ul.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ul.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ul.add_theme_color_override("font_color", MenuTheme.MUTED)
	ul.add_theme_font_size_override("font_size", MenuTheme.SMALL + 1)
	var ub := Button.new()
	ub.text = "Undo"
	ub.focus_mode = Control.FOCUS_NONE
	undo.add_child(ul)
	undo.add_child(ub)
	v.add_child(undo)
	var tree := Tree.new()
	tree.hide_root = true
	tree.columns = 2
	tree.set_column_expand(1, false)
	tree.set_column_custom_minimum_width(1, 46)   # a folder's count, a moved mod's tag
	tree.select_mode = Tree.SELECT_ROW
	tree.allow_rmb_select = true
	tree.scroll_horizontal_enabled = false
	tree.focus_mode = Control.FOCUS_ALL
	tree.custom_minimum_size.y = 200
	_style(tree)
	v.add_child(tree)
	var st := {"sig": "", "shown": -2, "query": "", "undo": [], "undo_serial": 0}
	v.set_meta("state", st)
	search.text_changed.connect(func(t: String):
		st["query"] = t.strip_edges().to_lower()
		_filter(tree, st["query"]))
	tree.item_collapsed.connect(func(it: TreeItem):   # (also when a search opens a folder)
		var md = it.get_metadata(0)
		if not md is Dictionary or not md.has("folder"):
			return
		_folder_text(it)
		if _filtering:
			return
		var k: String = _cfg().get("title", "") + "|" + str(md["folder"])
		if it.collapsed:
			_folded[k] = true
		else:
			_folded.erase(k))
	tree.item_mouse_selected.connect(func(_pos: Vector2, button: int):
		var it := tree.get_selected()
		if it == null:
			return
		if button == MOUSE_BUTTON_RIGHT:
			_menu(it, v)
		elif button == MOUSE_BUTTON_LEFT:
			_click(it, tree))
	tree.item_activated.connect(func():   # Enter or a double click
		var it := tree.get_selected()
		if it != null and it.get_metadata(0) is Dictionary and it.get_metadata(0).has("folder"):
			return
		if it != null:
			_choose(it))
	tree.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventKey and ev.pressed and (ev.keycode == KEY_MENU or ev.keycode == KEY_F10 and ev.shift_pressed):
			var it := tree.get_selected()
			if it != null:
				_menu(it, v)
				tree.accept_event())
	ub.pressed.connect(func():
		var u: Array = st["undo"]
		undo.visible = false
		if u.size() == 2 and g.modCatalog != null:
			var e := g.modCatalog.find(u[0]["path"], u[0]["items"])
			if not e.is_empty():
				g.modCatalog.move(e, u[1]))
	v.set_meta("refresh", _refresh.bind(v, tree, search, undo, ul))
	return v


static func _style(tree: Tree) -> void:
	tree.add_theme_stylebox_override("panel", MenuTheme.box(MenuTheme.FIELD, MenuTheme.LINE, 4, 3, 3))
	tree.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var sel := MenuTheme.box(MenuTheme.CARD.lightened(0.08), Color(0, 0, 0, 0), 3, 0, 0)
	for n in ["selected", "selected_focus", "cursor", "cursor_unfocused"]:
		tree.add_theme_stylebox_override(n, sel)
	tree.add_theme_stylebox_override("hovered", MenuTheme.box(MenuTheme.CARD, Color(0, 0, 0, 0), 3, 0, 0))
	tree.add_theme_stylebox_override("hovered_dimmed", MenuTheme.box(MenuTheme.CARD, Color(0, 0, 0, 0), 3, 0, 0))
	tree.add_theme_color_override("font_color", MenuTheme.TEXT)
	tree.add_theme_color_override("font_selected_color", MenuTheme.TEXT)
	tree.add_theme_color_override("font_hovered_color", MenuTheme.TEXT)
	tree.add_theme_color_override("font_disabled_color", MenuTheme.TEXT)   # the switch rows (toggled by a row click)
	tree.add_theme_color_override("guide_color", Color(0, 0, 0, 0))
	tree.add_theme_constant_override("draw_guides", 0)
	tree.add_theme_constant_override("draw_relationship_lines", 0)
	tree.add_theme_constant_override("v_separation", 2)
	tree.add_theme_constant_override("item_margin", 2)
	tree.add_theme_constant_override("inner_item_margin_left", 2)
	tree.add_theme_font_size_override("font_size", MenuTheme.FONT_SIZE)
	var ic := _icon_set()
	for n in ["checked", "checked_disabled"]:
		tree.add_theme_icon_override(n, ic[2])
	for n in ["unchecked", "unchecked_disabled"]:
		tree.add_theme_icon_override(n, ic[3])
	# no arrow of the Tree's own (it is drawn in the indent, left of the row, over the list's edge): the folder row's
	# text starts with ▾ / ▸ instead (_folder_text)
	for n in ["arrow", "arrow_collapsed", "arrow_collapsed_mirrored"]:
		tree.add_theme_icon_override(n, ic[4])


## [current mark, an empty mark of the same size, switch on, switch off, no arrow, (unused), small clear]
static func _icon_set() -> Array:
	if _icons.is_empty():
		var tick := '<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"><path d="M2 5.2l2 2 4-4.6" fill="none" stroke="#%s" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/></svg>' % MenuTheme.ACCENT.to_html(false)
		var muted := MenuTheme.MUTED.to_html(false)
		_icons = [DPITexture.create_from_string(tick),
			DPITexture.create_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10"></svg>'),
			MenuTheme._switch_icon(true), MenuTheme._switch_icon(false),
			DPITexture.create_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="1" height="1"></svg>'),
			null,
			DPITexture.create_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="8" height="8"><path d="M1.5 1.5l5 5M6.5 1.5l-5 5" stroke="#%s" stroke-width="1.4" stroke-linecap="round"/></svg>' % muted)]
	return _icons


## What the page shows (open()).
static func _cfg() -> Dictionary:
	var menu: SDTMenu = SDTMenu.instance
	return menu.get_meta("mod_list", {}) if menu != null and is_instance_valid(menu) else {}


static func _toggles() -> bool:
	return _cfg().get("toggle", Callable()).is_valid()


static func _entries() -> Array:
	var f: Callable = _cfg().get("entries", Callable())
	return f.call() if f.is_valid() else []


static func _builtins() -> Array:
	var f: Callable = _cfg().get("builtins", Callable())
	return f.call() if f.is_valid() else []


static func _index() -> int:
	var f: Callable = _cfg().get("index", Callable())
	return f.call() if f.is_valid() else -1


## Every refresh of the menu (0.1 s): rows made again when the list changed, else only the marks.
static func _refresh(v: Control, tree: Tree, search: LineEdit, undo: Control, ul: Label) -> void:
	var st: Dictionary = v.get_meta("state")
	var menu: SDTMenu = SDTMenu.instance
	if menu != null and menu.has_method("content_height"):
		var h := maxf(160.0, menu.content_height() - search.size.y - (undo.size.y + 4 if undo.visible else 0) - 64.0)
		if absf(tree.custom_minimum_size.y - h) > 1.0:
			tree.custom_minimum_size.y = h
	var cat = g.modCatalog
	var list := _entries()
	var sig := "%s|%d|%d|%d" % [_cfg().get("title", ""), list.size(), _builtins().size(), cat.moves_serial if cat else 0]
	if sig != st["sig"]:
		var new_list: bool = st["sig"].get_slice("|", 0) != _cfg().get("title", "")
		st["sig"] = sig
		if new_list:   # another picker: a fresh search, no undo from the other list
			search.text = ""
			st["query"] = ""
			undo.visible = false
		_fill(tree)
		st["shown"] = -2
		if st["query"] != "":
			_filter(tree, st["query"])
	_marks(tree, st)


## The rows: "Built-in", then one folder row per Mods folder with its mods.
static func _fill(tree: Tree) -> void:
	tree.clear()
	var root := tree.create_item()
	var ic := _icon_set()
	var title: String = _cfg().get("title", "")
	var b := _builtins()
	if not b.is_empty():
		var f := _folder_row(tree, root, "Built-in", b.size(), title)
		for i in b.size():
			var it := tree.create_item(f)
			it.set_text(0, str(b[i]))
			it.set_icon(0, ic[1])
			it.set_metadata(0, {"builtin": i})
	var list := _entries()
	var cat = g.modCatalog
	var folder := ""
	var frow: TreeItem = null
	var counts := {}
	for e in list:
		var fl := ModCatalog.folder_label(e)
		counts[fl] = counts.get(fl, 0) + 1
	for i in list.size():
		var e: Dictionary = list[i]
		var fl := ModCatalog.folder_label(e)
		if fl != folder or frow == null:
			folder = fl
			frow = _folder_row(tree, root, fl, counts[fl], title)
		var it := tree.create_item(frow)
		it.set_metadata(0, {"entry": e, "i": i})
		if _toggles():
			it.set_cell_mode(0, TreeItem.CELL_MODE_CHECK)
			it.set_editable(0, false)   # the click toggles it (_click), so a row click and the switch do the same
		else:
			it.set_icon(0, ic[1])
		it.set_text(0, e["title"])
		var tip: String = e["title"] + "\n" + e["path"]
		if cat != null and e.get("moved", false):
			_note(it, "moved")
			tip += "\nMoved here from %s." % ModCatalog.target_label(cat.auto_id(e))
		it.set_tooltip_text(0, tip)
		it.set_tooltip_text(1, tip)
	if list.is_empty() and b.is_empty():
		var it := tree.create_item(root)
		it.set_text(0, "No mods here. Right-click a mod in another list to move it here.")
		it.set_custom_color(0, MenuTheme.MUTED)
		it.set_selectable(0, false)
		it.set_selectable(1, false)


static func _folder_row(tree: Tree, root: TreeItem, label: String, n: int, title: String) -> TreeItem:
	var f := tree.create_item(root)
	f.set_text(1, str(n))
	for c in 2:
		f.set_custom_color(c, MenuTheme.MUTED)
		f.set_custom_font_size(c, MenuTheme.HEADING)
	f.set_metadata(0, {"folder": label})
	f.collapsed = _folded.has(title + "|" + label)
	_folder_text(f)
	return f


## "▾ CLOTHING" while open, "▸ CLOTHING" while closed.
static func _folder_text(f: TreeItem) -> void:
	f.set_text(0, ("▸ " if f.collapsed else "▾ ") + str(f.get_metadata(0)["folder"]).to_upper())


## The right column: "moved", or "converting..." while a mod put on waits for its conversion.
static func _note(it: TreeItem, text: String) -> void:
	it.set_text(1, text)
	it.set_custom_color(1, MenuTheme.ACCENT if text == "converting…" else MenuTheme.PLUGIN)


## The current choice's tick (one choice) or each mod's switch (several on), and the "converting..." notes.
static func _marks(tree: Tree, st: Dictionary) -> void:
	var root := tree.get_root()
	if root == null:
		return
	var ic := _icon_set()
	var cat = g.modCatalog
	var conv: bool = cat != null and cat.has_converting()
	if conv or st.get("conv", false):
		if conv != st.get("conv", false):   # the column widens for the note while one shows
			var w := 46
			if conv:
				var font := tree.get_theme_font("font")
				w = maxi(w, int(font.get_string_size("converting…", HORIZONTAL_ALIGNMENT_LEFT, -1,
					MenuTheme.FONT_SIZE).x) + 10)
			tree.set_column_custom_minimum_width(1, w)
		st["conv"] = conv
		for f in root.get_children():
			for it in f.get_children():
				var md = it.get_metadata(0)
				if md is Dictionary and md.has("entry"):
					var e: Dictionary = md["entry"]
					var want := "converting…" if conv and cat.is_converting(e) else (
						"moved" if e.get("moved", false) else "")
					if it.get_text(1) != want:
						_note(it, want)
	if _toggles():
		for f in root.get_children():
			for it in f.get_children():
				var md = it.get_metadata(0)
				if md is Dictionary and md.has("entry") and cat != null:
					var on: bool = cat.is_applied(md["entry"])
					if it.is_checked(0) != on:
						it.set_checked(0, on)
		return
	var cur := _index()
	if cur == st["shown"]:
		return
	st["shown"] = cur
	var nb := _builtins().size()
	for f in root.get_children():
		for it in f.get_children():
			var md = it.get_metadata(0)
			if not md is Dictionary or not (md.has("builtin") or md.has("i")):
				continue
			var i: int = md["builtin"] if md.has("builtin") else nb + int(md["i"])
			var on := i == cur
			it.set_icon(0, ic[0] if on else ic[1])
			for c in 2:
				if on:
					it.set_custom_bg_color(c, MenuTheme.ACCENT.darkened(0.55))
				else:
					it.clear_custom_bg_color(c)


## Shows only the rows that match (a folder's name matches all of it); folders open while searching.
static func _filter(tree: Tree, q: String) -> void:
	var root := tree.get_root()
	if root == null:
		return
	var title: String = _cfg().get("title", "")
	_filtering = true
	for f in root.get_children():
		var md = f.get_metadata(0)
		if not md is Dictionary or not md.has("folder"):
			continue
		var folder_hit: bool = q != "" and str(md["folder"]).to_lower().contains(q)
		var any := false
		for it in f.get_children():
			var show: bool = q == "" or folder_hit or it.get_text(0).to_lower().contains(q)
			it.visible = show
			any = any or show
		f.visible = any or q == ""
		f.collapsed = _folded.has(title + "|" + str(md["folder"])) if q == "" else false
	_filtering = false


## A left click: a folder opens or closes, a row is put on (or switched).
static func _click(it: TreeItem, tree: Tree) -> void:
	var md = it.get_metadata(0)
	if not md is Dictionary:
		return
	if md.has("folder"):
		it.collapsed = not it.collapsed
		var k: String = _cfg().get("title", "") + "|" + str(md["folder"])
		if it.collapsed:
			_folded[k] = true
		else:
			_folded.erase(k)
		tree.deselect_all()
		return
	_choose(it)


static func _choose(it: TreeItem) -> void:
	var md = it.get_metadata(0)
	if not md is Dictionary:
		return
	if _toggles():
		if md.has("entry"):
			var e: Dictionary = md["entry"]
			_cfg()["toggle"].call(not g.modCatalog.is_applied(e), e)
			if g.saveData != null:
				g.saveData.saveCharData()
		return
	var i := -1
	if md.has("builtin"):
		i = md["builtin"]
	elif md.has("i"):
		i = _builtins().size() + int(md["i"])
	if i >= 0 and i != _index():
		_cfg()["pick"].call(i)


# ---------------------------------------------------------------- the right-click menu

static func _menu(it: TreeItem, v: Control) -> void:
	var md = it.get_metadata(0)
	if not md is Dictionary or not md.has("entry"):
		return
	entry_menu(md["entry"], func(): _choose(it), _on(md["entry"]), _toggles(), v)


## The menu of one mod (also for the switch rows of ModSwitchList): put on / take off (wear), Move to, Back to
## automatic. v: the list page's control (its undo line), or null.
static func entry_menu(e: Dictionary, wear: Callable, on: bool, toggles: bool, v: Control) -> void:
	if g.modCatalog == null or SDTMenu.instance == null:
		return
	var cat = g.modCatalog
	var pop := PopupMenu.new()
	pop.add_item(e["title"])
	pop.set_item_disabled(0, true)
	var auto: String = cat.auto_id(e)
	var here: String = cat.list_id(e)
	pop.add_separator("Type " + ", ".join(PackedStringArray(e["modTypes"])))
	pop.add_item(("Take off" if on else "Put on") if toggles else ("Worn" if on else "Put on"), 1)
	if on and not toggles:
		pop.set_item_disabled(pop.get_item_index(1), true)
	var sub := PopupMenu.new()
	var ids: Array = []
	for t in ModCatalog.MOVE_TARGETS:
		if cat.target(t[0]) == null:
			continue
		sub.add_item(t[1] + ("  (here)" if t[0] == here else "  (automatic)" if t[0] == auto else ""), ids.size())
		if t[0] == here:
			sub.set_item_disabled(sub.get_item_index(ids.size()), true)
		ids.append(t[0])
	if auto != "":
		pop.add_submenu_node_item("Move to", sub, 2)
	else:
		sub.free()
		sub = null
	if e.get("moved", false) and auto != "":
		pop.add_separator()
		pop.add_item("Back to automatic (%s)" % ModCatalog.target_label(auto), 3)
	pop.id_pressed.connect(func(id: int):
		if id == 1:
			wear.call()
		elif id == 3:
			_move(e, auto, v))
	if sub != null:
		sub.id_pressed.connect(func(i: int): _move(e, ids[i], v))
	pop.popup_hide.connect(func():
		SDTMenu.open_popups -= 1
		pop.queue_free.call_deferred())
	SDTMenu.instance.add_popup(pop)
	SDTMenu.open_popups += 1
	var at := SDTMenu.instance.get_viewport().get_mouse_position()
	pop.popup(Rect2i(Vector2i(at), Vector2i.ZERO))
	MenuWidgets._keep_on_screen(pop)


## Whether the entry is on: its list's choice, or switched on.
static func _on(e: Dictionary) -> bool:
	if _toggles():
		return g.modCatalog.is_applied(e)
	var i := _entries().find(e)
	return i >= 0 and _builtins().size() + i == _index()


static func _move(e: Dictionary, to: String, v: Control) -> void:
	var cat = g.modCatalog
	var from: String = cat.list_id(e)
	var title: String = e["title"]
	var path: String = e["path"]
	var items: Array = e["items"].duplicate()
	cat.move(e, to)
	if v == null or not is_instance_valid(v):
		return
	var st: Dictionary = v.get_meta("state")
	var ne: Dictionary = cat.find(path, items)
	st["undo"] = [ne, from] if not ne.is_empty() else []
	var undo: Control = v.get_child(1)
	(undo.get_child(0) as Label).text = "%s moved to %s." % [title, ModCatalog.target_label(to)]
	undo.visible = not ne.is_empty()
	var serial: int = st["undo_serial"] + 1
	st["undo_serial"] = serial
	Flash.get_tree().create_timer(8.0, true).timeout.connect(func():
		if is_instance_valid(undo) and st["undo_serial"] == serial:
			undo.visible = false)
