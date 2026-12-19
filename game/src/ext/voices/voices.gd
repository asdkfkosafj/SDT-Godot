extends SDTExtension
## Built-in replacement of the Loader mod audioreplacer (sby, V1): other sounds for her, from Mods/Voices (voice_pack.gd
## says what a voice is made of; packs made for the Loader mod work too). One voice for everything or one per group of
## sounds (GROUPS, the Loader mod's six), for all characters or a character's own, saved in the character code as
## "audioreplacerLibrary:breath,gag,cough,throat,cum,contact" like the Loader mod ("vanilla" = the game's sounds).
##
## A character without the field follows the voice for all characters (the game's own sounds at first). A voice that is
## not installed keeps its name in the code; the game's sounds play meanwhile.
##
## The voices in use are read on a thread and put in whole groups at a time (SoundControl.setSounds). Every kind of sound
## is played as loud as the game's own ("level"), and a breath takes as much air back as the game's do in the same time
## (SoundControl.breathScales), so a voice of long breaths is no harder to play with.

const VoicePack := preload("voice_pack.gd")

const FIELD := "audioreplacerLibrary"
const VANILLA := "vanilla"
const ORIGINAL := "Original"
const MIXED := "Mixed"
const MISSING := " (missing)"
## In the code field's order
const GROUPS := {
	"breath": ["normalBreath", "breatheIn", "fastBreath", "suddenBreath", "quietBreath"],
	"gag": ["gag"],
	"cough": ["cough", "openCough"],
	"throat": ["down", "held", "swallow", "passOut"],
	"cum": ["cum", "cumInside"],
	"contact": ["touch", "suck", "splat", "lick", "grab", "rub"],
}
const LABELS := {"breath": ["Breathing", "Her breaths."], "gag": ["Gagging", "Her gags."],
	"cough": ["Coughing", "Her coughs, with him in her mouth and out of it."],
	"throat": ["Throat", "Going down her throat, being held there, swallowing, passing out."],
	"cum": ["Cum", "His cum, in her mouth and out of it."],
	"contact": ["Contact", "Touching, sucking, licking, splats, grabbing and rubbing."]}
const BREATHS := ["normalBreath", "fastBreath", "quietBreath"]   # (the kinds that take air back)
const SAMPLE_GROUPS := ["breath", "gag", "cough"]   # (what the Voice row's sample plays one of)

## Reading on a thread; off (headless runs): at once, so tests repeat exactly
var use_thread := DisplayServer.get_name() != "headless"
var packs: Array = []          # every voice found, by name
var _folders: Array = []       # those from folders
var _known_swfs := 0           # how many of ModCatalog.voices are in packs
var _own = null                # this character's voice per group (as saved, null: she follows the one for all)
var _originals: Dictionary = {}   # kind -> the game's sounds
var _levels: Dictionary = {}      # kind -> their loudness (VoicePack.read)
var _thread: Thread = null
var _reading = null            # the voice it reads
var _dirty := false            # the sounds in use may differ from the chosen ones
var _sample := ""              # a group whose sample waits for its voice
var _sample_channel: FlashSoundChannel = null


func _init() -> void:
	id = "voices"
	title = "Voices"
	description = "Other sounds for her from Mods/Voices, also packs of the Loader mod audioreplacer (sby) (Her > Voice)."
	default_enabled = true


func settings_shown() -> bool:
	return false   # (Her > Voice)


func _setup() -> void:
	setting("all", "", {"label": "Voice of all characters"})
	setting("level", true, {"label": "Same loudness as the game",
		"desc": "Plays each kind of a voice's sounds as loud as the game's own, so no breath is lost and no gag too loud. Off: as loud as the files are."})


func _enable() -> void:
	for kind in SoundControl.SOUNDS:
		_originals[kind] = g.soundControl.getSounds(kind)
	charcode_field(FIELD, _field, func(v, _l): _load_field(v), func(_l): _set_own(null))
	on_tick(_tick)
	_add_menu()
	rescan()


func _disable() -> void:
	if _thread != null:
		_thread.wait_to_finish()
	_thread = null
	_reading = null
	_stop_sample()
	_sample = ""
	for kind in _originals:
		g.soundControl.setSounds(kind, _originals[kind])
	g.soundControl.breathScales.clear()
	for p in packs:
		_unload(p)


func _setting_changed(_key: String, _value) -> void:
	_dirty = true


# ---------------------------------------------------------------- the voices there are

