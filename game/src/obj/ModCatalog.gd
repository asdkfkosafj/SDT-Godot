class_name ModCatalog
extends RefCounted
## Port extension (not in the original game): mods in Mods/Clothing and Mods/Hair are found automatically and each
## item they register becomes an option in its costume picker (or the hair picker), after the built-in options.
## Items of one mod that go to the same picker form one option (a hairstyle's parts, a gag's front and back); a
## mod's items for several costume pickers are one option too, in one of them (SLOT_ORDER).
## Choosing one applies those items exactly like loading the mod does (CustomElementLoader.parseMod), with the
## package saved as "<path>|<item>+<item>..." so saved characters restore just them. A pack's character preset
## (charData) and dialogue are not applied.
##
## New mods are converted on a worker thread and inspected once (which items, their types and slots); the result is
## cached next to the conversion (catalog.json), so later startups only read small files.
##
## Names: a character code names a costume or hair by its picker name (g.dataName). Codes from the Loader name mod
## items the way MoreClothing listed them, so a name the game does not know is looked up here (find_named): an
## entry answers to its mod's name, its file name, and the name a names.txt in its folder gives it. names.txt lines:
## "<file> = <name>" or "<file> = <name> > <slot>" (the slot's picker shows it instead, e.g. "> earring" for an
## earring made as a hair accessory; "> body": MoreClothing's body slot, the "Body pieces" list in Clothes, where
## several can be on); "#" starts a comment.
##
## Order: every list is sorted by folder, then by name (_insert_sorted). The player can move an entry to another list
## (the mod lists' right-click "Move to", ModPickList): kept in port.cfg, applied when the entries are made
## (_apply_moves). A moved mod is still the same mod: its art goes where its own type puts it.
const BODY_LIST := "body"
## Mods of body parts only (thighs, torso and breast mods): the "Body mods" list in Her > Body. A body part that
## comes with clothing stays a companion of the clothing's picker entry.
const BODY_MODS_LIST := "bodymods"
## Loader code mods (no items: a MainTimeline whose initl(loader) does it all, e.g. his penis art): Mods > Loader
## code mods, switches. Their code runs with the Loader stand-in (FlashLoaderStandIn); what it puts into the game
## (loadManual) is the package's items, of CODE_TYPE. They stay on across characters (kept in port.cfg).
const CODE_LIST := "loadercode"
## Lists a Loader code mod can be moved to (right-click "Move to"), shown in her, his and the scene's menus when
## they have mods. Code mods move only between CODE_TARGETS, other mods only between MOVE_TARGETS.
const CODE_HER_LIST := "loadercode_her"
const CODE_HIM_LIST := "loadercode_him"
const CODE_SCENE_LIST := "loadercode_scene"
const CODE_TARGETS := [[CODE_LIST, "Mods: Code mods"], [CODE_HER_LIST, "Her: Code mods"],
	[CODE_HIM_LIST, "Him: Code mods"], [CODE_SCENE_LIST, "Scene: Code mods"]]
const CODE_TYPE := "LoaderCode"
const CODE_CFG := "mod_menus"
## Clothes > Head and neck > Leash: dynamic hair strands hanging from her collar (is_leash). One at a time.
const LEASH_LIST := "leash"

const SCAN_FOLDERS := ["Clothing", "Hair", "Backgrounds", "Voices", "Dialogue"]
const VoicePack := preload("res://src/ext/voices/voice_pack.gd")
const MOD_EXTENSIONS := ["swf", "mod"]   # .mod: a SWF under the Loader's other name for mods
const IMAGE_EXTENSIONS := ["png", "jpg", "jpeg", "gif", "bmp"]
const CATALOG_VERSION := 4   # 2: misspelt mod types normalised (CustomElementLoader.normalModType); 3: leashes;
							 # 4: dynamic hair with a modTypeReplacer listed as that type, package constants read
const HAIR_TYPES := [ModTypes.HAIR, ModTypes.DYNAMIC_HAIR]
## A mod with pieces for several costume slots (a vest with its shirt, sleeves and collar) is one option, in the
## first of these slots it has a piece for; its other pieces go on and off with it.
const SLOT_ORDER := ["costumeovertop", "costumetop", "costumebottoms", "costumebra", "costumepanties",
	"costumelegwear", "costumelegwearb", "costumearmwear", "costumefootwear", "costumeheadwear", "haircostume",
	"costumecollar", "costumecuffs", "costumeanklecuffs", "costumegag", "costumeeyewear"]

## Entries: {path, items: Array[int], title, modTypes: Array[String], helper (costume pickers only)}
var entries: Array = []
var hair_entries: Array = []
var bg_entries: Array = []
## Lists extensions add for their mod types (add_picker): mod type -> list key; key -> entries (one per mod, all its
## items of those types). Shown as on / off switches, so several can be on (ExtraMod's face and eye mods stack).
var picker_types: Dictionary = {}
var picker_entries: Dictionary = {}
## List key -> list key (merge_pickers): a mod with items for both lists gets one entry, in the second. Keys:
## add_picker lists, "hair", "bg", or COSTUME (any clothes picker).
var picker_merge: Dictionary = {}
const COSTUME := "*costume"
## Voices made for the Loader mod audioreplacer (VoicePack.swf_info, with "dir" and "path"), for the voices extension
var voices: Array = []
## Mods that hold only dialogue, for the dialogue list (Dialogue.choices): {"path" (full), "voiced"}
var dialogues: Array = []
var _seen: Array = []         # [path, catalog] of every mod looked at, for lists added later
## Loader code mods an extension ported (port_code): lower-case modName -> the full path of its file ("" until the
## scan finds it)
var _ported: Dictionary = {}
var _queue: Array = []        # paths still to inspect
var _converting: Dictionary = {}  # cache dir -> [path, bytes] (the conversion runs in FlashSwfMod)
## New mods handed to the converter at once (it runs FlashSwfMod.converter_threads of them, her mods first)
var _slots: int = FlashSwfMod.converter_threads + 1
var _waiting: Array = []          # [path, cache dir] of new mods waiting for a free conversion slot
## Converted mods without a current catalog, read on a thread (FlashSwfMod.preload_async: their library.json and
## pictures, 100-650 ms on the main thread for a big face mod) before their inspection: [path, cache dir, bytes]
var _reading: Array = []
## Converted mods waiting for a free read slot: [path, cache dir] (their file is read again when their turn comes, not
## kept: after a converter change that is most of the collection)
var _read_waiting: Array = []
## Main-thread time per tick for reading cached catalogs (the file read and hash of each .swf are most of it)
const TICK_BUDGET_US := 3000
var _busy := false
var _names: Dictionary = {}   # lower-case file path -> [name, slot] from names.txt
var _scanned := false         # every mod has been looked at
var _wanted: Array = []       # [picker, name, callback] asked for before the scan finished (find_named)
var _known: Dictionary = {}   # lower-case paths of the files scanned, so rescan() only adds new ones
var _total := 0               # .swf files queued by the current scan (the loading notice's count)
var _notice: Node = null      # the "Loading mods" notice (mod_load_notice.gd) while a scan runs


func start() -> void:
	picker_entries[BODY_LIST] = []
	picker_entries[BODY_MODS_LIST] = []
	picker_entries[LEASH_LIST] = []
	for t in CODE_TARGETS:
		picker_entries[t[0]] = []
	picker_types[ModTypes.LEASH] = LEASH_LIST
	for sub in SCAN_FOLDERS:
		_scan(Flash.mods_dir(sub))
	Flash.add_enter_frame(self, _tick)
	_show_notice()
	# MoreClothing's extra body slot (Loader codes): the mod is put on; saving writes it as the port's own mod field
	CharCode.add_field("moreclothingbody", "port", _no_field, _load_body_slot)
	CharCode.add_field("bodyColours", "port", _body_colours_field, _load_body_colours,
		func(_l): _load_body_colours("", _l), true)


## Port: the colours of the worn body pieces (the Body pieces list in Clothes): the mod's lower-case file name ->
## {"rgbFill": {r, g, b, a}, "rgbFill2": ...} (a file name, so a character code carries no folders). Their rgbFill / rgbFill2
## parts get them as a clothes slot colours its pieces (an offset of the art's colour,
## CharacterElementHelper.defaultFillFunction), and keep them: the part is marked (meta colourLock), and neither the
## slot whose layer it is drawn in nor the mod's own code (an armband in the Armwear colour) colours it then. None set
## leaves the part to them. Saved per character.
var body_colours: Dictionary = {}
var _swatches: Array = []
var _swatches_tick := -1


