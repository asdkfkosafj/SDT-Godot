class_name CharacterList
extends RefCounted
## The character list: the game's characters and the stored ones (g.storedChars) in the player's order, and which
## of them she is. The model part of the original obj.CharacterMenu (its thumbnail strip with search, dragging and
## scrolling was the classic menu's); the new menu shows it through MenuCharacters, C / X step through it.
## g.characterList.


## One character of the list: one of the game's (baseCharID) or a stored one (customChar).
class Entry:
	var isBaseChar := true
	var baseCharID: int = 0
	var customChar: CustomCharacter

	func _init(base_id: int, c: CustomCharacter = null) -> void:
		isBaseChar = c == null
		baseCharID = base_id
		customChar = c


var charNames: Array              # the game's characters' names (CharacterControl.getCharacterList)
var entries: Array = []           # Entry, in the player's order
var selected: Entry = null        # null: her look is none of the list's (edited, loaded from a code)
var lastSelectedID: int = 0       # position of the last character chosen (C / X go on from there)
var baseLength: int = 0
var baseCharOrder: Array = []     # the game's characters' positions, by id (saved: baseCharOrder)


func _init() -> void:
	charNames = g.characterControl.getCharacterList()


func instanceBaseChars(names: Array) -> void:
	baseLength = names.size()
	entries = []
	for i in baseLength:
		entries.append(Entry.new(i))
		SaveData._setAt(baseCharOrder, i, i)


## The entry of stored character c.
func entry_of(c: CustomCharacter) -> Entry:
	for e in entries:
		if not e.isBaseChar and e.customChar == c:
			return e
	return null


## Adds a stored character at the end of the list (doSelect: she is it now; save: into the save file).
func storeChar(c: CustomCharacter, doSelect: bool = true, save: bool = true) -> void:
	g.storedChars.append(c)
	c.ID = g.storedChars.size() - 1
	c.menuPosition = entries.size()
	entries.append(Entry.new(-1, c))
	if doSelect:
		select(c.ID, false, true)
	if save:
		g.saveData.saveCustomChar(c.ID)


## A stored character got a new look: she wears it, and it is saved.
func updateChar(c: CustomCharacter) -> void:
	g.characterControl.loadStoredChar(c.ID)
	g.saveData.saveCustomChar(c.ID)


func deleteChar(c: CustomCharacter) -> void:
	var e := entry_of(c)
	if e != null:
		if e == selected:
			selected = null
		entries.erase(e)
	g.storedChars.remove_at(c.ID)
	for i in range(c.ID, g.storedChars.size()):
		g.storedChars[i].ID -= 1
	if selected != null:
		lastSelectedID = entries.find(selected)
	g.saveData.deleteStoredChar(c.ID)


func clearStoredChars() -> void:
	entries = entries.filter(func(e): return e.isBaseChar)
	if selected != null and not selected.isBaseChar:
		selected = null
	g.storedChars = []
	# C / X go on from the same place, which may now be past the end of the list
	lastSelectedID = entries.find(selected) if selected != null else mini(lastSelectedID, entries.size() - 1)


## Adds stored characters from the save or a backup file ({name, data, dialogue?, shotBytes?}); save: the stored
## characters are written to the save file again.
func loadCustomChars(list: Array, save: bool = true) -> void:
	for o in list:
		var c := CustomCharacter.new(str(o.get("name", "")), str(o.get("data", "")))
		if o.get("dialogue") != null:
			c.dialogue = str(o["dialogue"])
		var bytes = o.get("shotBytes")
		if bytes is PackedByteArray and bytes.size() > 0:
			var raw: PackedByteArray = bytes.decompress(70 * 60 * 4, FileAccess.COMPRESSION_DEFLATE)
			if raw.size() == 70 * 60 * 4:
				var bd := FlashBitmapData.new(70, 60)
				bd.setPixels(Rect2i(0, 0, 70, 60), raw)
				c.giveCharShot(bd)
		storeChar(c, false, false)
	if save:
		g.saveData.clearStoredChars()
		for i in g.storedChars.size():
			g.saveData.saveCustomChar(i)