## Looks at Mods/Voices again (and, for new .swf packs, at all mods folders).
func rescan(mods := false) -> void:
	for p in packs:
		_retire(p)
	_folders = VoicePack.in_folder(Flash.mods_dir("Voices"))
	_list()
	if mods:
		g.modCatalog.rescan()


func _list() -> void:
	var old := {}
	for p in packs:
		old[p.path] = p
	packs = []
	_known_swfs = g.modCatalog.voices.size()
	var found: Array = _folders.duplicate()
	var dirs := {}   # (the same file twice: one voice)
	var swfs: Array = g.modCatalog.voices.duplicate()
	swfs.sort_custom(func(a, b): return a["path"].naturalnocasecmp_to(b["path"]) < 0)
	for info in swfs:
		if not dirs.has(info["dir"]):
			dirs[info["dir"]] = true
			found.append(old[info["path"]] if old.has(info["path"]) else VoicePack.from_swf(info))
	for p in found:
		_name(p)
		packs.append(p)
	packs.sort_custom(func(a, b): return a.name.naturalnocasecmp_to(b.name) < 0)
	_dirty = true


## Its key, and a name no other voice has
func _name(p) -> void:
	p.key = VoicePack.clean(p.name)
	if p.key.to_lower() in ["", VANILLA] or p.name in [ORIGINAL, MIXED]:
		p.name += " voice"
		p.key = VoicePack.clean(p.name)
	var base: String = p.name
	var n := 2
	while packs.any(func(q): return q.key == p.key or q.name == p.name):
		p.name = "%s %d" % [base, n]
		p.key = VoicePack.clean(p.name)
		n += 1


## The voice saved as `key` (its case may differ); null: the game's sounds, or it is not installed
func find(key: String):
	if key in ["", VANILLA]:
		return null
	for p in packs:
		if p.key == key:
			return p
	for p in packs:
		if p.key.to_lower() == key.to_lower():
			return p
	return null


# ---------------------------------------------------------------- the choice

## The saved names in use, one per group
func chosen() -> Array:
	return _own if _own != null else _parse(get_setting("all"))


static func _parse(v: String) -> Array:
	var out := Array(v.split(",")).map(func(s): return s.strip_edges())
	out.resize(GROUPS.size())
	return out.map(func(s): return s if s is String and s != "" else VANILLA)


## `names`: a saved name per group, null: the voice of all characters
func _set_own(names) -> void:
	_own = names
	_dirty = true


func has_own() -> bool:
	return _own != null


## On: the voice she has now is hers and stays when the others' changes; off: she has theirs again.
func set_has_own(on: bool) -> void:
	_set_own(chosen().duplicate() if on else null)
	g.saveData.saveCharData()


## `group` "": all of them. For her if she has a voice of her own, else for all characters.
func choose(group: String, key: String) -> void:
	var names := chosen().duplicate()
	for i in names.size():
		if group in ["", GROUPS.keys()[i]]:
			names[i] = key
	if has_own():
		_set_own(names)
		g.saveData.saveCharData()
	else:
		set_setting("all", ",".join(names))


func _field():
	return ",".join(_own) if _own != null else null


func _load_field(v: String) -> void:
	_set_own(_parse(v))


# ---------------------------------------------------------------- reading and putting in

func _tick() -> void:
	if g.modCatalog.voices.size() != _known_swfs:
		_list()
	if _thread != null and not _thread.is_alive():
		_take(_thread.wait_to_finish())
		_thread = null
	if _dirty:
		_dirty = false
		for key in chosen():
			var p = find(key)
			if p != null and not p.loaded:
				_dirty = true   # (put in when it is read)
				_read(p)
				break
		_put_in()
	elif _sample != "":
		_play_sample()


func _read(p) -> void:
	if _thread != null:
		return
	_reading = p
	if use_thread:
		_thread = Thread.new()
		_thread.start(VoicePack.read.bind(p.files, _originals, _levels, p.gains), Thread.PRIORITY_LOW)
	else:
		_take(VoicePack.read(p.files, _originals, _levels, p.gains))


func _take(r: Dictionary) -> void:
	_reading.sounds = r["sounds"]
	_reading.gains = r["gains"]
	for kind in r["bad"]:   # (not tried again until a rescan)
		_reading.files[kind] = _reading.files[kind].filter(func(f): return not f in r["bad"][kind])
		if _reading.files[kind].is_empty():
			_reading.files.erase(kind)
	_reading.loaded = true
	_reading = null
	_dirty = true


