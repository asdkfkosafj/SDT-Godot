class_name MenuCharacters
extends RefCounted
## Port addition (not in the original game): the character list of the new menu (SDTMenu), read from the character
## list (g.characterList: the game's characters, then stored ones, in the player's order) and selected through it,
## so C / X and stored characters keep working the same way. Storing goes through g.characterStore.


const FIRST_CHARACTER := 0   # the game's first character stays when the others are hidden


static func _list() -> CharacterList:
	return g.characterList


static func names() -> Array:
	var m := _list()
	var out: Array = []
	for e in m.entries:
		out.append(m.charNames[e.baseCharID] if e.isBaseChar else e.customChar.charName)
	return out


## The selected character's position in names(), -1 for a custom (edited or loaded from a code) character.
static func index() -> int:
	var m := _list()
	return m.entries.find(m.selected) if m.selected != null else -1


static func select(i: int) -> void:
	var m := _list()
	if i < 0 or i >= m.entries.size():
		return
	m.triggerSelect(i)


## Puts on character i's clothes only (the classic Select... costume button).
static func load_costume(i: int) -> void:
	var m := _list()
	if i < 0 or i >= m.entries.size():
		return
	CharacterCode.onlyLoadCostume = true
	m.triggerSelect(i)
	CharacterCode.onlyLoadCostume = false


## Whether the game's own characters are hidden (Characters panel).
static func hiding() -> bool:
	return bool(PortSettings.get_value("characters", "hide_defaults", false))


static func set_hiding(on: bool) -> void:
	PortSettings.set_value("characters", "hide_defaults", on)


## Whether character i is left out of the lists and of C / X.
static func hidden(i: int) -> bool:
	var e = _list().entries[i]
	return hiding() and e.isBaseChar and e.baseCharID != FIRST_CHARACTER


## The positions in names() of the characters not hidden.
static func shown() -> Array:
	return range(count()).filter(func(i): return not hidden(i))


static func shown_names() -> Array:
	var all := names()
	return shown().map(func(i): return all[i])


## The selected character's position in shown_names(), -1 for a custom or hidden one.
static func shown_index() -> int:
	return shown().find(index())


static func select_shown(i: int) -> void:
	var list := shown()
	if i >= 0 and i < list.size():
		select(list[i])


static func count() -> int:
	return _list().entries.size()


## Whether character i has clothes to put on alone (the classic list has no costume button on the others).
static func has_clothes(i: int) -> bool:
	var e = _list().entries[i]
	return not e.isBaseChar or g.characterControl.characters[e.baseCharID].defaultCostume != ""


## Character i's stored character, null for one of the game's own.
static func stored(i: int) -> CustomCharacter:
	var e = _list().entries[i]
	return null if e.isBaseChar else e.customChar


static var _art := {}   # the game's characters' pictures, by name (_thumbnail)


## Character i's picture: a stored one's shot, for the game's own the art of the original list's thumbnail.
static func picture(i: int) -> Texture2D:
	var e = _list().entries[i]
	if not e.isBaseChar:
		return e.customChar.charShot.get_texture() if e.customChar.haveCharShot else null
	var n: String = _list().charNames[e.baseCharID]
	if not _art.has(n):
		_art[n] = _thumbnail(n)
	return _art[n]


## The original list's thumbnail of the game's character `n`, read from the game's library without building it: the
## "thumb" clip of obj.CharacterMenuItem has a frame per character name, with her picture's shape on it.
static func _thumbnail(n: String) -> Texture2D:
	var found := Flash.find_class_symbol("obj.CharacterMenuItem")
	if found.is_empty():
		return null
	var lib: FlashLibrary = found[0]
	var thumb := {}
	for p in lib.get_char(found[1]).get("places", []):
		if p.get("n") == "thumb":
			thumb = lib.get_char(int(p["c"]))
	var f = thumb.get("labels", {}).get(n)
	if f == null:
		return null
	for e in thumb["frames"][int(f)]:   # [depth, place index, ...]
		var shape := lib.get_char(int(thumb["places"][int(e[1])]["c"]))
		if shape.has("img"):
			return lib.get_texture(shape["img"])
	return null


