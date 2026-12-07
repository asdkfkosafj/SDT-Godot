class_name CharacterBackups
extends RefCounted
## The stored characters' backup file (CustomChars.sdt: an AMF3 Array, as Flash's ByteArray.writeObject wrote it)
## and, as a port extension, a Flash save (ChoIrrumatio.sol) read as one. Loading adds the characters to the list,
## or replaces it (g.overwriteCharList). Was the classic Modding tab's Save / Load backup.

static var _file: FlashFileReference = null
static var _browsing := false
static var _saving := false


## Whether a backup file dialog is open.
static func busy() -> bool:
	return _browsing or _saving


## Saves every stored character and the list order to a file the player names.
static func saveFile() -> void:
	_fileRef()
	var out := []
	for c in g.storedChars:
		out.append(c.saveFileObject())
	out.append(g.characterList.getCharOrderObject())
	_file.save(AMF3.encode(out), "CustomChars.sdt")
	_saving = true
	_browsing = false


## Loads a backup file (or a Flash save) the player picks.
static func browseFile() -> void:
	_fileRef()
	_browsing = true
	_saving = false
	_file.browse()


static func _fileRef() -> void:
	if _file != null:
		return
	_file = FlashFileReference.new()
	_file.start_dir = Flash.mods_dir("Characters")
	_file.addEventListener(FlashEvent.SELECT, func(_e = null):
		if _browsing:
			_file.load())
	_file.addEventListener(FlashEvent.COMPLETE, func(_e = null):
		if _browsing:
			_browsing = false
			_loaded(_file.data, _file._path)
		elif _saving:
			_saving = false)
	_file.addEventListener(FlashEvent.CANCEL, func(_e = null):
		_browsing = false
		_saving = false)


## Adds (or puts in place of the list) the characters of a backup file or a Flash save at path.
static func importFile(path: String) -> bool:
	return _loaded(FileAccess.get_file_as_bytes(path), path)


static func _loaded(bytes: PackedByteArray, path: String) -> bool:
	var chars = fromSol(bytes, path) if bytes.size() > 1 and bytes[0] == 0x00 and bytes[1] == 0xBF else AMF3.decode(bytes)
	if AMF3.lastError != "" or not chars is Array:
		g.showError("Error loading character file.")
		return false
	addCharacters(chars)
	return true


## Port extension: the saved characters of a Flash save (ChoIrrumatio.sol from SDT / the Loader, with thumbnails
## from ChoIrrumatio_thumbs.sol next to it) as backup-file entries; null if it has none.
static func fromSol(bytes: PackedByteArray, path: String):
	var data = AMF3.decode_sol(bytes)
	if data == null:
		return null
	if data.get("customCharNames") == null:
		# e.g. ChoIrrumatio_thumbs.sol or another game's save: not an error-free empty list, which "overwrite
		# list" would turn into deleting every stored character
		AMF3.lastError = "No saved characters in this file"
		return null
	var names := _solList(data.get("customCharNames"))
	var datas := _solList(data.get("customCharData"))
	var dialogues := _solList(data.get("customCharDialogue"))
	var shots = null
	var thumbs := path.get_base_dir().path_join("ChoIrrumatio_thumbs.sol")
	if path != "" and FileAccess.file_exists(thumbs):
		var t = AMF3.decode_sol(FileAccess.get_file_as_bytes(thumbs))
		if t != null:
			shots = _solList(t.get("customCharShots"))
		AMF3.lastError = ""
	var out := []
	for i in names.size():
		if names[i] == null:
			continue
		var o := {"charName": str(names[i]), "charData": str(datas[i]) if i < datas.size() and datas[i] != null else ""}
		if i < dialogues.size() and dialogues[i] != null:
			o["dialogue"] = dialogues[i]
		if shots is Array and i < shots.size() and shots[i] is PackedByteArray:
			o["shotBytes"] = shots[i]
		out.append(o)
	if data.get("baseCharOrder") != null and data.get("customCharOrder") != null:
		out.append({"charName": "", "baseCharOrder": _solList(data["baseCharOrder"]),
			"customCharOrder": _solList(data["customCharOrder"])})
	return out


## Flash arrays with gaps decode as Dictionaries (index -> value); turn them back into Arrays.
static func _solList(v) -> Array:
	if v is Array:
		return v
	var out := []
	if v is Dictionary:
		for k in v:
			var s := str(k)
			if s.is_valid_int() and int(s) >= 0:
				var i := int(s)
				if i >= out.size():
					out.resize(i + 1)
				out[i] = v[k]
	return out


## Adds backup-file entries ({charName, charData, dialogue?, shotBytes?}, and one {baseCharOrder, customCharOrder})
## to the stored characters, or puts them in place of the list (g.overwriteCharList).
static func addCharacters(list: Array) -> void:
	var cm = g.characterList
	if g.overwriteCharList:
		cm.clearStoredChars()
	var chars := []
	var baseOrder = []
	var customOrder = []
	for e in list:
		if not e is Dictionary:
			continue
		# (get: the list order entry has no charName, AS3 read it as undefined)
		if e.get("charName"):
			# port: adding to the list skips characters it has already (same name and code), so loading a file twice
			# (or importing from the Loader again) does not double them
			var data := str(e.get("charData", ""))
			if not g.overwriteCharList and g.storedChars.any(func(c): return c.charName == str(e.charName) \
					and c.charData == data):
				continue
			var c := {"name": e.charName, "data": data, "shotBytes": e.get("shotBytes")}
			if e.get("dialogue") != null:
				c["dialogue"] = e["dialogue"]
			chars.append(c)
		elif e.get("baseCharOrder"):
			baseOrder = e["baseCharOrder"]
			customOrder = e.get("customCharOrder", [])
	cm.loadCustomChars(chars)
	if baseOrder and customOrder:
		cm.updateCharOrder(baseOrder, customOrder)
		cm.saveOrder()