func _unload(p) -> void:   # (its gains are kept)
	p.sounds = {}
	p.loaded = false


## Before a rescan: the voice is read again (its files may have changed)
func _retire(p) -> void:
	if p != _reading:
		_unload(p)
		p.gains = {}


## Puts in the chosen voices that are read; a group whose voice is still being read keeps its sounds until then.
func _put_in() -> void:
	var sc: SoundControl = g.soundControl
	var names := chosen()
	var used: Array = []
	for i in names.size():
		var p = find(names[i])
		if p != null:
			used.append(p)
			if not p.loaded:
				continue
		for kind in GROUPS.values()[i]:
			var list: Array = p.sounds.get(kind, []) if p != null else []
			for s in list:
				s.gain = p.volume * (p.gains[kind] if get_setting("level") else 1.0)
			if list.is_empty():
				list = _originals[kind]
			if sc.getSounds(kind) != list:
				sc.setSounds(kind, list)
			if kind in BREATHS:
				sc.breathScales[StringName(kind)] = _length(list) / _length(_originals[kind])
	for p in packs:
		if p.loaded and not p in used:
			_unload(p)


static func _length(list: Array) -> float:
	var t := 0.0
	for s in list:
		t += s.length
	return t / list.size()


# ---------------------------------------------------------------- menu

func _add_menu() -> void:
	var scope := func(): return "character" if has_own() else "global"
	menu_control("her", "Voice", _picker("", "Voice",
		"Her sounds: the game's own, or a voice from Mods/Voices (a folder of sound files, or a pack of the Loader mod audioreplacer).",
		{"id": "voice", "scope": scope, "keywords": "sound audio moan replacer pack"}))
	menu_control("her", "Voice", {"type": "custom", "label": "", "build": _info, "visible": func(): return _info_text() != ""})
	menu_control("her", "Voice", MenuSchema.toggle("Only for her",
		"On: she keeps this voice, and other characters keep theirs. Off: she has the voice chosen for all characters.",
		has_own, set_has_own, {"id": "voice_own", "scope": "character"}))
	menu_control("her", "Voice", MenuSchema.setting_control(self, "level", {"level": "detail"}))
	for grp in GROUPS:
		menu_control("her", "Voice", _picker(grp, LABELS[grp][0], LABELS[grp][1],
			{"id": "voice_" + grp, "scope": scope, "level": "detail"}))
	menu_control("her", "Voice", MenuSchema.actions("", "", [["Rescan", func(): rescan(true),
		"Looks at Mods/Voices again (after you add or change files)."]], {"level": "detail"}))


func _picker(group: String, label: String, tip: String, extra: Dictionary) -> Dictionary:
	return MenuSchema.choice(label, tip, func(): return [ORIGINAL] + packs.map(func(p): return p.name),
		func(): return shown(group), func(v: String): choose(group, _key_of(v)),
		extra.merged({"dropdown": true, "side": ["▶", func(): sample(group), "Plays one of these sounds."]}))


func _key_of(shown_name: String) -> String:
	for p in packs:
		if p.name == shown_name:
			return p.key
	return VANILLA


## The name of a group's voice ("": of all groups)
func shown(group: String) -> String:
	var names := chosen()
	if group != "":
		names = [names[GROUPS.keys().find(group)]]
	elif names.any(func(n): return n != names[0]):
		return MIXED
	if names[0] == VANILLA:
		return ORIGINAL
	var p = find(names[0])
	return p.name if p != null else names[0] + MISSING


func _info() -> Control:
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_color_override("font_color", MenuTheme.MUTED)
	l.set_meta("refresh", func(): l.text = _info_text())
	return l


## Who made the voices in use
func _info_text() -> String:
	var by: Array = []
	for key in chosen():
		var p = find(key)
		if p != null and p.author != "":
			var t := "%s by %s" % [p.name, p.author]
			if not t in by:
				by.append(t)
	return ", ".join(by)


## Plays one sound of a group ("": of her breaths, gags or coughs), once the chosen voice is in.
func sample(group: String) -> void:
	_sample = group if group != "" else SAMPLE_GROUPS.pick_random()


func _play_sample() -> void:
	_stop_sample()
	var list: Array = g.soundControl.getSounds(GROUPS[_sample].pick_random())
	_sample = ""
	_sample_channel = SoundControl._play(list.pick_random(), 0.8, 0.0)


func _stop_sample() -> void:
	if _sample_channel != null:
		_sample_channel.stop()
	_sample_channel = null