## The classic name field's characters only (a-z A-Z 0-9 and spaces).
static func clean_name(s: String) -> String:
	return RegEx.create_from_string("[^a-zA-Z0-9 ]").sub(s, "", true).strip_edges()


## Stores her current look as a new character and selects it. False: a mod has no file (missing_paths()).
static func save_new(n: String) -> bool:
	var cs := g.characterStore
	cs.setEditing(false)
	_prepare(cs)
	if not cs.allPathsFound:
		return false
	cs.charName = n
	cs.store()
	return true


## Gives a stored character her current look, mods, dialogue and picture. False: a mod has no file.
static func update(c: CustomCharacter) -> bool:
	var cs := g.characterStore
	if not c.haveCharShot:
		c.giveCharShot(g.generateCharacterShot())
	cs.setEditing(true, c)
	_prepare(cs)
	var ok: bool = cs.allPathsFound
	if ok:
		cs.store()
	cs.setEditing(false)
	return ok


static func _prepare(cs: CharacterStore) -> void:
	cs.setupChar(CharacterCode.make(false))
	cs.populateMods()


## The mods she wears whose file is not known (CharacterStore.ModPath; after save_new / update failed).
static func missing_paths() -> Array:
	return g.characterStore.paths.filter(func(p): return not p.pathOkay)


static func try_path(p: CharacterStore.ModPath, path: String) -> void:
	p.try_path(path)


static func rename(c: CustomCharacter, n: String) -> void:
	c.charName = n
	g.saveData.saveCustomChar(c.ID)


static func delete(c: CustomCharacter) -> void:
	var m := _list()
	m.deleteChar(c)
	m.saveOrder()   # the saved order is ignored at the next start when its length is wrong


## Moves character `from` to position `to`, as dragging it in the original list did.
static func move(from: int, to: int) -> void:
	_list().move(from, to)


## A list of characters to take the clothes from.
static func choose_costume() -> void:
	if SDTMenu.instance == null:
		return
	var pop := PopupPanel.new()
	var v := VBoxContainer.new()
	var l := Label.new()
	l.text = "Wear the clothes of:"
	v.add_child(l)
	var list := ItemList.new()
	list.custom_minimum_size = Vector2(170, 260)
	list.add_theme_stylebox_override("panel", MenuTheme.box(MenuTheme.FIELD, MenuTheme.LINE, 4, 3, 3))
	list.add_theme_stylebox_override("hovered", MenuTheme.box(MenuTheme.CARD, Color(0, 0, 0, 0), 3, 3, 1))
	list.add_theme_stylebox_override("selected", MenuTheme.box(MenuTheme.ACCENT, Color(0, 0, 0, 0), 3, 3, 1))
	list.add_theme_stylebox_override("selected_focus", MenuTheme.box(MenuTheme.ACCENT, Color(0, 0, 0, 0), 3, 3, 1))
	list.add_theme_color_override("font_selected_color", MenuTheme.INK)
	for n in names():
		list.add_item(n)
	# (ItemList reports a wheel turn over an item as a click on it: left clicks only)
	list.item_clicked.connect(func(i: int, _p, b: int):
		if b == MOUSE_BUTTON_LEFT:
			load_costume(i)
			pop.hide())
	v.add_child(list)
	pop.add_child(v)
	pop.popup_hide.connect(func(): SDTMenu.open_popups -= 1; pop.queue_free())
	SDTMenu.instance.add_popup(pop)
	SDTMenu.open_popups += 1
	var vp := SDTMenu.instance.get_viewport().get_visible_rect().size
	var x := 8.0 if not SDTMenu.on_left() else SDTMenu.WIDTH + 8.0
	if not SDTMenu.on_left():
		x = vp.x - SDTMenu.WIDTH - 190
	pop.popup(Rect2i(Vector2i(int(x), 40), Vector2i(0, 0)))
