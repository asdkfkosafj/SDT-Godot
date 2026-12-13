class_name ModPickList
extends RefCounted
## Port addition (not in the original game): the new menu's page for a picker with mods (a clothes slot, the
## hairstyle) or an on / off mod list (Body mods, Body pieces). The picker's list button opens it (MenuWidgets._pick,
## spec key "list"). Built-in items first, then the mods in a tree of their folders in Mods/ (folders inside folders,
## each one opens and closes; in a folder its subfolders first, then its mods by name). A folder with no mods of its
## own and one subfolder is one row ("CLOTHING › LEGS"). A mod's name leaves out the start it shares with one of its
## folders (_short); its tooltip has the whole name, and its preview picture when the mod has one (_preview). A search field shows only the rows that match (a folder's
## name matches all of it). Click a row to put it on; right-click a mod (or the Menu key) for its menu: put on / take
## off, "Move to" another list, and "Back to automatic" for a moved one (ModCatalog.move). Right-click a folder to
## move all its mods, its subfolders' too (ModCatalog.move_many). After a move, Undo.
##
## One page for all of them ("modlist", hidden, MenuSchema.mod_list_page): open() sets what it shows and the page to
## go back to.
##
## cfg keys: title, parent (section id for Back), entries() -> Array of catalog entries, and either
##   builtins() -> Array of names, index() -> int (built-ins first, then entries), pick(i)   (one choice)
##   or toggle(on, entry)                                                                (several can be on)
##   close_on_pick (one choice): a pick goes back to the parent page (the clothes slots)

const SECTION := "modlist"
const HELP := "Right-click a mod or a folder: Move to
Built-in items cannot move"   # the menu's help line on this page
const ROW_H := 16
const INDENT := 8   # px per folder level
const ARROW_W := 6   # a folder's arrow (_guides): its width across, and its length
const ARROW_H := 4

static var _folded: Dictionary = {}    # "<title>|<folder path>" -> true: a folder the player closed (this session)
static var _icons: Array = []          # [current, none, on, off]
static var _filtering := false         # a search opens folders: not the player closing or opening them
# the mods' preview pictures, read by a worker thread (_load_previews): mod path -> Image made smaller, null: none
static var _previews: Dictionary = {}
static var _preview_tex: Dictionary = {}   # mod path -> ImageTexture of _previews (made when first shown)
static var _preview_lock := Mutex.new()
static var _preview_task := -1
static var _preview_next: Array = []   # entries whose previews wait for the running read (_read_previews)
const PREVIEW_MAX := 220   # px, a preview's longer side in the tooltip
const PREVIEW_NAMES := [" Preview.png", ".png", " Preview.jpg", ".jpg"]   # next to the mod: "<its name><this>"


## The list's Tree: a mod's tooltip shows its preview picture too, when it has one.
class PreviewTree extends Tree:
	var _at := Vector2(-1, -1)   # where the pointer last moved over the list (the tooltip's row)

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseMotion:
			_at = ev.position

	func _make_custom_tooltip(for_text: String) -> Object:
		var it := get_item_at_position(_at)
		var md = it.get_metadata(0) if it != null else null
		if not md is Dictionary or not md.has("entry"):
			return null
		var tex := ModPickList._preview(md["entry"])
		if tex == null:
			return null
		var r := TextureRect.new()   # the picture alone, in a thin frame (not the text tooltip's light panel)
		r.texture = tex
		r.custom_minimum_size = tex.get_size()
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		r.tree_entered.connect(func():   # (its parent: the tooltip's PopupPanel)
			var p := r.get_parent()
			if p is Window:
				p.add_theme_stylebox_override("panel", MenuTheme.box(MenuTheme.LINE, Color(0, 0, 0, 0), 0, 1, 1)))
		return r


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
	var tree := PreviewTree.new()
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
	tree.draw.connect(_guides.bind(tree))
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
		if _filtering:
			return
		var k: String = _cfg().get("title", "") + "|" + str(md["key"])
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
		var u: Array = st["undo"]   # [path, items, list id it was in] per mod moved
		undo.visible = false
		st["undo"] = []
		if g.modCatalog == null:
			return
		var back: Array = []
		for m in u:
			var e: Dictionary = g.modCatalog.find(m[0], m[1])
			if not e.is_empty():
				back.append([e, m[2]])
		g.modCatalog.move_many(back))
	v.set_meta("refresh", _refresh.bind(v, tree, search, undo, ul))
	return v