## The colours the menu offers for the worn body pieces, once a frame (not a tick: the open menu pauses the game's
## ticks): [label, get, set] (get returns the colour, set takes a {r, g, b, a}), one for each fill a piece has parts of.
func body_swatches() -> Array:
	if _swatches_tick == Engine.get_process_frames():
		return _swatches
	_swatches_tick = Engine.get_process_frames()
	_swatches = []
	for e in picker_entries.get(BODY_LIST, []):
		if not is_applied(e):
			continue
		var k := _body_key(e["path"])
		for f in [["rgbFill", " colour"], ["rgbFill2", " second colour"]]:
			if not _body_parts(k, f[0]).is_empty():
				var fill: String = f[0]
				_swatches.append([e["title"] + f[1], body_colour.bind(e, fill),
					func(c: Dictionary): set_body_colour(e, fill, c)])
	return _swatches


## The colour of fill ("rgbFill" / "rgbFill2") on the body pieces of `e`; when none is set, the one their first such
## part has (the colour of the slot it is drawn in, or none: black).
func body_colour(e: Dictionary, fill: String) -> Dictionary:
	var k := _body_key(e["path"])
	if body_colours.get(k, {}).has(fill):
		return body_colours[k][fill]
	var parts := _body_parts(k, fill)
	var ct: FlashColorTransform = parts[0].colorTransform if not parts.is_empty() else FlashColorTransform.new()
	return {"r": clampi(roundi(ct.redOffset), 0, 255), "g": clampi(roundi(ct.greenOffset), 0, 255),
		"b": clampi(roundi(ct.blueOffset), 0, 255), "a": ct.alphaMultiplier}


func set_body_colour(e: Dictionary, fill: String, c: Dictionary) -> void:
	var k := _body_key(e["path"])
	if not body_colours.has(k):
		body_colours[k] = {}
	body_colours[k][fill] = c.duplicate()
	_colour_body(k)


static func _body_key(path: String) -> String:
	return path.get_file().to_lower()


## Puts the colours set for the mod file `key` (_body_key) on its placed pieces.
func _colour_body(key: String) -> void:
	var cs: Dictionary = body_colours.get(key, {})
	for fill in cs:
		var c: Dictionary = cs[fill]
		var ct := FlashColorTransform.new(1, 1, 1, c["a"], c["r"], c["g"], c["b"])
		for part in _body_parts(key, fill):
			part.set_meta(&"colourLock", true)
			part.colorTransform = ct


## The parts named `fill` in the placed pieces of the Body pieces entries of the mod file `key` (_body_key): matched
## by their full path, so a mod of the same file name from another folder (worn in a slot) is not taken.
func _body_parts(key: String, fill: String) -> Array:
	var out: Array = []
	var cel = g.customElementLoader
	if cel == null:
		return out
	var paths: Array = []
	for e in picker_entries.get(BODY_LIST, []):
		if _body_key(e["path"]) == key:
			paths.append(e["path"])
	if paths.is_empty():
		return out
	for lm in cel.instancedModElements:
		if not lm.active or lm.sourcePackage == null:
			continue
		var p: String = lm.sourcePackage.filePath.get_slice("|", 0)
		if _body_key(p) == key and paths.any(func(x): return _same_path(p, x)):
			_fill_parts(lm.modElement, fill, out)
	return out


static func _fill_parts(mc, fill: String, out: Array) -> void:
	if not mc is FlashSprite or not is_instance_valid(mc):
		return
	for i in mc.numChildren:
		var c = mc.getChildAt(i)
		if c.flash_name == fill:
			out.append(c)
		_fill_parts(c, fill, out)


## "file=r|g|b|a/r|g|b|a,..." (the file name URI-encoded; a colour left empty is not set), for the worn pieces only.
func _body_colours_field():
	var out: Array = []
	for key in body_colours:
		if not picker_entries.get(BODY_LIST, []).any(func(e): return _body_key(e["path"]) == key and is_applied(e)):
			continue
		var fills: Array = []
		for fill in ["rgbFill", "rgbFill2"]:
			var c = body_colours[key].get(fill)
			fills.append("" if c == null else "%d|%d|%d|%s" % [c["r"], c["g"], c["b"], AS3.toString(g.sigRound(3, c["a"]))])
		out.append(key.uri_encode() + "=" + "/".join(PackedStringArray(fills)))
	return ",".join(out) if not out.is_empty() else null


func _load_body_colours(v: String, _load) -> void:
	for k in body_colours:   # (given back to the slots and the mods' code)
		for fill in body_colours[k]:
			for part in _body_parts(k, fill):
				part.remove_meta(&"colourLock")
	body_colours = {}
	for part in v.split(",", false):
		var kv := part.split("=")
		if kv.size() != 2:
			continue
		var key := kv[0].uri_decode().to_lower()
		var fills := kv[1].split("/")
		var cs := {}
		for i in mini(fills.size(), 2):
			var n := fills[i].split("|")
			if n.size() == 4:
				cs[["rgbFill", "rgbFill2"][i]] = {"r": clampi(n[0].to_int(), 0, 255), "g": clampi(n[1].to_int(), 0, 255),
					"b": clampi(n[2].to_int(), 0, 255), "a": clampf(n[3].to_float(), 0.0, 1.0)}
		if not cs.is_empty():
			body_colours[key] = cs
			_colour_body(key)


func _no_field():
	return null


func _load_body_slot(v: String, _load) -> void:
	if v != "" and v != "none":
		find_named(null, v, _apply_once)


func _apply_once(e: Dictionary) -> void:
	if not is_applied(e):
		apply(e)


func _scan(dir: String) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	if d.file_exists("names.txt"):
		_read_names(dir)
	for f in d.get_files():
		var ext := f.get_extension().to_lower()
		if _known.has(dir.path_join(f).to_lower()):
			continue
		_known[dir.path_join(f).to_lower()] = true
		if ext in MOD_EXTENSIONS:
			_queue.append(dir.path_join(f))
			_total += 1
		elif ext in IMAGE_EXTENSIONS and dir.begins_with(Flash.mods_dir("Backgrounds")):
			# background images: shown like the vanilla "Import background"
			var e := {"path": _relative(dir.path_join(f)), "image": true, "items": [], "modTypes": [],
				"title": f.get_basename().replace("_", " ").strip_edges(), "picker": "bg"}
			entries.append(e)
			_insert_sorted(bg_entries, e, "bg")
		elif ext in IMAGE_EXTENSIONS and dir.begins_with(Flash.mods_dir("Hair")):
			# image hairs: put on like the vanilla "Import hair" (CustomElementLoader.tryToLoadHairFile)
			var named: Array = _names.get(dir.path_join(f).to_lower(), ["", ""])
			var e := {"path": _relative(dir.path_join(f)), "image": true, "items": [], "modTypes": [],
				"title": named[0] if named[0] != "" else f.get_basename().replace("_", " ").strip_edges(), "picker": "hair",
				"names": [g.dataName(f.get_basename())] + ([g.dataName(named[0])] if named[0] != "" else []),
				"named": named[0] != ""}
			entries.append(e)
			_insert_sorted(hair_entries, e, "hair")
	for sub in d.get_directories():
		_scan(dir.path_join(sub))


## Each tick: mods with a cached catalog are read for up to TICK_BUDGET_US (a small file each, so a collection that was
## seen before is done in a few frames); new mods are converted on worker threads (two at a time) and then inspected
## on the main thread one per tick (their frame scripts must run to know what they contain), once they are read on a
## thread (_reading).
func _tick() -> void:
	for dir in _converting.keys():
		if not FlashSwfMod.converting(dir):
			var job: Array = _converting[dir]
			_converting.erase(dir)
			_read([job[0], dir, job[1]])
	for i in _reading.size():
		if not FlashSwfMod.preloading(_reading[i][1]):
			var job: Array = _reading.pop_at(i)
			_inspect(job[0], job[2])
			return
	while not _read_waiting.is_empty() and _reading.size() < _slots:
		var w: Array = _read_waiting.pop_front()
		_read([w[0], w[1], FileAccess.get_file_as_bytes(w[0])])
	while not _waiting.is_empty() and _converting.size() < _slots:
		_convert(_waiting.pop_front())
	var t0 := Time.get_ticks_usec()
	while not _queue.is_empty() and Time.get_ticks_usec() - t0 < TICK_BUDGET_US:
		if not _step(_queue.pop_front()):
			return
	if _queue.is_empty() and _waiting.is_empty():
		if _converting.is_empty() and _reading.is_empty() and _read_waiting.is_empty():
			Flash.remove_enter_frame(self, _tick)
			_sync_loaded()
			_scanned = true
			_total = 0
			_apply_remembered_code()
			for w in _wanted:
				find_named(w[0], w[1], w[2])
			_wanted.clear()