## Puts the list in a saved order: the game's characters at baseOrder[id], the stored ones at customOrder[i]; the
## game's characters a saved order does not know go to the end of the game's part. An order with more of the
## game's characters than there are is ignored (as in the original).
func updateCharOrder(baseOrder: Array, customOrder = null) -> void:
	var n: int = g.storedChars.size()
	if customOrder is Array and n == customOrder.size():
		for i in n:
			g.storedChars[i].menuPosition = int(customOrder[i])
	if baseLength < baseOrder.size():
		return
	var pos := {}
	var extra: Array = []
	for e in entries:
		if e.isBaseChar:
			if e.baseCharID < baseOrder.size():
				pos[e] = int(baseOrder[e.baseCharID])
			else:
				extra.append(e)
		else:
			pos[e] = e.customChar.menuPosition
	for k in extra.size():
		pos[extra[k]] = baseLength - extra.size() + k + 1
	# (a stable sort: the original sorted the thumbnails by their x, equal ones in no set order)
	var at := {}
	for i in entries.size():
		at[entries[i]] = i
	entries.sort_custom(func(a, b): return pos[a] < pos[b] or (pos[a] == pos[b] and at[a] < at[b]))
	_note_order()
	if selected != null:
		lastSelectedID = entries.find(selected)


## The game's characters' positions and the stored ones' (menuPosition), from the list as it is.
func _note_order() -> void:
	for i in entries.size():
		if entries[i].isBaseChar:
			SaveData._setAt(baseCharOrder, entries[i].baseCharID, i)
		else:
			entries[i].customChar.menuPosition = i


func getCharOrderObject() -> Dictionary:
	var custom: Array = []
	for c in g.storedChars:
		custom.append(c.menuPosition)
	return {"baseCharOrder": baseCharOrder, "customCharOrder": custom}


## Saves the list's order.
func saveOrder() -> void:
	_note_order()
	g.saveData.saveCharacterListOrder(baseCharOrder)


## Moves the character at `from` to position `to` (the classic list's dragging), saved.
func move(from: int, to: int) -> void:
	if from == to or from < 0 or to < 0 or from >= entries.size() or to >= entries.size():
		return
	var e = entries[from]
	entries.remove_at(from)
	entries.insert(to, e)
	saveOrder()
	if selected != null:
		lastSelectedID = entries.find(selected)


## Marks the character she is: the game's character id, or stored character id (stored); custom: none of them.
func select(id: int, custom: bool = false, stored: bool = false) -> void:
	if custom:
		selected = null
		return
	var idx := 0
	for i in entries.size():
		var e: Entry = entries[i]
		if (stored and not e.isBaseChar and e.customChar == g.storedChars[id]) \
				or (not stored and e.isBaseChar and e.baseCharID == id):
			idx = i
			break
	lastSelectedID = idx
	selected = entries[idx]


## C: the next character (the hidden ones skipped).
func selectNextCharacter() -> void:
	for _i in entries.size():
		lastSelectedID += 1
		if lastSelectedID >= entries.size():
			lastSelectedID = 0
		if not MenuCharacters.hidden(lastSelectedID):   # port: the new menu can hide the game's characters
			break
	triggerSelect(lastSelectedID)


## X: the previous character.
func selectPrevCharacter() -> void:
	for _i in entries.size():
		if lastSelectedID > 0:
			lastSelectedID = mini(lastSelectedID, entries.size()) - 1   # (past the end after a stored one went)
		else:
			lastSelectedID = entries.size() - 1
		if not MenuCharacters.hidden(lastSelectedID):
			break
	triggerSelect(lastSelectedID)


## She becomes the character at position i.
func triggerSelect(i: int) -> void:
	var e: Entry = entries[i]
	if e.isBaseChar:
		g.customElementLoader.cancelLoading()
		g.characterControl.setChar(e.baseCharID)
	else:
		g.characterControl.loadStoredChar(e.customChar.ID)