static func _style(tree: Tree) -> void:
	# the list's panel and the current choice's highlight are drawn under the rows (_under, a child drawn behind the
	# Tree): the Tree's own panel only keeps the margins, its row colour (custom_bg_color) cannot have round ends
	var panel := MenuTheme.box(MenuTheme.FIELD, MenuTheme.LINE, 4, 3, 3)
	var room := StyleBoxEmpty.new()
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		room.set_content_margin(side, panel.get_content_margin(side))
	tree.add_theme_stylebox_override("panel", room)
	tree.set_meta("panel", panel)
	var under := Control.new()
	under.show_behind_parent = true
	under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	under.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tree.add_child(under)
	under.draw.connect(_under.bind(under, tree))
	tree.draw.connect(under.queue_redraw)   # (after the Tree's own drawing: the rows' places, _guides)
	tree.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	# the clicked row's and the pointer's highlights: _under draws them (see-through over the current choice's)
	for n in ["selected", "selected_focus", "cursor", "cursor_unfocused", "hovered", "hovered_dimmed", "hovered_selected",
			"hovered_selected_focus"]:
		tree.add_theme_stylebox_override(n, StyleBoxEmpty.new())
	tree.set_meta("current_box", _pill(MenuTheme.ACCENT.darkened(0.55)))
	tree.set_meta("selected_box", _pill(Color(1, 1, 1, 0.07)))
	tree.set_meta("hover_box", _pill(Color(1, 1, 1, 0.045)))
	tree.add_theme_color_override("font_color", MenuTheme.TEXT)
	tree.add_theme_color_override("font_selected_color", MenuTheme.TEXT)
	tree.add_theme_color_override("font_hovered_color", MenuTheme.TEXT)
	tree.add_theme_color_override("font_disabled_color", MenuTheme.TEXT)   # the switch rows (toggled by a row click)
	tree.add_theme_color_override("guide_color", Color(0, 0, 0, 0))
	tree.add_theme_constant_override("draw_guides", 0)
	tree.add_theme_constant_override("draw_relationship_lines", 0)
	tree.add_theme_constant_override("v_separation", 2)
	tree.add_theme_constant_override("item_margin", INDENT)
	tree.add_theme_constant_override("inner_item_margin_left", 0)
	tree.add_theme_constant_override("h_separation", 2)   # (also between a mod's switch and its name)
	tree.add_theme_font_size_override("font_size", MenuTheme.FONT_SIZE)
	var ic := _icon_set()
	for n in ["checked", "checked_disabled"]:
		tree.add_theme_icon_override(n, ic[2])
	for n in ["unchecked", "unchecked_disabled"]:
		tree.add_theme_icon_override(n, ic[3])
	# no arrow of the Tree's own (it is drawn in the indent, left of the row, over the list's edge): _guides draws
	# the folder rows' arrows, joined to their lines
	for n in ["arrow", "arrow_collapsed", "arrow_collapsed_mirrored"]:
		tree.add_theme_icon_override(n, ic[4])


## A row highlight with round ends (its corners as round as it is high).
static func _pill(col: Color) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = col
	b.set_corner_radius_all(64)   # (StyleBoxFlat makes it fit the height)
	b.anti_aliasing = true
	return b