## Looks at one queued mod; false if it took a main-thread inspection (that tick's budget is spent).
func _step(path: String) -> bool:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return true
	var dir := FlashSwfMod.cache_root.path_join(FlashSwfMod._sha256(bytes))
	var cat := _read_catalog(dir)
	var cv := int(cat.get("converter", 0)) if not cat.is_empty() else 0
	# (a catalog without items from before Loader code mods were looked for is inspected again,
	# and one from before voices were)
	# and a mod with no items from before dialogue mods were listed)
	var complete: bool = not cat.get("items", []).is_empty() or (cat.has("voice")
		and (cat.has("dialogue") or cat.get("code", false) or not cat["voice"].is_empty()))
	if cv == FlashSwfMod.CONVERTER_VERSION and complete:
		_add(path, cat)
		return true
	if complete and FlashSwfMod.STILL_CURRENT.has(cv) and FlashSwfMod.is_converted(dir):
		# by an older converter whose change does not touch this mod (FlashSwfMod.STILL_CURRENT): only stamped
		cat["converter"] = FlashSwfMod.CONVERTER_VERSION
		_write_catalog(dir, cat)
		_add(path, cat)
		return true
	# a catalog from an older converter counts as none. A current conversion (e.g. one converted at start for her
	# character) is only read again; an old one is converted again like a new mod, and convert_swf deletes it first
	# on the converter thread (thousands of files: seconds on the main thread). Not deleted here: it can be loaded.
	if FlashSwfMod.is_converted(dir):
		if _reading.size() >= _slots:
			# (a thread each: not a hundred at once after a converter change. Not queued again: the file would be read
			# and hashed again every tick until a slot is free.)
			_read_waiting.append([path, dir])
			return true
		_read([path, dir, bytes])
		return true
	if _converting.size() < _slots:
		_convert([path, dir], bytes)
	else:
		_waiting.append([path, dir])   # not its bytes: a large new collection would hold them all in memory
	return true


## Starts reading a converted mod on a thread; it is inspected when that is done (in headless runs at once: no thread).
func _read(job: Array) -> void:
	FlashSwfMod.preload_async(job[1], job[0])
	_reading.append(job)


func _convert(job: Array, bytes := PackedByteArray()) -> void:
	if bytes.is_empty():
		bytes = FileAccess.get_file_as_bytes(job[0])
	if bytes.is_empty():
		return
	if not FlashSwfMod.async_conversion:
		_inspect(job[0], bytes)   # converts it (headless runs: tests repeat exactly)
		return
	_converting[FlashSwfMod.convert_async(bytes, job[0])] = [job[0], bytes]


## The game quits: mods still converting on worker threads stop and are waited for (a worker thread still running
## GDScript while the engine shuts down crashes it).
func shutdown() -> void:
	FlashSwfMod.stop_all()
	_converting.clear()
	_reading.clear()
	_read_waiting.clear()
	_waiting.clear()
	_queue.clear()


## What the loading notice shows: {finished (nothing left to show), scanned, done, total, converting: file names,
## pending: [title, start msec] of the mods put on that wait for their conversion}.
func progress() -> Dictionary:
	var names: Array = FlashSwfMod.converting_names()
	var pending: Array = []
	for k in _pending:
		if FlashSwfMod.converting(_pending[k][1]):   # (not the ones only being read: a frame or a few)
			pending.append([_pending[k][0]["title"], _pending[k][2]])
	return {"finished": _scanned and _pending.is_empty(), "scanned": _scanned,
		"done": _total - _queue.size() - _waiting.size() - _converting.size() - _reading.size() \
			- _read_waiting.size(), "total": _total,
		"converting": names,
		"pending": pending}


## Whether the entry was put on and waits for its mod's conversion (the lists say "converting...").
func is_converting(e: Dictionary) -> bool:
	return not _pending.is_empty() and _pending.has(_pending_key(e)) \
		and FlashSwfMod.converting(_pending[_pending_key(e)][1])


func has_converting() -> bool:
	return not _pending.is_empty() and _pending.values().any(func(p): return FlashSwfMod.converting(p[1]))


## Puts up the loading notice: for the scan just started (it shows itself only if the scan takes a while), or
## (always) for a mod put on that converts first, or for the old mods converted again in the background.
func _show_notice(always := false) -> void:
	if (_total == 0 and not always) or (_notice != null and is_instance_valid(_notice)):
		return
	_notice = preload("res://src/menu/mod_load_notice.gd").new()
	_notice.name = "ModLoadNotice"   # named: an auto-generated name would shift the numbering of the game's nodes
	_notice.catalog = self
	Flash.add_child(_notice)


static func _read_catalog(dir: String) -> Dictionary:
	var p := dir.path_join("catalog.json")
	if not FileAccess.file_exists(p):
		return {}
	var c = JSON.parse_string(FileAccess.get_file_as_string(p))
	if c == null or int(c.get("version", 0)) != CATALOG_VERSION:
		return {}
	if not c.get("voice", {}).is_empty():
		c["voice"]["dir"] = dir
	return c


func _inspect(path: String, bytes: PackedByteArray) -> void:
	var mod := FlashSwfMod.load_mod(bytes, path)
	if mod == null:
		return
	var voice := VoicePack.swf_info(mod)
	var cat := {"version": CATALOG_VERSION, "items": [], "code": true}
	if voice.is_empty():
		var root = mod.instantiate_root()
		cat = catalog_of(root)
		if root != null:
			root.queue_free()
	if cat["items"].is_empty():
		cat["voice"] = voice
	cat["converter"] = FlashSwfMod.CONVERTER_VERSION
	_write_catalog(mod.library.path, cat)
	if not voice.is_empty():
		voice["dir"] = mod.library.path
	_add(path, cat)


