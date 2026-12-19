extends RefCounted
## One voice (src/ext/voices): a folder of sounds in Mods/Voices, or a pack made for the Loader mod audioreplacer (a
## .swf anywhere in Mods; ModCatalog finds those, only its name, author and sounds are read: its code does not run).
##
## A folder holds one folder per kind of sound, named like the game's lists (SoundControl.SOUNDS: "gag", "normalBreath"
## or "Normal breath", ...), with any number of .mp3, .ogg or .wav files. Files directly in it count by their name: a
## kind and a number ("gag 3.wav") or the game's own name for the sound ("3052_sfxGag1.mp3", as in audioreplacer's
## source folders). Kinds without files keep the game's sounds. voice.cfg (optional): name, author, volume.

const EXTENSIONS := ["mp3", "ogg", "wav"]
## Levels: 50 ms windows; the ones more than 20 dB under the clip's loudest are pauses and do not count
const WINDOW_S := 0.05
const PAUSE := 0.01
const MEASURE_EVERY := 4     # (every 4th sample: the loudness is the same to half a dB or so)
const SHORT_S := 0.6         # (a clip up to this long: every sample)
const MEASURE_S := 30.0   # (of a long clip, the first part)
const MAX_BOOST_DB := 24.0
const MIN_LENGTH_S := 0.02   # shorter: not a sound (a broken file; a breath of no length would repeat at once)

var key := ""      # as saved: its name without anything but letters and digits (as audioreplacer saves it)
var name := ""
var author := ""
var path := ""
var volume := 1.0
var files: Dictionary = {}    # kind -> sound file paths
var sounds: Dictionary = {}   # while it is loaded: kind -> Array of FlashSound
var gains: Dictionary = {}    # kind -> the gain that brings it to the game's own loudness, kept once it is measured
var loaded := false

static var _kinds: Dictionary = {}   # the game's sound name, lower case -> [kind, its place in the list]
static var _sfx: RegEx = RegEx.create_from_string("(?i)sfx[a-z]+\\d*")
static var _marks: RegEx = RegEx.create_from_string("[^A-Za-z0-9]")


static func clean(s: String) -> String:
	var c := _marks.sub(s, "", true)
	if c != "":
		return c
	for ch in [",", ";", ":", " ", "\t"]:   # (a name in another script: what a character code can hold of it)
		s = s.replace(ch, "")
	return s


## The kind and place of one of the game's sounds by a file or class name that contains its name; [] if it is none
static func _kind_of(n: String) -> Array:
	if _kinds.is_empty():
		for kind in SoundControl.SOUNDS:
			for i in SoundControl.SOUNDS[kind].size():
				_kinds[SoundControl.SOUNDS[kind][i].to_lower()] = [kind, i]
	var m := _sfx.search(n)
	return _kinds.get(m.get_string().to_lower(), []) if m != null else []


## The kind a folder or file name names ("Normal breath", "gag 3"); "" if none
static func _named_kind(n: String) -> String:
	var c := clean(n).to_lower().rstrip("0123456789")
	for kind in SoundControl.SOUNDS:
		if c == kind.to_lower():
			return kind
	return ""


# ---------------------------------------------------------------- folders

## The voices in `dir` and its subfolders.
static func in_folder(dir: String, out: Array = []) -> Array:
	if not DirAccess.dir_exists_absolute(dir):
		return out
	for sub in DirAccess.get_directories_at(dir):
		var p = _folder(dir.path_join(sub))
		if p != null:
			out.append(p)
		else:
			in_folder(dir.path_join(sub), out)
	return out


static func _folder(dir: String):
	var pack = new()
	pack.path = dir
	pack.name = dir.get_file()
	var src := dir
	if pack._collect(dir).is_empty() and DirAccess.dir_exists_absolute(dir.path_join("source")):
		src = dir.path_join("source")   # an audioreplacer pack's project folder: its sounds are in "source"
	pack.files = pack._collect(src)
	if pack.files.is_empty():
		return null
	for line in FileAccess.get_file_as_string(dir.path_join("voice.cfg")).split("\n") \
			if FileAccess.file_exists(dir.path_join("voice.cfg")) else PackedStringArray():
		var kv := line.split("=", true, 1)
		if kv.size() < 2:
			continue
		var v := kv[1].strip_edges().trim_prefix("\"").trim_suffix("\"")
		match kv[0].strip_edges().to_lower().trim_prefix("\ufeff"):
			"name":
				if v != "":
					pack.name = v
			"author":
				pack.author = v
			"volume":
				if v.is_valid_float():
					pack.volume = clampf(v.to_float(), 0.0, 4.0)
	return pack


func _collect(dir: String) -> Dictionary:
	var out := {}
	var named := {}   # kind -> [[place, path]]: the game's own names, in the game's order
	for f in _sound_files(dir):
		var k := _kind_of(f.get_basename())
		if not k.is_empty():
			named.get_or_add(k[0], []).append([k[1], dir.path_join(f)])
			continue
		var kind := _named_kind(f.get_basename())
		if kind != "":
			out.get_or_add(kind, []).append(dir.path_join(f))
	for kind in named:
		named[kind].sort_custom(func(a, b): return a[0] < b[0])
		out[kind] = named[kind].map(func(e): return e[1]) + out.get(kind, [])
	for sub in DirAccess.get_directories_at(dir):
		var kind := _named_kind(sub)
		if kind != "":
			for f in _sound_files(dir.path_join(sub)):
				out.get_or_add(kind, []).append(dir.path_join(sub).path_join(f))
	return out


