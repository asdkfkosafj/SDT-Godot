extends RefCounted
## Checks of her voices (src/ext/voices): folders of small sounds made here (one sound, uneven cum sounds, the game's
## own file names) and a stand-in for an audioreplacer pack are found, read, put in while sounds play, levelled and
## taken out again; breathing takes as much air as with the game's sounds; her code keeps the voice, also one that is not
## installed. Run by tools/regress.sh; prints "VOICE CHECKS: n passed, m failed".

const FIELD := "audioreplacerLibrary"

var _pass := 0
var _fail := 0
var v: SDTExtension = null
var sc: SoundControl = null
var _orig: Dictionary = {}
var _swap := 0


func _check(name: String, ok: bool, detail = "") -> void:
	if ok:
		_pass += 1
	else:
		_fail += 1
	print("CHECK %s %s%s" % ["ok  " if ok else "FAIL", name, "" if ok or str(detail) == "" else " (%s)" % str(detail)])


## A tone of `seconds` at `amp` (0..1), with as much silence after it
func _wav(path: String, seconds: float, amp: float, silence := 0.0) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var rate := 22050
	var data := PackedByteArray()
	data.resize(int((seconds + silence) * rate) * 2)
	for i in int(seconds * rate):
		data.encode_s16(i * 2, int(sin(i * TAU * 440.0 / rate) * amp * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	w.save_to_wav(path)


func _make() -> void:
	var dir := Flash.mods_dir("Voices")
	var tiny := dir.path_join("Sub folder/Tiny One")
	_wav(tiny.path_join("gag/any name.wav"), 0.3, 0.02, 1.0)
	_wav(tiny.path_join("Fast breath/a.wav"), 1.6, 0.3)
	_wav(tiny.path_join("held/a.wav"), 0.2, 0.3)
	_wav(tiny.path_join("rub/a.wav"), 0.2, 0.3)
	_wav(tiny.path_join("cum/a.wav"), 0.5, 0.3)
	_wav(tiny.path_join("down 1.wav"), 0.2, 0.3)
	for i in 3:
		_wav(tiny.path_join("cumInside/%d.wav" % i), 1.0 + i, 0.3)
	_write(tiny.path_join("cough/broken.mp3"), "not a sound")
	var named := dir.path_join("named")
	for n in ["3052_sfxGag10", "3053_sfxGag2", "3054_sfxGag1", "3060_sfxWretch1", "12_sfxCoughBreathe10", "sfxCumInside2"]:
		_wav(named.path_join("source/%s.wav" % n), 0.2, 0.9)
	_wav(named.path_join("original sdt sounds/sfxGag1.wav"), 0.2, 0.3)
	_write(named.path_join("voice.cfg"), "[voice]\nname = \"Named, Voice\"\nauthor=Somebody\nvolume = 0.5\n")
	_wav(dir.path_join("Vanilla/gag/a.wav"), 0.2, 0.3)
	_write(dir.path_join("no voice/readme.txt"), "nothing")


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func step(frame: int) -> void:
	match frame:
		5:
			Flash.stage.getChildAt(0).playClicked()
		20:
			v = Extensions.get_extension("voices")
			sc = g.soundControl
			for kind in SoundControl.SOUNDS:
				_orig[kind] = sc.getSounds(kind).duplicate()
			_check("without voices: the game's sounds, her code has no voice", v.enabled and v.packs.is_empty()
				and v.shown("") == "Original" and not FIELD in CharacterCode.make(false))
			_check("the game's lists", _orig["normalBreath"].size() == 11 and _orig["suck"].size() == 20
				and _orig["grab"].size() == 1 and sc.breathScales.get(&"fastBreath") == 1.0)
			_make()
			v.rescan()
		22:
			_found()
			v.choose("", v.find("TinyOne").key)
		24:
			_tiny()
			_cum()
			_places()
			_air()
			v.choose("", "NamedVoice")
		26:
			_named()
			_codes()
		30:
			_pack()
		34:
			_check("a pack of the Loader mod: in use", sc.gag.size() == 2 and sc.gag != _orig["gag"], sc.gag.size())
			v.choose("", "vanilla")
		36:
			_original("back to the original")
			_check("a file that cannot be read is tried once", not v.find("TinyOne").files.has("cough"))
			_check("a voice not in use is let go, its loudness kept", v.packs.all(func(p): return not p.loaded and p.sounds.is_empty())
				and v.find("TinyOne").gains.get("gag", 0.0) > 3.0)
			# swaps while every repeating sound plays
			g.her.held = true
			sc.beingHeld = false
			sc.startHolding()
			sc.startRub()
			sc.startBreathing()
			sc.queuedCoughs = 5
			sc.playOpenCough()
		_ when frame > 36 and frame < 200:
			if frame % 8 == 0:
				_swap += 1
				v.choose("", ["TinyOne", "NamedVoice", "vanilla"][_swap % 3])
				sc.playCum(_swap % 2 == 0)
			elif frame % 8 == 4:
				sc.switchCumInside()
				v.sample(["", "cum", "contact", "throat"][_swap % 4])
			elif frame % 8 == 6:
				sc.switchCumOutside()
		200:
			v.choose("", "TinyOne")
		202:
			_check("swaps while sounds play: they go on", sc.gag.size() == 1 and sc.rubSC != null and sc.beingHeld
				and sc.currentHoldSound._player != null)
			v.set_has_own(true)
			Extensions.set_enabled("voices", false)
			_original("switched off")
			_check("switched off: her code keeps the voice", "%s:TinyOne,TinyOne" % FIELD in CharacterCode.make(false))
			Extensions.set_enabled("voices", true)
		204:
			_check("switched on again: the voice is back", sc.gag.size() == 1 and v.has_own())
			Extensions.set_vanilla_mode(true)
			_original("Vanilla mode")
			print("VOICE CHECKS: %d passed, %d failed" % [_pass, _fail])
			Flash.get_tree().quit(1 if _fail > 0 else 0)


func _original(when: String) -> void:
	_check("%s: the game's own sounds" % when, SoundControl.SOUNDS.keys().all(func(k): return sc.getSounds(k) == _orig[k])
		and sc.breathScales.values().all(func(x): return x == 1.0), sc.breathScales)


func _found() -> void:
	var names: Array = v.packs.map(func(p): return p.name)
	_check("voices found by name, also in subfolders", names == ["Named, Voice", "Tiny One", "Vanilla voice"], names)
	var n = v.find("NamedVoice")
	_check("voice.cfg: name, author, volume", n != null and n.author == "Somebody" and n.volume == 0.5)
	_check("the game's file names: their kinds, in the game's order", n.files.keys().size() == 3
		and n.files["gag"].map(func(f): return f.get_file()) == ["3054_sfxGag1.wav", "3053_sfxGag2.wav", "3052_sfxGag10.wav"]
		and n.files.has("suddenBreath") and n.files.has("cumInside"), n.files)
	_check("a voice's name in any case", v.find("namedvoice") == n and v.find("vanilla") == null)


func _tiny() -> void:
	_check("a voice of few sounds: its kinds", sc.gag.size() == 1 and sc.cumInside.size() == 3 and sc.down.size() == 1
		and sc.rub != _orig["rub"][0])
	_check("a voice of few sounds: the others, and one whose file is broken, are the game's",
		sc.cough == _orig["cough"] and sc.grab == _orig["grab"][0] and sc.lick == _orig["lick"])
	var quiet: FlashSound = sc.gag[0]
	_check("a quiet sound is played louder", quiet.gain > 3.0 and quiet.gain <= 24.0, quiet.gain)
	var ch := quiet.play(0.0, 0, FlashSoundTransform.new(0.5, 0))
	_check("the channel plays it so", is_equal_approx(db_to_linear(ch._player.volume_db), 0.5 * quiet.gain))
	ch.stop()
	v.set_setting("level", false)
	v._put_in()
	_check("the same loudness off: as it is", quiet.gain == 1.0)
	v.set_setting("level", true)
	v._put_in()
	for i in 20:
		sc.playGag(0.5)
		sc.playDown(0.5, 20.0)


## One sound outside her mouth, three in it
func _cum() -> void:
	for i in 30:
		sc.playCum(i % 2 == 0)
		sc.switchCumInside()
		sc.switchCumOutside()
	_check("cum sounds of uneven number: both play", sc.currentCum != null and sc.currentCum._player != null)
	sc.playCum(false)
	sc.cumPlaying = 2
	sc._cumStart -= 1500   # (the short one outside is over)
	sc.switchCumInside()
	_check("cum: the longer sound goes on where it is", is_equal_approx(sc.currentCum.position, 1500.0), sc.currentCum.position)
	sc.switchCumOutside()
	_check("cum: a sound that is over does not start again", sc.currentCum._player == null)
	sc.switchCumInside()
	_check("cum: back to the longer one", sc.currentCum._player != null)
	sc.currentCum.stop()


## Extensions that play sounds by their place in the game's lists
func _places() -> void:
	var mm = Extensions.get_extension("moremoods")
	_check("a place past a short list counts round", SoundControl.nth(sc.gag, 14) == sc.gag[0]
		and SoundControl.nth(_orig["gag"], 14) == _orig["gag"][14] and SoundControl.nth([], 3) == null)
	var n := Flash._active_channels.size()
	mm.behaviour._play_gag([2, 5, 7, 10], true, 0.5)
	_check("moremoods' gags with one gag", Flash._active_channels.size() == n + 1)


## The air a breath takes back per second is the game's
func _air() -> void:
	var was := [g.breathing, g.currentBreathLevel, g.breathLevel, g.her.passedOut]
	g.breathing = true
	g.her.passedOut = false
	var per_s := []
	for list in [_orig["fastBreath"], sc.fastBreath]:
		sc.setSounds("fastBreath", list)
		sc.breathScales[&"fastBreath"] = v._length(list) / v._length(_orig["fastBreath"])
		g.currentBreathLevel = g.breathLevelMax - 1.0
		g.breathLevel = g.currentBreathLevel
		sc.newRandomBreath()
		per_s.append((g.breathLevelMax - 1.0 - g.currentBreathLevel) / v._length(list))
	_check("long breaths take back as much air in the same time", sc.breathScales[&"fastBreath"] > 1.5
		and is_equal_approx(per_s[0], per_s[1]), per_s)
	sc.stopBreathing(true)
	g.breathing = was[0]
	g.currentBreathLevel = was[1]
	g.breathLevel = was[2]
	g.her.passedOut = was[3]


func _named() -> void:
	_check("another voice: kinds it lacks are the game's again", sc.gag.size() == 3 and sc.cum == _orig["cum"]
		and sc.fastBreath == _orig["fastBreath"] and sc.rub == _orig["rub"][0] and sc.breathScales[&"fastBreath"] == 1.0)
	_check("its own volume, and loud sounds quieter", sc.gag[0].gain > 0.0 and sc.gag[0].gain < 0.5, sc.gag[0].gain)


func _codes() -> void:
	_check("the voice of all characters is not in her code", not FIELD in CharacterCode.make(false))
	var plain: String = CharacterCode.make(false)
	v.set_has_own(true)
	v.choose("gag", "TinyOne")
	var want := FIELD + ":NamedVoice,TinyOne,NamedVoice,NamedVoice,NamedVoice,NamedVoice"
	var code: String = CharacterCode.make(false)
	_check("her own voice in her code, a name per group", want in code, code.right(120))
	_check("the menu: Mixed, and each group's", v.shown("") == "Mixed" and v.shown("gag") == "Tiny One")
	CharacterCode.apply(plain, false)
	_check("a full code without it: she has the voice of all", not v.has_own() and v.shown("") == "Named, Voice")
	CharacterCode.apply(code, false)
	_check("a code with it: her own again", v.has_own() and v.shown("gag") == "Tiny One")
	CharacterCode.apply("mood:Happy", false)
	_check("a partial code leaves it", v.has_own())
	CharacterCode.apply(plain + ";%s:Not Here,vanilla,tinyone" % FIELD, false)
	code = CharacterCode.make(false)
	_check("a voice not installed, and a short field: names kept", FIELD + ":Not Here,vanilla,tinyone,vanilla,vanilla,vanilla" in code, code.right(120))
	v._put_in()
	_check("a voice not installed: the game's sounds", sc.suddenBreath == _orig["suddenBreath"]
		and v.shown("breath") == "Not Here (missing)" and v.shown("cough") == "Tiny One" and v.shown("cum") == "Original")
	CharacterCode.apply(plain, false)


## ModCatalog's note of a pack, as it reads one from a .swf (VoicePack.swf_info); the same file twice is one voice
func _pack() -> void:
	var dir := Flash.mods_dir("Voices").path_join("named/source")
	var info := {"name": "Loader Pack", "author": "Modder", "dir": dir, "sounds": {"gag": ["3053_sfxGag2.wav", "3054_sfxGag1.wav"]}}
	g.modCatalog.voices.append(info.merged({"path": "b/pack.swf"}))
	g.modCatalog.voices.append(info.merged({"path": "a/pack copy.swf"}))
	g.modCatalog.voices.append(info.merged({"path": "c/other.swf", "dir": dir + "/../source"}, true))
	v._list()
	var names: Array = v.packs.map(func(p): return p.name)
	_check("packs of the Loader mod: one per file, names apart", names == ["Loader Pack", "Loader Pack 2", "Named, Voice",
		"Tiny One", "Vanilla voice"], names)
	v.choose("", "LoaderPack")
	_check("who made it", v._info_text() == "Loader Pack by Modder", v._info_text())