## Under the rows: the list's panel, and the highlights of the current choice (tree meta "current", _marks), the
## clicked row and the row under the pointer, where their rows are now (the places _guides found for this drawing of
## the Tree; folder rows get none). Drawn here, not by the Tree, to have round ends and start right of the folder lines.
static func _under(u: Control, tree: Tree) -> void:
	u.draw_style_box(tree.get_meta("panel"), Rect2(Vector2.ZERO, tree.size))
	var tops: Dictionary = tree.get_meta("tops", {})
	if tops.is_empty():
		return
	var room := tree.get_theme_stylebox("panel")
	var area := Rect2(room.get_margin(SIDE_LEFT), room.get_margin(SIDE_TOP), 0, 0)
	area.end = tree.size - Vector2(room.get_margin(SIDE_RIGHT), room.get_margin(SIDE_BOTTOM))
	for c in tree.get_children(true):   # the list's scroll bar, while it shows
		if c is VScrollBar and c.visible:
			area.size.x -= c.size.x
	var hover: TreeItem = null
	var m := tree.get_local_mouse_position()
	if area.has_point(m) and SDTMenu.open_popups == 0:
		hover = tree.get_item_at_position(m)
	# (no current choice: no meta. get_meta with a null default still logs an error)
	var cur = tree.get_meta("current") if tree.has_meta("current") else null
	var marks := [[cur, tree.get_meta("current_box")],
		[tree.get_selected(), tree.get_meta("selected_box")], [hover, tree.get_meta("hover_box")]]
	for mk in marks:
		var it = mk[0]
		if it == null or not is_instance_valid(it) or not tops.has(it) or not it.is_selectable(0):
			continue
		var md = it.get_metadata(0)
		if md is Dictionary and md.has("folder"):   # (a folder row: no highlight)
			continue
		# from the row's own start (right of its folder's line and corner) to the list's right; where the Tree's own
		# highlight is (its rows' places, _row_tops, are a margin lower)
		var depth := -1
		var p: TreeItem = it
		while p.get_parent() != null:
			depth += 1
			p = p.get_parent()
		var x := area.position.x + INDENT + depth * INDENT   # (the corner ends 1 px before)
		var r: Vector2 = tops[it]
		var rect := Rect2(x, r.x - area.position.y, area.end.x - x, r.y).intersection(area)
		if rect.has_area():
			u.draw_style_box(mk[1], rect)


## The folder arrows and branch lines: each folder's arrow (▸ closed, ▾ open), and from an open folder's arrow, its
## tip narrowing into it, a line down to the folder's last mod shown, which it turns to with a rounded corner (╰): which
## rows are in which folder. A folder with only subfolders shown has no line. Drawn over the Tree (its draw signal),
## in the space the folder row's blank icon keeps. Where the rows are comes from one pass over the rows shown
## (_row_tops), not from the Tree's item rects (each of those counts from the top).
static func _guides(tree: Tree) -> void:
	var root := tree.get_root()
	if root == null:
		tree.set_meta("tops", {})
		return
	var tops := _row_tops(tree)
	tree.set_meta("tops", tops)   # (for _under, drawn next)
	if tops.is_empty():
		return
	var panel := tree.get_theme_stylebox("panel")
	# a row's content starts at the panel's margin + an indent per level (the Tree's item_margin, also for the first
	# level: the hidden root's children) + the cell's inner margin; a folder's arrow and line are in its blank icon
	var text0 := panel.get_margin(SIDE_LEFT) + INDENT + tree.get_theme_constant("inner_item_margin_left")
	# the menu is scaled to the window: the lines are on whole screen pixels, all as wide (else one is 1 px and the
	# next 2 px wide). Opaque (the line's colour on the list's): the arrow, the corner's arc and the lines overlap.
	var xf := tree.get_viewport().get_final_transform() * tree.get_global_transform_with_canvas()
	var s := maxf(xf.get_scale().x, 0.01)
	# the arrow is at the middle of the folder name's capitals, the corner at the middle of the last mod's lower-case
	# letters: both above the row's middle (measured in pictures of the list)
	_branch(root, -1, {"mid_row": -0.28 * MenuTheme.FONT_SIZE, "mid_folder": -0.375 * MenuTheme.HEADING,
		"tree": tree, "tops": tops, "xf": xf, "s": s, "w": maxf(1.0, roundf(s)), "r": roundf(3.0 * s),
		"top": panel.get_margin(SIDE_TOP), "bottom": tree.size.y - panel.get_margin(SIDE_BOTTOM),
		"line0": text0 + ARROW_W * 0.5, "text0": text0, "col": MenuTheme.FIELD.lerp(MenuTheme.MUTED, 0.45)})