static func _sound_files(dir: String) -> Array:
	var l := Array(DirAccess.get_files_at(dir)).filter(func(f): return f.get_extension().to_lower() in EXTENSIONS)
	l.sort_custom(func(a, b): return a.naturalnocasecmp_to(b) < 0)
	return l


# ---------------------------------------------------------------- audioreplacer packs

## What ModCatalog keeps of a converted .swf (FlashSwfMod) that is an audioreplacer pack: {"name", "author", "sounds":
## kind -> files in the conversion's folder}; {} if it is another mod.
static func swf_info(mod) -> Dictionary:
	var cls: String = mod.library.document_class
	var a: FlashAbc = mod._abc_for(cls)
	var consts := a.slot_defaults(cls) if a != null else {}
	if not consts.get("audioname") is String:
		return {}
	var found := {}
	for c in mod.library.classes:
		var k := _kind_of(str(c).get_slice("_mp3", 0))
		var f := str(mod.library.get_char(int(mod.library.classes[c])).get("file", ""))
		if not k.is_empty() and f != "":
			found.get_or_add(k[0], []).append([k[1], f])
	for kind in found:
		found[kind].sort_custom(func(x, y): return x[0] < y[0])
		found[kind] = found[kind].map(func(e): return e[1])
	var author = consts.get("myaudioauthor")
	return {"name": consts["audioname"], "author": author if author is String else "", "sounds": found}


## `info`: swf_info with "dir" (the conversion's folder) and "path" (the .swf)
static func from_swf(info: Dictionary):
	var pack = new()
	pack.path = info["path"]
	pack.name = str(info["name"]).strip_edges()
	if pack.name == "":
		pack.name = pack.path.get_file().get_basename()
	pack.author = str(info.get("author", ""))
	for kind in info["sounds"]:
		pack.files[kind] = info["sounds"][kind].map(func(f): return str(info["dir"]).path_join(f))
	return pack


# ---------------------------------------------------------------- loading (on a thread)

## Reads a voice's files: {"sounds": kind -> Array of FlashSound, "gains": kind -> gain, "bad": kind -> files that
## cannot be read}. `levels`: the game's own
## loudness per kind in dB (filled from `originals`, kind -> Array of FlashSound, the first time). `known`: the gains
## measured the last time it was read (measuring is nearly all the work).
static func read(kind_files: Dictionary, originals: Dictionary, levels: Dictionary, known := {}) -> Dictionary:
	var out := {"sounds": {}, "gains": known.duplicate(), "bad": {}}
	for kind in kind_files:
		var list: Array = []
		for f in kind_files[kind]:
			var s := FlashSound.from_file(f)
			if s != null and s.length >= MIN_LENGTH_S * 1000.0:
				list.append(s)
			else:
				out["bad"].get_or_add(kind, []).append(f)
				print("voices: cannot read %s" % f)
		if list.is_empty():
			continue
		out["sounds"][kind] = list
		if known.has(kind):
			continue
		if not levels.has(kind):
			levels[kind] = _level(originals.get(kind, []))
		var l := _level(list)
		var gain := 1.0
		if not is_nan(l) and not is_nan(levels[kind]):
			gain = db_to_linear(minf(levels[kind] - l, MAX_BOOST_DB))
			if gain > 1.0:   # louder only as far as its loudest clip has room
				gain = maxf(1.0, minf(gain, 1.0 / maxf(_peak(list), 0.0001)))
		out["gains"][kind] = gain
	return out


## The median loudness of the clips in dB (NAN: silence)
static func _level(list: Array) -> float:
	var dbs: Array = []
	for s in list:
		var sq := _mean_square(s.stream)
		if sq > 0.0:
			dbs.append(linear_to_db(sqrt(sq)))
	dbs.sort()
	return dbs[dbs.size() / 2] if not dbs.is_empty() else NAN


## The mean square of a clip without its pauses
static func _mean_square(stream: AudioStream) -> float:
	var squares: Array = []
	_decode(stream, MEASURE_EVERY if stream.get_length() > SHORT_S else 1, func(b: PackedVector2Array):
		var sq := 0.0
		for v in b:
			var x := (v.x + v.y) * 0.5
			sq += x * x
		squares.append(sq / b.size()))
	if squares.is_empty():
		return 0.0
	var top: float = squares.max()
	var sum := 0.0
	var n := 0
	for sq in squares:
		if sq >= top * PAUSE:
			sum += sq
			n += 1
	return sum / n


## The highest peak of the clips (every sample: a short click's peak is easily missed)
static func _peak(list: Array) -> float:
	var peak := [0.0]
	for s in list:
		_decode(s.stream, 1, func(b: PackedVector2Array):
			var top := 0.0
			for v in b:
				top = maxf(top, maxf(absf(v.x), absf(v.y)))
			peak[0] = maxf(peak[0], top))
	return peak[0]


## Decodes a clip (every `step`th sample) and calls `each` with each window of it.
static func _decode(stream: AudioStream, step: int, each: Callable) -> void:
	var pb := stream.instantiate_playback()
	pb.start(0.0)
	var rate := AudioServer.get_mix_rate() / step
	var left := int(minf(stream.get_length(), MEASURE_S) * rate)
	var window := int(rate * WINDOW_S)
	while left > 0:
		var b: PackedVector2Array = pb.mix_audio(step, mini(window, left))
		if b.is_empty():
			return
		left -= b.size()
		each.call(b)