static func _write_catalog(dir: String, cat: Dictionary) -> void:
	var f := FileAccess.open(dir.path_join("catalog.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(cat))
		f.close()


## What a mod's root holds (its items, their types and slots), as catalog.json keeps it.
static func catalog_of(root) -> Dictionary:
	var cat := {"version": CATALOG_VERSION, "items": []}
	if root != null and root.get("MOD_VERSION") != null:
		cat["modName"] = str(root.get("modName")) if root.get("modName") else ""
		cat["modCreator"] = str(root.get("modCreator")) if root.get("modCreator") else ""
		var mods = root.get("mods")
		var leash: bool = mods is Array and mods.any(func(m): return is_leash(m))
		for i in (mods.size() if mods is Array else 0):
			var m = mods[i]
			if m is FlashDisplayObject:
				var t := CustomElementLoader.normalModType(str(m.get("modType")))
				if leash and t == ModTypes.DYNAMIC_HAIR:
					t = ModTypes.LEASH
				elif t == ModTypes.DYNAMIC_HAIR and m.get("modTypeReplacer") is String and m.modTypeReplacer != "":
					# a dynamicHairExtender strand that is part of a costume (a bra's straps): it goes on and off with
					# that costume, in its picker (dynamichair.gd gives the strand that type)
					t = CustomElementLoader.normalModType(m.modTypeReplacer)
				var it := {"item": i, "name": m.flash_name, "modType": t,
					"targetElement": str(m.get("targetElement")) if m.get("targetElement") else ""}
				var rgb_el := str(m.get("rgbElement")) if m.get("rgbElement") is String else ""
				if t == ModTypes.DYNAMIC_HAIR and rgb_el.ends_with("Control") and rgb_el != "hairControl":
					it["strap"] = true   # coloured like a costume (a top's straps): see below
				cat["items"].append(it)
		# strands coloured like a costume of the same mod go on and off with its costume entries (not the hair list)
		# (with the helper strands they share links with: SHARED_ / CONSTRAINT_ pieces)
		var costume: bool = cat["items"].any(func(it): return str(it["modType"]).begins_with("Costume"))
		var straps: bool = costume and cat["items"].any(func(it): return it.get("strap", false))
		for it in cat["items"]:
			if not straps:
				it.erase("strap")
			elif it["modType"] == ModTypes.DYNAMIC_HAIR \
					and (it["name"].begins_with("SHARED_") or it["name"].begins_with("CONSTRAINT_")):
				it["strap"] = true
	if cat["items"].is_empty():
		# only dialogue: "voiced" (lines with sounds), "text", or "" (none)
		var lines: Array = root.get("mods").filter(func(m): return m is DialogueMod) \
			if root != null and root.get("mods") is Array else []
		cat["dialogue"] = "" if lines.is_empty() else "voiced" if lines.any(func(m): return m.audio != null) else "text"
		# a Loader code mod: CODE_LIST
		var a = root.get_meta(&"abc") if root != null and root.has_meta(&"abc") else null
		cat["code"] = a != null and not a.find_method(str(root.get_meta(&"abc_class", "")), "initl").is_empty()
	return cat


## A whole mod put on outside the pickers (Mods > Load mods > Mod..., a saved character's whole mod, a Loader mod
## list): its entries become their lists' choices, so the pickers show it and offer its colours. A file outside the
## Mods folders gets entries of its own from `cat` (catalog_of; kept for the session, listed as "Loaded by hand").
func mark_whole(path: String, cat := {}) -> void:
	path = path.get_slice("|", 0)
	if path == "":
		return
	var rel := _relative(path)
	var found := entries.filter(func(e): return not e.get("image", false) and _same_path(e["path"], rel))
	if found.is_empty() and not cat.is_empty() and not cat.get("items", []).is_empty():
		var c: Dictionary = cat.duplicate()
		c["hand"] = true
		_add(path, c)
		found = entries.filter(func(e): return not e.get("image", false) and _same_path(e["path"], rel))
	for e in found:
		if not is_applied(e):
			continue
		if e.has("helper"):
			var h: CharacterElementHelper = e["helper"]
			h.modEntryIndex = h.modEntries.find(e)
			h.updateMenuList.call(e["title"])
		elif e.get("picker") == "hair" and g.characterControl != null:
			g.characterControl.hairModIndex = hair_entries.find(e)


## Adds a list for mods with items of `mod_types` (see picker_types), including mods already scanned. An entry
## "<modType>/<item name>" takes only the items of that type with that name (it wins over the type alone).
func add_picker(key: String, mod_types: Array) -> void:
	for t in mod_types:
		picker_types[t] = key
	picker_entries[key] = []
	if picker_merge.values().has(key) or picker_merge.has(key):
		_rebuild_all()
		return
	for s in _seen:
		_add(s[0], s[1], key)


## A mod with items for one of the `from` lists and for `into` gets one entry (one switch) in `into`, with those
## items too (ExtraMod: a whole-body mod's head parts, hair and clothes go on and off with its body). Mods without
## `into` items stay where they were.
func merge_pickers(from: Array, into: String) -> void:
	for f in from:
		picker_merge[f] = into
	_rebuild_all()


func remove_picker(key: String) -> void:
	for t in picker_types.keys():
		if picker_types[t] == key:
			picker_types.erase(t)
	var gone: Array = picker_entries.get(key, [])
	entries = entries.filter(func(e): return not e in gone)
	picker_entries.erase(key)
	var merged := false
	for f in picker_merge.keys():
		if f == key or picker_merge[f] == key:
			picker_merge.erase(f)
			merged = true
	if merged:
		_rebuild_all()


## Builds every list again from the mods scanned so far (the merge rules changed), keeping each picker's current
## option (the hair, the background and the clothes pickers point at their entries by index).
func _rebuild_all() -> void:
	if _seen.is_empty():
		return
	var menu = g.characterControl
	var helpers := {}
	for e in entries:
		if e.has("helper"):
			helpers[e["helper"]] = true
	var cur_hair := _at(hair_entries, g.characterControl.hairModIndex) if menu != null else {}
	var cur_bg := _at(bg_entries, g.bgModIndex) if menu != null else {}
	var cur_helper := {}
	for h in helpers:
		cur_helper[h] = _at(h.modEntries, h.modEntryIndex)
		h.modEntries.clear()
	var images: Array = entries.filter(func(e): return e.get("image", false))   # (from _scan, not in _seen)
	entries = []
	hair_entries.clear()
	bg_entries.clear()
	for k in picker_entries:
		picker_entries[k] = []
	for e in images:
		entries.append(e)
		_insert_sorted(hair_entries if e["picker"] == "hair" else bg_entries, e, null)
	for s in _seen:
		_add(s[0], s[1], null, false)
	if menu != null:
		g.characterControl.hairModIndex = _refind(hair_entries, cur_hair)
		g.bgModIndex = _refind(bg_entries, cur_bg)
	for h in cur_helper:
		h.modEntryIndex = _refind(h.modEntries, cur_helper[h])


static func _at(list: Array, i: int) -> Dictionary:
	return list[i] if i >= 0 and i < list.size() else {}


## The index of the entry for the same mod and items as `old` (-1: gone, e.g. merged into another list).
static func _refind(list: Array, old: Dictionary) -> int:
	if old.is_empty():
		return -1
	for i in list.size():
		if list[i]["path"] == old["path"] and list[i]["items"] == old["items"]:
			return i
	return -1


## Whether the entry's mod is on (some of its items are placed).
func is_applied(e: Dictionary) -> bool:
	if not _pending.is_empty() and _pending.has(_pending_key(e)):
		return true
	for lm in g.customElementLoader.instancedModElements:
		if lm.sourcePackage != null and _same_path(lm.sourcePackage.filePath.get_slice("|", 0), e["path"]):
			return true
	return false


static func _same_path(a: String, b: String) -> bool:
	return a == b or Flash.resolve_content_path(a) == Flash.resolve_content_path(b)


## Takes off one entry's mod (its own items only, other mods of the same types stay).
func remove_entry(e: Dictionary) -> void:
	_pending.erase(_pending_key(e))
	if e.get("code", false):
		_remember_code(e, false)
	_kill_from(e["path"], [])


## An extension ports the Loader code mod whose modName is `mod_name`: the mod leaves the code mod lists (taken off
## if it is on) and its code does not run; ported_file(mod_name) is its file, for the extension's own use (its art).
func port_code(mod_name: String) -> void:
	var k := mod_name.to_lower()
	if _ported.has(k):
		return
	_ported[k] = ""
	for s in _seen:
		if s[1].get("code", false) and str(s[1].get("modName", "")).to_lower() == k:
			_ported[k] = s[0]
			break
	for e in entries.duplicate():
		if e.get("code", false) and str(e.get("modName", "")).to_lower() == k:
			if is_applied(e):
				remove_entry(e)
			entries.erase(e)
			picker_entries.get(e["picker"], []).erase(e)


## Undoes port_code: the mod is in the code mod lists again (off).
func unport_code(mod_name: String) -> void:
	var k := mod_name.to_lower()
	if not _ported.has(k):
		return
	var path: String = _ported[k]
	_ported.erase(k)
	for s in _seen:
		if path != "" and s[0] == path:
			_add_entries(s[0], s[1], null, false)


## The file of a ported Loader code mod (port_code), or "" while the scan has not found it (or there is none).
func ported_file(mod_name: String) -> String:
	return _ported.get(mod_name.to_lower(), "")


## Adds a mod's items to the pickers they belong to (only_key: just to that extension list).
func _add(path: String, cat: Dictionary, only_key = null, remember := true) -> void:
	var first_new := entries.size()
	_add_entries(path, cat, only_key, remember)
	if not _wanted.is_empty() and entries.size() > first_new:
		_answer_wanted(first_new)


## A character waiting for a mod by name (find_named) gets it as soon as the scan has added it, not after the whole
## collection: the first entry that answers, as after a full scan (entries are added in the same order).
func _answer_wanted(first_new: int) -> void:
	for w in _wanted.duplicate():
		var n := g.dataName(w[1])
		for i in range(first_new, entries.size()):
			var e: Dictionary = entries[i]
			if n in e.get("names", []) and (w[0] == null or is_same(e.get("helper", e.get("picker")), w[0])):
				_wanted.erase(w)
				_queue_answer(w[0], w[2], e)
				break


func _add_entries(path: String, cat: Dictionary, only_key = null, remember := true) -> void:
	if not cat.get("voice", {}).is_empty():
		voices.append(cat["voice"].merged({"path": path}))
		return
	if only_key == null and remember:
		_seen.append([path, cat])
		if cat.get("dialogue", "") != "" and not cat.get("code", false):
			dialogues.append({"path": path, "voiced": cat["dialogue"] == "voiced"})
	var rel := _relative(path)
	var title: String = cat.get("modName", "")
	if title == "":
		title = path.get_file().get_basename().replace("_", " ").strip_edges()
	var named: Array = _names.get(path.to_lower(), ["", ""])
	var names := [g.dataName(title), g.dataName(path.get_file().get_basename())]
	var mod_name := title
	if named[0] != "":
		names.append(g.dataName(named[0]))
		title = named[0]   # the pickers show the names.txt name
	if cat.get("code", false):
		if _ported.has(mod_name.to_lower()):   # an extension runs it (port_code)
			if _ported[mod_name.to_lower()] == "":
				_ported[mod_name.to_lower()] = path
			return
		var key := CODE_LIST
		var to := str(_moves_now().get(rel.to_lower(), {}).get(CODE_LIST, ""))
		if to != CODE_LIST and _is_code_target(to):
			key = to
		if only_key == null or is_same(only_key, key):
			var c := {"path": rel, "items": [], "modTypes": [CODE_TYPE], "title": title, "modName": mod_name,
				"companions": [], "companionTypes": [], "names": names, "named": named[0] != "", "code": true,
				"picker": key}
			if key != CODE_LIST:
				c["auto"] = CODE_LIST
				c["moved"] = true
			entries.append(c)
			_insert_sorted(picker_entries[key], c, key)
		return
	var moved = g.characterControl.get(named[1] + "Control") if named[1] != "" else null
	# one option per picker: the mod's items for that picker are applied together
	var groups: Array = []   # [picker key, entry]
	# items no picker shows (a set's body part: a set's socks come with the thighs they fit) go on and
	# off with the mod's picker entries, as loading the whole mod in the original did
	var companions: Array = []
	var companion_types: Array = []
	var items: Array = cat.get("items", [])
	var body_only := items.any(func(it): return it["modType"] == ModTypes.BODY) \
		and not items.any(func(it): return _picker_key(it) != null)
	# a mod of pieces no picker shows (a tail of type bottoms on a hair layer, which leaves her bottoms on): its
	# pieces are worn besides her clothes, as body pieces (they had no entry anywhere)
	var loose := not body_only and not items.any(func(it): return _picker_key(it) != null)
	for it in items:
		if _picker_key(it) == null and it["modType"] != ModTypes.DIALOGUE \
				and not (body_only and it["modType"] == ModTypes.BODY) and not (loose and _placeable(it)):
			companions.append(int(it["item"]))
			if not companion_types.has(it["modType"]):
				companion_types.append(it["modType"])
	for it in items:
		var key = _picker_key(it)
		if key == null and body_only and it["modType"] == ModTypes.BODY:
			key = BODY_MODS_LIST
		elif key == null and loose and _placeable(it):
			key = BODY_LIST
		if key == null:
			continue
		if moved is CharacterElementHelper and key is CharacterElementHelper:
			key = moved
		elif named[1] == BODY_LIST and not key is String:
			key = BODY_LIST
		var e := {}
		for gr in groups:
			if is_same(gr[0], key):
				e = gr[1]
		if e.is_empty():
			e = {"path": rel, "items": [], "modTypes": [], "title": title, "modName": mod_name, "companions": companions,
				"companionTypes": companion_types, "names": names, "named": named[0] != ""}
			if cat.get("hand", false):
				e["hand"] = true
			groups.append([key, e])
		e["items"].append(int(it["item"]))
		if not e["modTypes"].has(it["modType"]):
			e["modTypes"].append(it["modType"])
	groups = _apply_moves(rel, _merge_costume_groups(_merge_pickers(groups)))
	for gr in groups:
		var key = gr[0]
		var e: Dictionary = gr[1]
		if only_key != null and not is_same(key, only_key):
			continue
		entries.append(e)
		var list: Array
		if key is String and picker_entries.has(key):
			e["picker"] = key
			list = picker_entries[key]
		elif key is String:
			e["picker"] = key
			list = hair_entries if key == "hair" else bg_entries
		else:
			e["helper"] = key
			list = key.modEntries
		_insert_sorted(list, e, key)
		if _dedupe(list, e):   # names changed to file names: their places too
			_resort(list, key)


## picker_merge: a mod's entry for one list joins its entry for another.
func _merge_pickers(groups: Array) -> Array:
	if picker_merge.is_empty():
		return groups
	var by_key := {}
	for gr in groups:
		if gr[0] is String:
			by_key[gr[0]] = gr
	for gr in groups.duplicate():
		var into = picker_merge.get(gr[0] if gr[0] is String else COSTUME)
		if into == null or not by_key.has(into):
			continue
		var e: Dictionary = by_key[into][1]
		e["items"].append_array(gr[1]["items"])
		for t in gr[1]["modTypes"]:
			if not e["modTypes"].has(t):
				e["modTypes"].append(t)
		groups.erase(gr)
	return groups


## A mod's costume options (pickers that are element helpers) become one, in the first slot of SLOT_ORDER; the
## others' items are its companions.
static func _merge_costume_groups(groups: Array) -> Array:
	var costume := groups.filter(func(gr): return not gr[0] is String)
	if costume.size() < 2:
		return groups
	var main = costume[0]
	for gr in costume:
		if _slot_rank(gr[1]) < _slot_rank(main[1]):
			main = gr
	var e: Dictionary = main[1]
	e["companions"] = e["companions"].duplicate()
	e["companionTypes"] = e["companionTypes"].duplicate()
	for gr in costume:
		if gr == main:
			continue
		e["companions"].append_array(gr[1]["items"])
		for t in gr[1]["modTypes"]:
			if not e["companionTypes"].has(t):
				e["companionTypes"].append(t)
	return groups.filter(func(gr): return gr == main or gr[0] is String)


static func _slot_rank(e: Dictionary) -> int:
	var best := SLOT_ORDER.size()
	for t in e["modTypes"]:
		var i := SLOT_ORDER.find(str(t).to_lower())
		if i >= 0 and i < best:
			best = i
	return best


## Mods of a set often share their name (a set's variants can all have the same name): in one list, those show
## their file names instead.
static func _dedupe(list: Array, e: Dictionary) -> bool:
	var name: String = e.get("modName", e["title"])
	var changed := false
	for o in list:
		if o != e and o.get("modName", o["title"]) == name:   # the mod's own name, not a title changed already
			for x in [o, e]:
				if not x.get("named", false) and x["title"] != _file_title(x["path"]):   # a names.txt name stays
					x["title"] = _file_title(x["path"])
					changed = true
	return changed


## Sorts a list again (titles changed), its current choice kept.
func _resort(list: Array, key) -> void:
	var menu = g.characterControl
	var cur := {}
	if key is CharacterElementHelper:
		cur = _at(list, key.modEntryIndex)
	elif key is String and key == "hair" and menu != null:
		cur = _at(list, g.characterControl.hairModIndex)
	list.sort_custom(_sorts_before)
	if key is CharacterElementHelper and not cur.is_empty():
		key.modEntryIndex = list.find(cur)
	elif key is String and key == "hair" and menu != null and not cur.is_empty():
		g.characterControl.hairModIndex = list.find(cur)


## Each list is in folder order, then by name (natural order, case ignored): the menus show a mod collection sorted,
## not in the order the scan happened to find the mods. `key` is the list's picker key: its current choice is an
## index into the list and moves with it.
func _insert_sorted(list: Array, e: Dictionary, key) -> void:
	var lo := 0
	var hi := list.size()
	while lo < hi:
		var mid := (lo + hi) >> 1
		if _sorts_before(list[mid], e):
			lo = mid + 1
		else:
			hi = mid
	list.insert(lo, e)
	if key is CharacterElementHelper:
		if key.modEntryIndex >= lo:
			key.modEntryIndex += 1
	elif key is String and (key == "hair" or key == "bg") and g.characterControl != null:
		if key == "hair" and g.characterControl.hairModIndex >= lo:
			g.characterControl.hairModIndex += 1
		elif key == "bg" and g.bgModIndex >= lo:
			g.bgModIndex += 1


## A's folder before B's, or the same folder and A's name first.
static func _sorts_before(a: Dictionary, b: Dictionary) -> bool:
	var fa: String = a["path"].get_base_dir()
	var fb: String = b["path"].get_base_dir()
	var c := fa.naturalnocasecmp_to(fb)
	if c != 0:
		return c < 0
	c = str(a["title"]).naturalnocasecmp_to(str(b["title"]))
	return c < 0 if c != 0 else a["path"].naturalnocasecmp_to(b["path"]) < 0


## The folders an entry's file is in, as the mod lists show them: ["Clothing", "Skirts"] (the Mods folder left out).
static func folder_parts(e: Dictionary) -> PackedStringArray:
	if e.get("hand", false):
		return PackedStringArray(["Loaded by hand"])
	var dir: String = e["path"].get_base_dir().replace("\\", "/")
	var at := dir.to_lower().find("mods/")
	if at == 0 or (at > 0 and dir[at - 1] == "/"):
		dir = dir.substr(at + 5)
	var parts := dir.split("/", false)
	return parts if not parts.is_empty() else PackedStringArray(["Mods"])


# ---------------------------------------------------------------- moving a mod to another list

## Lists a mod can be moved to (the mod lists' right-click "Move to"): [id, menu name]. The id is the one a
## names.txt slot uses ("> top"): "<id>Control" is the costume slot in CharacterControl, "body" and "bodymods" are the
## Body pieces and Body mods lists, "hair" the hairstyle picker, "overtop" TemplateExtension's slot.
const MOVE_TARGETS := [["headwear", "Headwear"], ["eyewear", "Eyewear"], ["earring", "Earrings"], ["collar", "Collar"],
	["gag", "Gag"], ["top", "Top"], ["overtop", "Over top"], ["bra", "Bra"], ["armwear", "Armwear"], ["cuffs", "Cuffs"],
	["bottoms", "Bottoms"], ["panties", "Panties"], ["legwear", "Legwear"], ["legwearB", "Second legwear"],
	["footwear", "Footwear"], ["ankleCuffs", "Ankle cuffs"], ["hair", "Hairstyle"], [BODY_LIST, "Body pieces"],
	[BODY_MODS_LIST, "Body mods"]]
## The player's moves, kept in port.cfg [mod_menus] moves: lower-case mod path -> {list id it was in -> list id}.
const MOVES_CFG := "mod_menus"
var _moves = null
## Goes up on every move (the mod lists build their rows again).
var moves_serial := 0


func _moves_now() -> Dictionary:
	if _moves == null:
		var v = PortSettings.get_value(MOVES_CFG, "moves", {})
		_moves = v.duplicate(true) if v is Dictionary else {}
	return _moves


## The picker key of a move target (a costume element helper, or a list key), null if it is not there now (the
## over-top slot needs TemplateExtension).
func target(id: String):
	if id == "hair" or id == BODY_LIST or id == BODY_MODS_LIST or _is_code_target(id):
		return id
	if id == "overtop":
		var h = g.customElementLoader.modTargetHelpers.get("CostumeOverTop") if g.customElementLoader else null
		return h.characterElementHelper if h != null and h.hasCostumeHelper else null
	var c = g.characterControl.get(id + "Control") if g.characterControl != null and id != "" else null
	return c if c is CharacterElementHelper else null


## The move target id of a picker key ("" for lists a mod cannot be moved from, e.g. ExtraMod's face lists).
func key_id(key) -> String:
	if key is String and _is_code_target(key):
		return key
	for t in MOVE_TARGETS:
		if is_same(target(t[0]), key):
			return t[0]
	return ""


static func target_label(id: String) -> String:
	for t in MOVE_TARGETS + CODE_TARGETS:
		if t[0] == id:
			return t[1]
	return id


static func _is_code_target(id: String) -> bool:
	return CODE_TARGETS.any(func(t): return t[0] == id)


## The lists an entry can be moved to ([id, menu name]): code mods' own lists for a Loader code mod.
static func targets_for(e: Dictionary) -> Array:
	return CODE_TARGETS if e.get("code", false) else MOVE_TARGETS


## The list id an entry is in now, and the one the mod's own type puts it in.
func list_id(e: Dictionary) -> String:
	return key_id(e["helper"]) if e.has("helper") else key_id(e.get("picker", ""))


func auto_id(e: Dictionary) -> String:
	return e.get("auto", list_id(e))


## The player's moves for one mod: its groups go to the lists they were moved to (two that land in one list become
## one entry). Every moved entry keeps its own list's id as "auto".
func _apply_moves(rel: String, groups: Array) -> Array:
	var mv: Dictionary = _moves_now().get(rel.to_lower(), {})
	if mv.is_empty():
		return groups
	var out: Array = []
	for gr in groups:
		var from := key_id(gr[0])
		var to = target(str(mv.get(from, ""))) if from != "" and mv.has(from) else null
		if to != null and not is_same(to, gr[0]):
			gr[1]["auto"] = from
			gr[1]["moved"] = true
			gr[0] = to
		var same = null
		for o in out:
			if is_same(o[0], gr[0]):
				same = o
		if same == null:
			out.append(gr)
			continue
		var e: Dictionary = same[1]
		e["items"].append_array(gr[1]["items"])
		e["items"].sort()
		for t in gr[1]["modTypes"]:
			if not e["modTypes"].has(t):
				e["modTypes"].append(t)
		e["moved"] = e.get("moved", false) or gr[1].get("moved", false)
	return out


## Moves an entry to the list `to` (its own list's id: back where its type puts it). Kept in port.cfg. A mod she
## wears stays on and becomes the new list's choice (what that list had on comes off, as when picking it there).
func move(e: Dictionary, to: String) -> void:
	move_many([[e, to]])


## Moves several entries at once (a folder's "Move all", its Undo): [[entry, to list id], ...]. One rebuild of the
## lists for all of them. Returns the moves that took place as [path, items, list id it was in] (for an Undo).
func move_many(moves: Array) -> Array:
	var all := _moves_now()
	var done: Array = []
	var worn: Array = []
	for m in moves:
		var e: Dictionary = m[0]
		var to: String = m[1]
		var from := auto_id(e)
		if from == "" or target(to) == null or list_id(e) == to \
				or _is_code_target(to) != e.get("code", false):   # (code mods only to code lists, and back)
			continue
		var key: String = e["path"].to_lower()
		var mv: Dictionary = all.get(key, {}).duplicate()
		if to == from:
			mv.erase(from)
		else:
			mv[from] = to
		if mv.is_empty():
			all.erase(key)
		else:
			all[key] = mv
		done.append([e["path"], e["items"].duplicate(), list_id(e)])
		if _is_choice(e):
			worn.append(e)
	if done.is_empty():
		return done
	PortSettings.set_value(MOVES_CFG, "moves", all.duplicate(true))
	_rebuild_all()
	moves_serial += 1
	for e in worn:
		_wear_moved(find(e["path"], e["items"]))
	if not worn.is_empty() and g.saveData != null:
		g.saveData.saveCharData()
	return done


## A moved mod she wore: it becomes its new list's choice.
func _wear_moved(ne: Dictionary) -> void:
	if ne.is_empty():
		return
	if ne.has("helper"):
		var h: CharacterElementHelper = ne["helper"]
		if h.modEntryIndex >= 0 and h.modEntryIndex < h.modEntries.size() and h.modEntries[h.modEntryIndex] != ne:
			remove(h.modEntries[h.modEntryIndex])
		h.clearWholeTint()
		h.findName("None")
		h.modEntryIndex = h.modEntries.find(ne)
		h.updateMenuList.call(ne["title"])
	elif ne.get("picker") == "hair" and g.characterControl != null:
		g.characterControl.hairModIndex = hair_entries.find(ne)


## Whether the entry is its list's current choice (or on, in an on / off list).
func _is_choice(e: Dictionary) -> bool:
	if e.has("helper"):
		var h: CharacterElementHelper = e["helper"]
		return h.modEntryIndex >= 0 and h.modEntryIndex < h.modEntries.size() and h.modEntries[h.modEntryIndex] == e
	if e.get("picker") == "hair":
		return g.characterControl != null and _at(hair_entries, g.characterControl.hairModIndex) == e
	return is_applied(e)


## After a picker changed: a moved mod shares its type with the slot it came from, so putting something on there can
## take it off. Its list then shows its own item again instead of the mod.
func check_worn() -> void:
	if _moves_now().is_empty():
		return
	for t in MOVE_TARGETS:
		var h = target(t[0])
		if h is CharacterElementHelper and h.modEntryIndex >= 0 and h.modEntryIndex < h.modEntries.size() \
				and h.modEntries[h.modEntryIndex].get("moved", false) and not is_applied(h.modEntries[h.modEntryIndex]):
			h.modEntryIndex = -1
			h.updateMenuList.call()
	if g.characterControl.hairModIndex >= 0:
		var e := _at(hair_entries, g.characterControl.hairModIndex)
		if e.get("moved", false) and not is_applied(e):
			g.characterControl.hairModIndex = -1


## Reads a folder's names.txt (see the top of this file).
func _read_names(dir: String) -> void:
	for line in FileAccess.get_file_as_string(dir.path_join("names.txt")).split("\n"):
		line = line.get_slice("#", 0).strip_edges()
		if not "=" in line:
			continue
		var file := line.get_slice("=", 0).strip_edges()
		var rest := line.substr(line.find("=") + 1)
		var slot := rest.get_slice(">", 1).strip_edges() if ">" in rest else ""
		_names[dir.path_join(file).to_lower()] = [rest.get_slice(">", 0).strip_edges(), slot]


## Calls found(entry) with the installed mod that answers to `name` (see the top of this file) in `picker` (a
## costume element helper, "hair", or null for any), now or once every mod has been looked at; nothing if none does.
## A newer request for the same picker replaces one still waiting.
func find_named(picker, name: String, found: Callable) -> void:
	if not _scanned:
		_wanted = _wanted.filter(func(w): return picker == null or not is_same(w[0], picker))
		_wanted.append([picker, name, found])
		return
	var n := g.dataName(name)
	for e in entries:
		if n in e.get("names", []) and (picker == null or is_same(e.get("helper", e.get("picker")), picker)):
			_queue_answer(picker, found, e)
			return


## Mods found for a character code, put on a few per frame (_put_on), after the code has finished loading, as the
## original's mods arrived (loading its hair clears hair costumes, e.g. an earring made as one). One mod takes 4-40 ms
## to put on; a character with several of them put on all at once was a 50-160 ms frame.
var _answers: Array = []   # [picker, found, entry], oldest first
var _put_on_queued := false
var _putting_on := false
const PUT_ON_BUDGET_US := 4000   # per frame; at least one mod per frame


func _queue_answer(picker, found: Callable, e: Dictionary) -> void:
	if picker != null:   # a newer request for the same picker replaces one still waiting
		_answers = _answers.filter(func(a): return not is_same(a[0], picker))
	_answers.append([picker, found, e])
	if not _put_on_queued:   # from the next frame on: the frame of the code has its cost already
		_put_on_queued = true
		Flash.get_tree().process_frame.connect(_put_on, CONNECT_ONE_SHOT)


func _put_on() -> void:
	_put_on_queued = false
	var t0 := Time.get_ticks_usec()
	while not _answers.is_empty():
		var a: Array = _answers.pop_front()
		_putting_on = true   # still pending while it goes on (a save it starts waits for it)
		a[1].call(a[2])
		_putting_on = false
		# tests that compare runs frame by frame put them all on at once (the time limit would make runs differ)
		if Time.get_ticks_usec() - t0 >= PUT_ON_BUDGET_US and not Flash._deterministic:
			break
	if not _answers.is_empty():   # the rest in the next frames
		_put_on_queued = true
		Flash.get_tree().process_frame.connect(_put_on, CONNECT_ONE_SHOT)


## Whether mods a character code named are still to be put on (find_named): her code lacks them until then.
func is_pending() -> bool:
	return _putting_on or not _answers.is_empty() or not _wanted.is_empty()


## Looks at the mods folders again (files added since, e.g. by LoaderImport): new mods are added, names.txt is read
## again and installed mods take its new names.
func rescan() -> void:
	_scanned = false
	for sub in SCAN_FOLDERS:
		_scan(Flash.mods_dir(sub))
	for e in entries:
		var named: Array = _names.get(Flash.resolve_content_path(e["path"]).to_lower(), ["", ""])
		if named[0] != "" and not g.dataName(named[0]) in e.get("names", []):
			e["names"] = e.get("names", []) + [g.dataName(named[0])]
			e["title"] = named[0]
			e["named"] = true
	Flash.remove_enter_frame(self, _tick)
	Flash.add_enter_frame(self, _tick)
	_show_notice()


## Whether an installed mod answers to `name` in `picker` (see find_named), as far as the scan has got.
func has_named(picker, name: String) -> bool:
	var n := g.dataName(name)
	for e in entries:
		if n in e.get("names", []) and (picker == null or is_same(e.get("helper", e.get("picker")), picker)):
			return true
	return false


## Drops a request still waiting for the picker (its slot was set to something else); null: every request (another
## character is loading).
func forget_named(picker) -> void:
	_wanted = _wanted.filter(func(w): return picker != null and not is_same(w[0], picker))
	_answers = _answers.filter(func(a): return picker != null and not is_same(a[0], picker))


## A dynamic hair item hanging from her collar. Its own mod type, as in dynamicHairExtender: it is worn with her hair,
## and a new leash replaces only the leash. The mod's other strands (the end in his hand) go with it.
static func is_leash(m) -> bool:
	return m != null and str(m.get("modType")) == ModTypes.DYNAMIC_HAIR and str(m.get("anchorContainer")).begins_with("her.collarContainer")


static func _file_title(path: String) -> String:
	return path.get_file().get_basename().replace("_", " ").strip_edges()


## The picker an item goes to: a costume element helper, "hair", or null (not selectable, e.g. Loader-only types).
func _picker_key(it: Dictionary):
	if it.get("strap", false):
		return null   # comes with the mod's costume entries
	var named = picker_types.get("%s/%s" % [it["modType"], it.get("name", "")])
	if named != null:
		return named
	if picker_types.has(it["modType"]):
		return picker_types[it["modType"]]
	if it["modType"] in HAIR_TYPES:
		return "hair"
	if it["modType"] == ModTypes.BACKGROUND:
		return "bg"
	var key: String = it["targetElement"] if it["targetElement"] != "" else it["modType"]
	if it["modType"] == ModTypes.HAIR_COSTUME:
		return g.characterControl.headwearControl
	var helper = g.customElementLoader.modTargetHelpers.get(key)
	if helper != null and helper.hasCostumeHelper:
		return helper.characterElementHelper
	return null


## An item the game has a place for (CustomElementLoader.modTargetHelpers, as addStaticModElement looks it up).
func _placeable(it: Dictionary) -> bool:
	if it["modType"] == ModTypes.DIALOGUE:
		return false
	var key: String = it["targetElement"] if it["targetElement"] != "" else it["modType"]
	return g.customElementLoader.modTargetHelpers.has(key)


static func _relative(path: String) -> String:
	var root := Flash.content_root().path_join("")
	return path.substr(root.length()) if path.begins_with(root) else path


# ---------------------------------------------------------------- applying

## Applies one catalog entry like loading its mod would (only that item).
func apply(e: Dictionary) -> void:
	var full := Flash.resolve_content_path(e["path"])
	var bytes := FileAccess.get_file_as_bytes(full)
	# a mod whose conversion is missing or from an older converter: converted on a thread first (on the main thread
	# that was a freeze of up to 40 s for a big ExtraMod mod); a mod not used yet: read on a thread
	# (FlashSwfMod.preload_async, 50-150 ms on the main thread). It goes on when done (_pending_tick).
	if FlashSwfMod.async_conversion and FlashSwfMod.is_swf(bytes):
		var dir := FlashSwfMod.convert_async(bytes, full, true)
		var conv := FlashSwfMod.converting(dir)
		if not conv:
			FlashSwfMod.preload_async(dir, full)
		if conv or FlashSwfMod.preloading(dir):
			var k := _pending_key(e)
			_pending[k] = [e, dir, _pending[k][2] if _pending.has(k) else Time.get_ticks_msec(), full]
			if conv:
				_show_notice(true)
			if not _pending_ticking:
				_pending_ticking = true
				Flash.add_enter_frame(self, _pending_tick)
			return
	_apply_now(e, bytes, full)


## Entries put on while their mod converts or is read: "<path>|<items>" -> [entry, cache dir, start msec, file]. They
## count as on (is_applied).
var _pending: Dictionary = {}
var _pending_ticking := false


static func _pending_key(e: Dictionary) -> String:
	return "%s|%s" % [e["path"], str(e["items"])]


func _pending_tick() -> void:
	for k in _pending.keys():
		var p: Array = _pending[k]
		if FlashSwfMod.converting(p[1]):
			continue
		FlashSwfMod.preload_async(p[1], p[3])   # (converted now)
		if FlashSwfMod.preloading(p[1]):
			continue
		_pending.erase(k)
		var e: Dictionary = p[0]
		var now := find(e["path"], e["items"])   # (the lists may have been built again meanwhile)
		_apply_now(now if not now.is_empty() else e)
		if g.saveData != null:
			g.saveData.saveCharData()   # her code has it now
		return   # one per frame
	if _pending.is_empty():
		_pending_ticking = false
		Flash.remove_enter_frame(self, _pending_tick)


func _apply_now(e: Dictionary, bytes := PackedByteArray(), full := "") -> void:
	var cel := g.customElementLoader
	if full == "":
		full = Flash.resolve_content_path(e["path"])
		bytes = FileAccess.get_file_as_bytes(full)
	var mod := FlashSwfMod.load_mod(bytes, full) if not bytes.is_empty() else null
	if mod == null:
		push_warning("Mod not found: %s" % e["path"])
		return
	var root = mod.instantiate_root()
	if e.get("code", false):
		_apply_code(e, root)
		return
	var mods = root.get("mods") if root != null else null
	if not mods is Array:
		return
	var pkg := LoadedModPackage.new("swfMod")
	var items := _applied_items(e)
	pkg.setFilePath("%s|%s" % [e["path"], "+".join(PackedStringArray(items.map(func(i): return str(i))))])
	pkg.filePathOkay = true
	pkg.setModDetails(root.get("modName"), root.get("modCreator"))
	var loader := Extensions.loader_stand_in()
	loader.package = pkg   # (what its code puts in with loadManual comes off with it)
	loader.keep_game_state()
	pkg.loaderStandIn = loader
	# (run before the package is in the list, as before: code that resets her clears mods, which would end it)
	FlashSwfMod.run_package_code(root, loader)
	cel.loadedModPackages.append(pkg)
	cel.loadingModPackage = pkg
	cel.blockSwfCharData = true
	var chosen = _chosen_in(e)
	for i in items:
		if i < mods.size():
			cel.parseMod(mods[i])
	cel.blockSwfCharData = false
	cel.loadingModPackage = null
	if chosen != null:   # (its pieces set the slot to "None" first, as with the Loader: a choice made while it was
		chosen.modEntryIndex = chosen.modEntries.find(e)   # read on a thread must stay, not show "None")
		chosen.updateMenuList.call(e["title"])
	# The mod stays loaded as with the Loader (its scripts run), until its package goes: then the root and the items
	# not placed are freed.
	pkg.modRoot = root
	pkg.modItems = mods.duplicate()
	cel.updateInstancedModElements()
	if body_colours.has(_body_key(e["path"])):
		_colour_body(_body_key(e["path"]))


## The slot whose current choice is `e` (picked, or a saved character's), or null.
func _chosen_in(e: Dictionary):
	var h = e.get("helper")
	if not h is CharacterElementHelper or h.modEntryIndex < 0 or h.modEntryIndex >= h.modEntries.size():
		return null
	var c: Dictionary = h.modEntries[h.modEntryIndex]
	return h if c == e or (_same_path(c["path"], e["path"]) and c["items"] == e["items"]) else null


## Puts on a Loader code mod (CODE_LIST): runs its initl with the stand-in; its package holds what that put into
## the game, or a placeholder item.
func _apply_code(e: Dictionary, root) -> void:
	var cel := g.customElementLoader
	if root == null:
		return
	var pkg := LoadedModPackage.new("swfMod")
	pkg.loaderCode = true
	pkg.setFilePath(e["path"])   # (not saved with her: filePathOkay stays false)
	pkg.setModDetails(e["modName"], "")
	pkg.modRoot = root
	var loader := Extensions.loader_stand_in()
	loader.package = pkg
	loader.keep_game_state()
	pkg.loaderStandIn = loader
	cel.loadedModPackages.append(pkg)
	FlashSwfMod.run_package_code(root, loader)
	if not pkg.hasInstancedMods():   # code only (hooks, per-frame code): a placeholder keeps the package on
		var lm := LoadedMod.new(pkg, {"modType": CODE_TYPE}, null)
		cel.instancedModElements.append(lm)
		pkg.addElement(lm)
	_remember_code(e, true)


## Keeps which Loader code mods are on (port.cfg), to put them on again at the next start.
func _remember_code(e: Dictionary, on: bool) -> void:
	var on_list: Array = PortSettings.get_value(CODE_CFG, "code_on", [])
	var k: String = e["path"].to_lower()
	if on == on_list.has(k):
		return
	on_list = on_list.duplicate()
	if on:
		on_list.append(k)
	else:
		on_list.erase(k)
	PortSettings.set_value(CODE_CFG, "code_on", on_list)


## Puts on the Loader code mods that were on last time (after the scan).
func _apply_remembered_code() -> void:
	var on_list: Array = PortSettings.get_value(CODE_CFG, "code_on", [])
	for t in CODE_TARGETS:
		for e in picker_entries[t[0]]:
			if on_list.has(e["path"].to_lower()) and not is_applied(e):
				apply(e)


## Frees what an entry's items take the place of, as the hair and clothes pickers do before they put a mod on: her
## hairstyle and the hair mods for a hairstyle (static hair: dynamic hair alone may be cables or wings),
## a clothes slot's own piece and mods for clothes items. For entries that hold such items outside those pickers
## (merge_pickers: ExtraMod's whole-body mods).
func clear_slots_for(e: Dictionary) -> void:
	var cel := g.customElementLoader
	var cc := g.characterControl
	var types: Array = e["modTypes"]
	if types.has(ModTypes.HAIR):
		if cc.customHairLoaded:
			cel.clearCustomHair(false)
			cc.customHairLoaded = false
		cc.clearHair()
		cel.clearModTypes(HAIR_TYPES)
		if g.characterControl != null:
			g.characterControl.hairModIndex = -1
	for t in types:
		var h = _picker_key({"modType": t, "targetElement": "", "name": ""})
		if not h is CharacterElementHelper:
			continue
		h.clearWholeTint()
		if h.associatedModType:
			cel.clearModTypes([h.associatedModType])
		if h.modEntryIndex >= 0 and h.modEntryIndex < h.modEntries.size() and h.modEntries[h.modEntryIndex] != e:
			remove(h.modEntries[h.modEntryIndex])
		h.modEntryIndex = -1
		h.findName("None")


## An entry's items with its companions, in the mod's order.
static func _applied_items(e: Dictionary) -> Array:
	var items: Array = e["items"] + e.get("companions", [])
	items.sort()
	return items


## Removes an applied entry (its mod type's instanced elements, and its own companions).
func remove(e: Dictionary) -> void:
	_pending.erase(_pending_key(e))
	var cel := g.customElementLoader
	if e.get("moved", false):   # its type is another list's: only this mod's items (a hat made as hair keeps her hair)
		_kill_from(e["path"], e["modTypes"])
	else:
		cel.clearModTypes(e["modTypes"])
	var types: Array = e.get("companionTypes", [])
	if types.is_empty():
		return
	for o in entries:   # another entry of the same mod still on (its top and its skirt): the companions stay
		if o != e and o["path"] == e["path"]:
			for lm in cel.instancedModElements:
				if o["modTypes"].has(lm.modType) and lm.sourcePackage != null \
						and _same_path(lm.sourcePackage.filePath.get_slice("|", 0), e["path"]):
					return
	_kill_from(e["path"], types)


## Takes off the placed items of `types` (all types if empty) that came from the mod at `path`, then puts back what
## those mods replaced (as clearing mods does: her own skin parts after a body mod).
func _kill_from(path: String, types: Array) -> void:
	var cel := g.customElementLoader
	var worn := _worn_packages()
	var resets: Dictionary = {}
	var i := 0
	while i < cel.instancedModElements.size():
		var lm: LoadedMod = cel.instancedModElements[i]
		if (types.is_empty() or types.has(lm.modType)) and lm.sourcePackage != null \
				and _same_path(lm.sourcePackage.filePath.get_slice("|", 0), path):
			resets[cel.getResetFunction(lm.modType)] = true
			lm.kill()
			cel.instancedModElements.remove_at(i)
			continue
		i += 1
	cel.checkLoadedModPackages()
	cel.updateInstancedModElements()
	for fn in resets:
		fn.call()
	_put_back(worn, path)


## The loaded packages with pieces on, and their entries: [[package, entry], ...].
func _worn_packages() -> Array:
	var out: Array = []
	for pkg in g.customElementLoader.loadedModPackages:
		if pkg.hasInstancedMods():
			out.append([pkg, entry_of(pkg)])
	return out


## Puts on again the entries of `worn` (_worn_packages) other than the mod at `path` that lost all their pieces
## meanwhile. Port: a mod's unload code may reset her (a feet mod's calls setSkin, which takes off every body mod,
## a thighs mod too); with the Loader, taking a mod off reloaded all the others anyway.
func _put_back(worn: Array, path: String) -> void:
	for w in worn:
		var e: Dictionary = w[1]
		if not e.is_empty() and not _same_path(e["path"], path) and not w[0].hasInstancedMods() and not is_applied(e):
			apply(e)


## Marks items restored before the scan finished (saved character loaded at startup) as their pickers' options.
func _sync_loaded() -> void:
	var cel := g.customElementLoader
	for pkg in cel.loadedModPackages:
		if not pkg.items.is_empty():
			mark_selected(pkg.filePath.get_slice("|", 0), pkg.items)
		elif pkg.filePath != "":
			mark_whole(pkg.filePath)   # a whole mod (loaded by hand before): its pickers show it
	if cel.customBGLoaded and cel.proxyBGPackage and cel.proxyBGPackage.hasFilePath():
		mark_selected(cel.proxyBGPackage.path, [])
	if cel.customHairLoaded and cel.proxyHairPackage and cel.proxyHairPackage.hasFilePath():
		mark_selected(cel.proxyHairPackage.path, [])


## Shows a restored saved item as the current option of its picker.
func mark_selected(path: String, items: Array) -> void:
	var e := find(path, items)
	if e.is_empty():
		return
	if e.has("helper"):
		var h: CharacterElementHelper = e["helper"]
		h.modEntryIndex = h.modEntries.find(e)
		h.updateMenuList.call(e["title"])
	elif picker_entries.has(e.get("picker", "")):
		pass   # on / off lists read is_applied()
	elif e.get("picker") == "bg":
		g.bgModIndex = bg_entries.find(e)
	else:
		g.characterControl.hairModIndex = hair_entries.find(e)


## The slot helper the entry a loaded package was put on from is listed under (CharacterElementHelper.colourHome),
## or null (a whole package, hair, a body piece).
func entry_helper(pkg: LoadedModPackage) -> Object:
	return entry_of(pkg).get("helper")


## The entry a loaded package was put on from ({}: a whole package). Kept on the package once found (or when it has
## no items).
func entry_of(pkg: LoadedModPackage) -> Dictionary:
	if pkg.has_meta(&"entry"):
		return pkg.get_meta(&"entry")
	var items: Array = pkg.items   # (put on by _apply_now: only in its file path)
	if items.is_empty() and pkg.filePath.contains("|"):
		items = Array(pkg.filePath.get_slice("|", 1).split("+")).map(func(v): return int(v))
	var e := find(pkg.filePath.get_slice("|", 0), items) if not items.is_empty() else {}
	if not e.is_empty() or items.is_empty():
		pkg.set_meta(&"entry", e)
	return e


## Finds the entry for a saved "<path>|<items>" (to show it as selected when a saved character restores it).
func find(path: String, items: Array) -> Dictionary:
	for e in entries:
		if (e["items"] == items or _applied_items(e) == items) and (e["path"] == path or Flash.resolve_content_path(e["path"]) == Flash.resolve_content_path(path)):
			return e
	return {}