## The arrow and line of one folder (level 0: a top folder; -1: the root, none), and of its subfolders.
static func _branch(f: TreeItem, level: int, ctx: Dictionary) -> void:
	var tops: Dictionary = ctx["tops"]
	var last := -INF   # the middle of the last mod's letters
	for c in f.get_children():
		if not tops.has(c):
			continue
		var md = c.get_metadata(0)
		if md is Dictionary and md.has("folder"):
			_branch(c, level + 1, ctx)
		else:
			last = tops[c].x + tops[c].y * 0.5 + ctx["mid_row"]
	if level < 0 or not tops.has(f):
		return
	var tree: Tree = ctx["tree"]
	var xf: Transform2D = ctx["xf"]
	var s: float = ctx["s"]
	var w: float = ctx["w"]
	var r: float = ctx["r"]
	var col: Color = ctx["col"]
	# in screen pixels: x the line's left (xc its middle), cy the arrow's middle, yc the corner's middle line, x_end
	# just before the mod's text
	var x := roundf(xf.origin.x + (ctx["line0"] + level * INDENT) * s - w * 0.5)
	var xc := x + w * 0.5
	var y_min := roundf(xf.origin.y + ctx["top"] * s)
	var y_max := roundf(xf.origin.y + ctx["bottom"] * s)
	var cy := roundf(xf.origin.y + (tops[f].x + tops[f].y * 0.5 + ctx["mid_folder"]) * s)
	var hw := roundf(ARROW_W * 0.5 * s)   # half the arrow's width across its point
	var ah := roundf(ARROW_H * s)         # its length
	var pts: PackedVector2Array
	if f.collapsed:
		var left := roundf(xc - ah * 0.5)
		pts = [Vector2(left, cy - hw), Vector2(left + ah, cy), Vector2(left, cy + hw)]
	elif last == -INF:   # no line under it: a point
		var top := cy - roundf(ah * 0.5)
		pts = [Vector2(xc - hw, top), Vector2(xc + hw, top), Vector2(xc, top + ah)]
	else:   # its point as wide as the line, which goes on from it
		var top := cy - roundf(ah * 0.5)
		pts = [Vector2(xc - hw, top), Vector2(xc + hw, top), Vector2(xc + w * 0.5, top + ah), Vector2(xc - w * 0.5, top + ah)]
	if pts[0].y >= y_min and pts[pts.size() - 1].y <= y_max:
		for i in pts.size():
			pts[i] = (pts[i] - xf.origin) / s
		tree.draw_colored_polygon(pts, col)
		pts.append(pts[0])
		tree.draw_polyline(pts, col, 0.5 / s, true)   # (smooth slanted edges)
	if f.collapsed or last == -INF:
		return
	var y0 := maxf(y_min, cy - roundf(ah * 0.5) + ah)   # the arrow's point
	var x_end := roundf(xf.origin.x + (ctx["text0"] + (level + 1) * INDENT - 1.0) * s)
	var yc := roundf(xf.origin.y + last * s - w * 0.5) + w * 0.5
	var y1 := minf(yc - r, y_max)
	if y1 > y0:
		_px_rect(tree, xf, s, Rect2(x, y0, w, y1 - y0), col)
	if yc - r < y0 or yc + w * 0.5 > y_max or x_end <= xc + r:
		return
	tree.draw_arc((Vector2(xc + r, yc - r) - xf.origin) / s, r / s, PI * 0.5, PI, 8, col, w / s, true)
	_px_rect(tree, xf, s, Rect2(xc + r, yc - w * 0.5, x_end - xc - r, w), col)


## Fills a rectangle given in screen pixels.
static func _px_rect(tree: Tree, xf: Transform2D, s: float, r: Rect2, col: Color) -> void:
	tree.draw_rect(Rect2((r.position - xf.origin) / s, r.size / s), col)


## Where each row shown is drawn: TreeItem -> Vector2(top, height), in one pass in the Tree's order (rows of one
## kind are all as high; a row's height has the Tree's v_separation in it).
static func _row_tops(tree: Tree) -> Dictionary:
	var out := {}
	for c in tree.get_root().get_children():
		if c.visible:
			var y: float = tree.get_item_area_rect(c).position.y + tree.get_theme_stylebox("panel").get_margin(SIDE_TOP)
			_tops_of(tree, tree.get_root(), [y], {}, out)
			break
	return out


static func _tops_of(tree: Tree, parent: TreeItem, y: Array, heights: Dictionary, out: Dictionary) -> void:
	for c in parent.get_children():
		if not c.visible:
			continue
		var md = c.get_metadata(0)
		var kind: int = c.get_cell_mode(0) * 2 + int(md is Dictionary and md.has("folder"))
		if not heights.has(kind):
			heights[kind] = tree.get_item_area_rect(c).size.y
		out[c] = Vector2(y[0], heights[kind])
		y[0] += heights[kind]
		if not c.collapsed:
			_tops_of(tree, c, y, heights, out)


## [(unused), a blank before a name (its gap from the folder line), switch on, switch off, no arrow, a folder's blank
## (its arrow's place), small clear]
static func _icon_set() -> Array:
	if _icons.is_empty():
		var muted := MenuTheme.MUTED.to_html(false)
		_icons = [null,
			DPITexture.create_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="2" height="10"></svg>'),
			MenuTheme._switch_icon(true), MenuTheme._switch_icon(false),
			DPITexture.create_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="1" height="1"></svg>'),
			DPITexture.create_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="8"></svg>' % ARROW_W),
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
	if not _preview_next.is_empty() and WorkerThreadPool.is_task_completed(_preview_task):
		_read_previews(_preview_next)
	_marks(tree, st)


## The rows: None (a clothes slot's), "Built-in", then the Mods folders as a tree with their mods. The mod rows (and built-in rows) are kept
## in the tree's meta "rows", so the marks (every refresh) need not walk the folders.
static func _fill(tree: Tree) -> void:
	tree.clear()
	var root := tree.create_item()
	var title: String = _cfg().get("title", "")
	var rows: Array = []
	var b := _builtins()
	var first := 0
	if not b.is_empty() and str(b[0]) == "None":   # (a clothes slot's) at the top, its name in line with the folders'
		var it := tree.create_item(root)
		it.set_text(0, "None")
		it.set_icon(0, _icon_set()[5])
		it.set_metadata(0, {"builtin": 0})
		rows.append(it)
		first = 1
	if b.size() > first:
		var f := _folder_row(tree, root, "Built-in", "Built-in", b.size() - first, title, [])
		for i in range(first, b.size()):
			var it := tree.create_item(f)
			it.set_text(0, str(b[i]))
			it.set_icon(0, _icon_set()[1])
			it.set_metadata(0, {"builtin": i})
			rows.append(it)
	var list := _entries()
	var top := _node("")
	for i in list.size():
		var n := top
		var key := ""
		for part in ModCatalog.folder_parts(list[i]):
			key += "/" + part
			if not n["dirs"].has(part):
				n["dirs"][part] = _node(part)
				n["dirs"][part]["key"] = key
			n = n["dirs"][part]
		n["mods"].append(i)
	_count(top, list)
	for d in _sorted_dirs(top):
		_emit(tree, root, d, list, title, rows)
	tree.set_meta("rows", rows)
	_read_previews(list)
	if list.is_empty() and b.is_empty():
		var it := tree.create_item(root)
		it.set_text(0, "No mods here. Right-click a mod in another list to move it here.")
		it.set_custom_color(0, MenuTheme.MUTED)
		it.set_selectable(0, false)
		it.set_selectable(1, false)


## A folder of _fill's tree: its subfolders by name, the list indices of its own mods, and (_count) all the entries
## in it and its subfolders.
static func _node(name: String) -> Dictionary:
	return {"name": name, "key": "", "dirs": {}, "mods": [], "all": []}


static func _count(n: Dictionary, list: Array) -> Array:
	var all: Array = []
	for d in n["dirs"].values():
		all.append_array(_count(d, list))
	for i in n["mods"]:
		all.append(list[i])
	n["all"] = all
	return all


static func _sorted_dirs(n: Dictionary) -> Array:
	var ds: Array = n["dirs"].values()
	ds.sort_custom(func(a, b): return str(a["name"]).naturalnocasecmp_to(str(b["name"])) < 0)
	return ds


## One folder's row, then its subfolders and its mods. A folder with no mods of its own and one subfolder shares
## that subfolder's row ("CLOTHING › LEGS").
static func _emit(tree: Tree, parent: TreeItem, n: Dictionary, list: Array, title: String, rows: Array) -> void:
	var label: String = n["name"]
	while n["mods"].is_empty() and n["dirs"].size() == 1:
		n = n["dirs"].values()[0]
		label += " › " + str(n["name"])
	var f := _folder_row(tree, parent, label, n["key"], n["all"].size(), title, n["all"])
	for d in _sorted_dirs(n):
		_emit(tree, f, d, list, title, rows)
	var cat = g.modCatalog
	var toggles := _toggles()
	for i in n["mods"]:
		var e: Dictionary = list[i]
		var it := tree.create_item(f)
		it.set_metadata(0, {"entry": e, "i": i})
		if toggles:
			it.set_cell_mode(0, TreeItem.CELL_MODE_CHECK)
			it.set_editable(0, false)   # the click toggles it (_click), so a row click and the switch do the same
		else:
			it.set_icon(0, _icon_set()[1])
		it.set_text(0, _short(e["title"], ModCatalog.folder_parts(e)))
		it.set_expand_right(0, true)   # a long name goes on over the empty right column (_note)
		var tip: String = e["title"] + "\n" + e["path"]
		if cat != null and e.get("moved", false):
			_note(it, "moved")
			tip += "\nMoved here from %s." % ModCatalog.target_label(cat.auto_id(e))
		it.set_tooltip_text(0, tip)
		it.set_tooltip_text(1, tip)
		rows.append(it)


## A mod's name in its folder: without the start it shares with the longest of its folders' names (words in
## brackets left out), "Lips Red 2" in Lips/Colours: "Red 2". The whole name when nothing would
## be left, or when the folder's name ends inside a word of it.
static func _short(title: String, parts: PackedStringArray) -> String:
	var low := title.to_lower()
	var best := 0
	for part in parts:
		var f := _bare(part).to_lower()
		if f.length() > best and f.length() < low.length() and low.begins_with(f) and not _letter(low[f.length()]):
			best = f.length()
	if best == 0:
		return title
	var rest := title.substr(best).lstrip(" -_·.,:")
	return rest if rest != "" else title


static var _brackets: RegEx = null


## A folder's name without its tags in brackets ("[2.0] Thick Lips": "Thick Lips").
static func _bare(name: String) -> String:
	if _brackets == null:
		_brackets = RegEx.create_from_string("\\[[^\\]]*\\]|\\([^)]*\\)")
	return _brackets.sub(name, "", true).replace("_", " ").strip_edges()


static func _letter(c: String) -> bool:
	return c.to_lower() != c.to_upper() or (c >= "0" and c <= "9")


## Reads the preview pictures of the mods not read yet, in a worker thread (a picture is a few hundred KB: no hitch
## in the menu). The tooltip shows one once it is read.
static func _read_previews(list: Array) -> void:
	if _preview_task >= 0:
		if not WorkerThreadPool.is_task_completed(_preview_task):
			_preview_next = list   # (_refresh reads them once the running read ends)
			return
		WorkerThreadPool.wait_for_task_completion(_preview_task)
		_preview_task = -1
	_preview_next = []
	var todo: Array = []   # [mod path, its file without the extension]
	_preview_lock.lock()
	for e in list:
		if not _previews.has(e["path"]) and not e.get("hand", false):
			todo.append([e["path"], Flash.resolve_content_path(e["path"]).get_basename()])
	_preview_lock.unlock()
	if not todo.is_empty():
		_preview_task = WorkerThreadPool.add_task(_load_previews.bind(todo), false, "mod previews")


static func _load_previews(todo: Array) -> void:   # (a worker thread)
	for m in todo:
		var img: Image = null
		for suffix in PREVIEW_NAMES:
			var f: String = m[1] + suffix
			if FileAccess.file_exists(f):
				img = Image.load_from_file(f)
				if img != null and not img.is_empty():
					var k := minf(1.0, float(PREVIEW_MAX) / maxf(img.get_width(), img.get_height()))
					if k < 1.0:
						img.resize(maxi(1, roundi(img.get_width() * k)), maxi(1, roundi(img.get_height() * k)),
							Image.INTERPOLATE_LANCZOS)
				else:
					img = null
				break
		_preview_lock.lock()
		_previews[m[0]] = img
		_preview_lock.unlock()


## A mod's preview picture, or null (none, or not read yet).
static func _preview(e: Dictionary) -> Texture2D:
	_preview_lock.lock()
	var img = _previews.get(e["path"])
	_preview_lock.unlock()
	if img == null:
		return null
	if not _preview_tex.has(e["path"]):
		_preview_tex[e["path"]] = ImageTexture.create_from_image(img)
	return _preview_tex[e["path"]]


## key: the folder's path (what keeps it closed), mods: the entries in it and its subfolders (its "Move all").
static func _folder_row(tree: Tree, parent: TreeItem, label: String, key: String, n: int, title: String,
		mods: Array) -> TreeItem:
	var f := tree.create_item(parent)
	f.set_text(1, str(n))
	for c in 2:
		f.set_custom_color(c, MenuTheme.MUTED)
		f.set_custom_font_size(c, MenuTheme.HEADING)
	f.set_metadata(0, {"folder": label, "key": key, "mods": mods})
	f.collapsed = _folded.has(title + "|" + key)
	f.set_icon(0, _icon_set()[5])   # (where _guides draws its arrow)
	f.set_text(0, label.to_upper())
	if not mods.is_empty():
		f.set_tooltip_text(0, "%s\n%d mods. Right-click to move them all." % [label, n])
	return f



## The right column: "moved", or "converting..." while a mod put on waits for its conversion.
static func _note(it: TreeItem, text: String) -> void:
	it.set_text(1, text)
	it.set_custom_color(1, MenuTheme.ACCENT if text == "converting…" else MenuTheme.PLUGIN)
	it.set_expand_right(0, text == "")


## The current choice's highlight (one choice) or each mod's switch (several on), and the "converting..." notes.
static func _marks(tree: Tree, st: Dictionary) -> void:
	if tree.get_root() == null:
		return
	var rows: Array = tree.get_meta("rows", [])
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
		for it in rows:
			var md: Dictionary = it.get_metadata(0)
			if md.has("entry"):
				var e: Dictionary = md["entry"]
				var want := "converting…" if conv and cat.is_converting(e) else (
					"moved" if e.get("moved", false) else "")
				if it.get_text(1) != want:
					_note(it, want)
	if _toggles():
		if cat == null:
			return
		for it in rows:
			var md: Dictionary = it.get_metadata(0)
			if md.has("entry"):
				var on: bool = cat.is_applied(md["entry"])
				if it.is_checked(0) != on:
					it.set_checked(0, on)
		return
	var cur := _index()
	if cur == st["shown"]:
		return
	st["shown"] = cur
	var nb := _builtins().size()
	var cur_row: TreeItem = null
	for it in rows:
		var md: Dictionary = it.get_metadata(0)
		if (md["builtin"] if md.has("builtin") else nb + int(md["i"])) == cur:
			cur_row = it
	tree.set_meta("current", cur_row)   # (_under draws its highlight)
	tree.queue_redraw()


## Shows only the rows that match (a folder's name matches all of it); folders open while searching.
static func _filter(tree: Tree, q: String) -> void:
	var root := tree.get_root()
	if root == null:
		return
	_filtering = true
	for f in root.get_children():
		var md = f.get_metadata(0)
		if md is Dictionary and md.has("folder"):
			_filter_folder(f, q, false, _cfg().get("title", ""))
		elif md is Dictionary and md.has("builtin"):   # None, above the folders
			f.visible = q == "" or f.get_text(0).to_lower().contains(q)
	_filtering = false


## One folder and what is in it; hit: a folder above it matched. Whether any row in it shows.
static func _filter_folder(f: TreeItem, q: String, hit: bool, title: String) -> bool:
	var md: Dictionary = f.get_metadata(0)
	hit = hit or (q != "" and str(md["folder"]).to_lower().contains(q))
	var any := false
	for it in f.get_children():
		var show: bool
		var imd = it.get_metadata(0)
		if imd is Dictionary and imd.has("folder"):
			show = _filter_folder(it, q, hit, title)
		else:
			show = q == "" or hit or it.get_text(0).to_lower().contains(q) or (imd is Dictionary and
				imd.has("entry") and str(imd["entry"]["title"]).to_lower().contains(q))
			it.visible = show
		any = any or show
	f.visible = any or q == ""
	f.collapsed = _folded.has(title + "|" + str(md["key"])) if q == "" else false
	return f.visible


## A left click: a folder opens or closes, a row is put on (or switched).
static func _click(it: TreeItem, tree: Tree) -> void:
	var md = it.get_metadata(0)
	if not md is Dictionary:
		return
	if md.has("folder"):
		it.collapsed = not it.collapsed   # (item_collapsed keeps it in _folded)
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
	if i >= 0 and _cfg().get("close_on_pick", false) and SDTMenu.instance != null:
		SDTMenu.instance.go_back.call_deferred()   # (after the list's own click handling)


# ---------------------------------------------------------------- the right-click menu

static func _menu(it: TreeItem, v: Control) -> void:
	var md = it.get_metadata(0)
	if not md is Dictionary:
		return
	if md.has("entry"):
		entry_menu(md["entry"], func(): _choose(it), _on(md["entry"]), _toggles(), v)
	elif md.has("folder") and not md["mods"].is_empty():
		_folder_menu(md, v)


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
	var ids: Array = []
	var sub := _targets_menu(here, auto, ids, ModCatalog.targets_for(e))
	if auto != "":
		pop.add_submenu_node_item("Move to", sub, 2)
		sub.id_pressed.connect(func(i: int): _move([[e, ids[i]]], e["title"], v))
	else:
		sub.free()
	if e.get("moved", false) and auto != "":
		pop.add_separator()
		pop.add_item("Back to automatic (%s)" % ModCatalog.target_label(auto), 3)
	pop.id_pressed.connect(func(id: int):
		if id == 1:
			wear.call()
		elif id == 3:
			_move([[e, auto]], e["title"], v))
	_popup(pop)


## A folder's menu: move all its mods (its subfolders' too) to another list, or all its moved ones back.
static func _folder_menu(md: Dictionary, v: Control) -> void:
	var cat = g.modCatalog
	if cat == null or SDTMenu.instance == null:
		return
	var movable: Array = md["mods"].filter(func(e): return cat.auto_id(e) != "")
	var moved: Array = movable.filter(func(e): return e.get("moved", false))
	var pop := PopupMenu.new()
	pop.add_item(str(md["folder"]).to_upper())
	pop.set_item_disabled(0, true)
	var n: int = md["mods"].size()
	pop.add_separator("%d mod%s" % [n, "" if n == 1 else "s"])
	if movable.is_empty():
		pop.add_item("These mods cannot move")
		pop.set_item_disabled(pop.item_count - 1, true)
	else:
		var ids: Array = []
		var sub := _targets_menu(cat.list_id(movable[0]), "", ids, ModCatalog.targets_for(movable[0]))
		var what := "all %d" % movable.size() if movable.size() > 1 else "it"
		pop.add_submenu_node_item("Move %s to" % what, sub, 2)
		sub.id_pressed.connect(func(i: int):
			_move(movable.map(func(e): return [e, ids[i]]), _mods_text(movable.size()), v))
	if not moved.is_empty():
		pop.add_separator()
		pop.add_item("Back to automatic (%d moved)" % moved.size(), 3)
		pop.id_pressed.connect(func(id: int):
			if id == 3:
				_move(moved.map(func(e): return [e, cat.auto_id(e)]), _mods_text(moved.size()), v, true))
	_popup(pop)


static func _mods_text(n: int) -> String:
	return "%d mod%s" % [n, "" if n == 1 else "s"]


## The "Move to" submenu: the lists of targets (ModCatalog.targets_for) there are now; ids gets each item's list id.
## here: disabled.
static func _targets_menu(here: String, auto: String, ids: Array, targets: Array) -> PopupMenu:
	var cat = g.modCatalog
	var sub := PopupMenu.new()
	for t in targets:
		if cat.target(t[0]) == null:
			continue
		sub.add_item(t[1] + ("  (here)" if t[0] == here else "  (automatic)" if t[0] == auto else ""), ids.size())
		if t[0] == here:
			sub.set_item_disabled(sub.get_item_index(ids.size()), true)
		ids.append(t[0])
	return sub


static func _popup(pop: PopupMenu) -> void:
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


## Moves [[entry, list id], ...] (ModCatalog.move_many), then shows the page's Undo line. what: the mod's name or
## "12 mods"; back: they went back to automatic.
static func _move(moves: Array, what: String, v: Control, back := false) -> void:
	var done: Array = g.modCatalog.move_many(moves)
	if v == null or not is_instance_valid(v) or done.is_empty():
		return
	var st: Dictionary = v.get_meta("state")
	st["undo"] = done
	var undo: Control = v.get_child(1)
	(undo.get_child(0) as Label).text = ("%s moved back." % what) if back else ("%s moved to %s." % [what,
		ModCatalog.target_label(moves[0][1])])
	undo.visible = true
	var serial: int = st["undo_serial"] + 1
	st["undo_serial"] = serial
	Flash.get_tree().create_timer(8.0, true).timeout.connect(func():
		if is_instance_valid(undo) and st["undo_serial"] == serial:
			undo.visible = false)
