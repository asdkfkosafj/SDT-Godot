class_name FlashSwfMod
extends RefCounted
## Runtime support for SWF mods (the original game's art-only .swf mods): converts a SWF into a library like the
## base game's (tools/swfconv, here with the native SWFFile reader / rasteriser instead of FFDec), caches it in
## user://modcache/<hash>/, and instantiates its symbols, running their timeline frame scripts with FlashAbc.
## Registered as a FlashLoader handler, so Loader.load("x.swf") gives the mod's main timeline as `content`.

## Folder of the converted mods (main.gd --mod-cache=<folder> points tests elsewhere).
static var cache_root := "user://modcache"
## Bump when the converter output changes, so cached conversions are redone.
## 2: "ma" (a shape's most opaque alpha, masks use the geometry); 3: COSTUME_FILL_GROW; 4: shape images are lossless
## WebP with their transparent edges already filled in (half the size of PNG, and no fix_alpha_edges when loading);
## 6: the colour fills also as drawn (an entry's "drawn" flag: the image <img><DRAWN_SUFFIX>); 7: shapes placed only
## as clip masks are rendered from their geometry (_clip_mask_shapes); 8: shapes drawn with the ALPHA blend mode keep
## their coverage and their fill's alpha apart (_blend_shapes "alpha", an entry's "as" flag); 9: shapes drawn with the
## ERASE blend mode are grown like the colour fills they cut (_blend_shapes "erase"); 10: embedded fonts are written as
## font files (fonts/<id>.ttf by TTF_WRITER, or DefineFont4's own OpenType font), so text fields use them.
const CONVERTER_VERSION := 10
## Conversions by an older converter that stay current unless their library.json holds one of these texts (what that
## version changed matters only for them): version -> texts. Not every mod is converted again for a change few use.
const STILL_CURRENT := {7: ['"bl":"alpha"', '"bl":"erase"', '"t":"font"'], 8: ['"bl":"erase"', '"t":"font"'],
	9: ['"t":"font"']}
const TTF_WRITER := preload("res://flash/ttf_writer.gd")
## A font entry's mark (library.json) when the native library had no SWFFile.get_font: is_converted then asks for the
## conversion again once it has.
const FONT_UNREAD := '"unread":true'
## Costume colour fills (the shapes inside sprites named rgbFill / rgbFill2) are rendered twice: grown outward by
## this many pixels (at 1x, solid parts only, see SWFFile.render), and as drawn (entry "drawn": the image named with
## DRAWN_SUFFIX, same size and position). Shapes drawn with ERASE, which cut those fills, the same way. The game shows
## only the drawn images (FlashLibrary._use_drawn_fills, since 2026-12-04): the growth hid light seams where a piece's
## edge lies on her outline, but made clothes thicker than drawn, and those seams no longer show with the current
## converter. The grown images are unused until the converter stops writing them.
const COSTUME_FILL_GROW := 1.5
const COSTUME_FILLS := ["rgbFill", "rgbFill2"]
const DRAWN_SUFFIX := "d"
## Classes of the SDT mod kit implemented natively (the mod's compiled copies are ignored).
const KIT_CLASSES := {"SDTMods.ModPackage": "res://src/SDTMods/ModPackage.gd"}

var library: FlashLibrary
var abc: Array[FlashAbc] = []
var _short_ids: Dictionary = {}    # short class name -> symbol id (-1: none); mod code looks names up each frame
var _has_global: Dictionary = {}   # name -> abc_has_global answer (the library and its ABC do not change)


static func register() -> void:
	if ClassDB.class_exists(&"SWFFile"):
		FlashLoader.preparers.append(_loader_prepare)
		FlashLoader.handlers.append(_loader_handler)


static func is_swf(bytes: PackedByteArray) -> bool:
	return bytes.size() >= 8 and bytes[1] == 0x57 and bytes[2] == 0x53 and (bytes[0] == 0x43 or bytes[0] == 0x46)


static func _loader_handler(path: String, bytes: PackedByteArray) -> FlashDisplayObject:
	if not is_swf(bytes):
		return null  # not CWS / FWS
	var mod := load_mod(bytes, path)
	if mod == null:
		return null
	return mod.instantiate_root()


## Set when the game quits: conversions on worker threads stop at the next symbol (ModCatalog.shutdown). A stopped
## conversion writes no library.json, so the mod is converted again next time.
static var stop_converting := false
static var _loaded: Dictionary = {}   # digest -> FlashSwfMod (each file's library is loaded once)

## Conversions run on the converter's own threads, shared by the mod scan (ModCatalog) and the Loader, so a mod is
## converted once. Not Godot's WorkerThreadPool: a thread waiting there for one of its tasks (the main thread loading
## a texture) may run a queued task itself, and a conversion takes up to a minute. Not in headless runs (tests):
## there a mod converts when it is loaded, so runs repeat exactly.
static var async_conversion: bool = DisplayServer.get_name() != "headless"
## How many mods convert at once in the background (the scan of the collection), and how many more for the mods the
## player waits for (her character's): those never wait behind a big mod of the collection.
static var converter_threads: int = clampi(OS.get_processor_count() / 4, 2, 8)
## cache dir -> {"name", "bytes", "scale", "done"}; done is set by its thread. Changed only under _lock: the
## converter threads look jobs up in it (a Dictionary changed while another thread reads it corrupts memory: a scan
## that queued and collected jobs while the threads ran crashed the game).
static var _jobs: Dictionary = {}
## Per kind (0 background, 1 urgent): cache dirs waiting for a thread (next first), the threads, one semaphore post
## per queued job (and one per thread to stop them).
static var _queues: Array = [[], []]
static var _threads: Array = [[], []]
static var _work: Array = [Semaphore.new(), Semaphore.new()]
static var _lock := Mutex.new()      # the queues and the jobs' "done"


## Starts converting a mod on a converter thread unless it is converted or converting already; returns its cache
## dir. urgent: a mod the player waits for (her character's) goes ahead of the scan of the whole collection.
static func convert_async(bytes: PackedByteArray, source_path: String, urgent := false) -> String:
	var digest := _sha256(bytes)
	var dir := cache_root.path_join(digest)
	if _loaded.has(digest):   # loaded already: converted
		return dir
	if _jobs.has(dir):
		if urgent:   # queued by the scan and not started yet: it moves to the urgent threads
			_lock.lock()
			var moved: bool = _queues[0].has(dir)
			if moved:
				_queues[0].erase(dir)
			_lock.unlock()
			if moved:
				_enqueue(dir, 1)
		return dir
	if is_converted(dir):
		return dir
	var job := {"name": source_path.get_file() if source_path != "" else dir.get_file(), "bytes": bytes,
		"scale": Flash.base_library.scale if Flash.base_library else 2.0, "done": false}
	_fast_webp()
	_lock.lock()
	_jobs[dir] = job
	_lock.unlock()
	_enqueue(dir, 1 if urgent else 0)
	return dir


static func _enqueue(dir: String, kind: int) -> void:
	_lock.lock()
	_queues[kind].push_back(dir)
	_lock.unlock()
	while _threads[kind].size() < converter_threads:
		var t := Thread.new()
		t.start(_thread_main.bind(kind), Thread.PRIORITY_LOW)
		_threads[kind].append(t)
	_work[kind].post()


static func _thread_main(kind: int) -> void:
	while true:
		_work[kind].wait()
		_lock.lock()
		var q: Array = _queues[kind]
		var dir = q.pop_front() if not q.is_empty() else null
		var job: Dictionary = _jobs.get(dir, {}) if dir != null else {}
		_lock.unlock()
		if stop_converting:
			return
		if job.is_empty():
			continue
		var t0 := Time.get_ticks_msec()
		if convert_swf(job["bytes"], dir, job["scale"]):
			print("SWF mod converted: %s (%d ms, converter thread)" % [job["name"], Time.get_ticks_msec() - t0])
		_lock.lock()
		job["done"] = true
		_lock.unlock()


## Whether the conversion into `dir` is still running or waiting; a finished one is collected here (once).
static func converting(dir: String) -> bool:
	var job = _jobs.get(dir)
	if job == null:
		return false
	_lock.lock()
	var done: bool = job["done"]
	_lock.unlock()
	if not done:
		return true
	_lock.lock()
	_jobs.erase(dir)
	_lock.unlock()
	return false


## Waits for the conversion into `dir` (load_mod needs it now): a queued one is converted here, on this thread.
static func _wait_for(dir: String) -> void:
	_lock.lock()
	var queued := false
	for q in _queues:
		if q.has(dir):
			q.erase(dir)
			queued = true
	_lock.unlock()
	if queued:
		var job: Dictionary = _jobs[dir]
		convert_swf(job["bytes"], dir, job["scale"])
		_lock.lock()
		_jobs.erase(dir)
		_lock.unlock()
		return
	while converting(dir):
		OS.delay_msec(5)


## File names of the mods converting or waiting now.
static func converting_names() -> Array:
	var names: Array = []
	_lock.lock()
	for dir in _jobs:
		names.append(_jobs[dir]["name"])
	_lock.unlock()
	return names


## The game quits: running conversions stop at their next symbol and their threads are waited for (a thread still
## running GDScript while the engine shuts down crashes it).
static func stop_all() -> void:
	stop_converting = true
	for kind in 2:
		for t in _threads[kind]:
			_work[kind].post()
	for t in _save_threads:
		_save_work.post()
	for kind in 2:
		for t in _threads[kind]:
			t.wait_to_finish()
		_threads[kind].clear()
		_queues[kind].clear()
	for t in _save_threads:
		t.wait_to_finish()
	_save_threads.clear()
	_jobs.clear()
	for dir in _preloads:
		_preloads[dir]["thread"].wait_to_finish()
	_preloads.clear()


## Rendering a shape and saving its image (edge fill, then lossless WebP) is nearly all of a conversion's time, so
## both run on a few threads of their own, shared by all conversions (SWFFile.render is thread-safe). A conversion
## has at most SAVE_AHEAD shapes queued (so two conversions share the threads) and waits for its last ones before
## it writes library.json. The files are the same as when made one after another.
static var save_threads: int = clampi(OS.get_processor_count() - 2, 1, 12)
const SAVE_AHEAD := 24
const WEBP_METHOD_SETTING := "rendering/textures/webp_compression/compression_method"
static var _save_queue: Array = []   # [Callable, the conversion's Semaphore (posted when done)]
static var _save_threads: Array = []
static var _save_work := Semaphore.new()
static var _save_lock := Mutex.new()


## Queues a job (render and save one shape) on the save threads; `batch` is the conversion's
## {"done": Semaphore, "n": jobs queued and not waited for}.
## The fastest lossless WebP method for the conversions: encoding takes less than half the time, the files are about
## 13 % larger. Set while the game runs only (the editor's import of the game's own textures keeps project.godot's
## value), and on the main thread before a conversion starts (not on a converter thread while others read settings).
static var _webp_set := false


static func _fast_webp() -> void:
	if not _webp_set:
		_webp_set = true
		ProjectSettings.set_setting(WEBP_METHOD_SETTING, 0)


static func _save_async(job: Callable, batch: Dictionary) -> void:
	if batch["n"] >= SAVE_AHEAD:
		batch["done"].wait()
		batch["n"] -= 1
	_save_lock.lock()
	if stop_converting:   # the save threads stop (or stopped): nothing would run it
		_save_lock.unlock()
		return
	batch["n"] += 1
	_save_queue.push_back([job, batch["done"]])
	if _save_threads.size() < save_threads:
		var t := Thread.new()
		t.start(_save_main, Thread.PRIORITY_LOW)
		_save_threads.append(t)
	_save_lock.unlock()
	_save_work.post()


## Waits until every image the conversion queued is saved.
static func _save_wait(batch: Dictionary) -> void:
	while batch["n"] > 0:
		batch["done"].wait()
		batch["n"] -= 1


static func _save_main() -> void:
	while true:
		_save_work.wait()
		_save_lock.lock()
		var job = _save_queue.pop_front() if not _save_queue.is_empty() else null
		var stop := job == null and stop_converting   # (under the lock: _save_async queues nothing after this)
		_save_lock.unlock()
		if stop:
			return
		if job == null:
			continue
		if not stop_converting:
			job[0].call()
		job[1].post()


## Starts converting these mod files now, all at once and ahead of the scan (her character's mods, as soon as her
## code names them), so the Loader finds them done or nearly.
static func prefetch(paths: Array) -> void:
	if not async_conversion:
		return
	for p in paths:
		var bytes := FileAccess.get_file_as_bytes(p)
		if is_swf(bytes):
			convert_async(bytes, p, true)


## FlashLoader preparer: a SWF mod that is not converted yet converts on a worker thread, then is read there
## (preload_async), and the Loader finishes when it is done (port: converting on the main thread kept the screen
## black, 20 s and more for a big mod).
static func _loader_prepare(path: String, bytes: PackedByteArray) -> Callable:
	if not async_conversion or not is_swf(bytes):
		return Callable()
	var dir := convert_async(bytes, path, true)
	return func():
		if converting(dir):
			return true
		preload_async(dir, path)
		return preloading(dir)


static var _converted_dirs: Dictionary = {}   # dirs found converted (under _lock: preload threads ask too)


## True if 'dir' holds a conversion made by the current converter.
static func is_converted(dir: String) -> bool:
	_lock.lock()
	var known := _converted_dirs.has(dir)
	_lock.unlock()
	if known:   # (a conversion is only redone when it is not current)
		return true
	if not FileAccess.file_exists(dir.path_join("library.json")):
		return false
	# (not parsed: a big mod's library is megabytes of JSON, and this is asked each time a mod is put on)
	var text := FileAccess.get_file_as_string(dir.path_join("library.json"))
	var ok := _has_version(text, CONVERTER_VERSION)
	for v in STILL_CURRENT:
		if not ok and _has_version(text, v):
			ok = STILL_CURRENT[v].all(func(t: String): return text.find(t) < 0)
	# fonts converted by a native library that could not read them (_convert_font): again once it can
	if ok and text.find(FONT_UNREAD) >= 0 and ClassDB.class_has_method(&"SWFFile", &"get_font"):
		ok = false
	if ok:
		_lock.lock()
		_converted_dirs[dir] = true
		_lock.unlock()
	return ok


static func _has_version(text: String, v: int) -> bool:
	var key := '"converterVersion":%d' % v
	var at := text.find(key)
	return at >= 0 and at + key.length() < text.length() and text[at + key.length()] in [",", "}"]


## A converted mod's first use read its library.json (megabytes of JSON for a big ExtraMod mod) and decoded all its
## pictures (instantiate_root): 50-150 ms on the main thread, a hitch at each mod put on. preload_async does both on
## a thread of its own; the mod is taken in by preloading() once that is done (ModCatalog.apply and the Loader wait
## for it a frame or a few). Not in headless runs (async_conversion): there it is read when it is used.
static var _preloads: Dictionary = {}   # cache dir -> {"thread", "done" (set by the thread, under _lock), "lib", "abc", "name"}


## Starts reading the converted mod in `dir` on a thread, unless it is loaded or being read already.
static func preload_async(dir: String, source_path: String) -> void:
	if not async_conversion or _loaded.has(dir.get_file()) or _preloads.has(dir) or stop_converting:
		return
	var job := {"done": false, "lib": null, "abc": [], "name": source_path}
	var t := Thread.new()
	job["thread"] = t
	_preloads[dir] = job
	t.start(_preload_main.bind(dir, job))


static func _preload_main(dir: String, job: Dictionary) -> void:
	if is_converted(dir):
		var lib := FlashLibrary.load_from(dir)
		if lib != null:
			job["abc"] = _read_abc(dir)
			lib.decode_all()   # (instantiate_root then finds them decoded)
		job["lib"] = lib
	_lock.lock()
	job["done"] = true
	_lock.unlock()


## Whether the mod in `dir` is still being read (preload_async); a finished one is taken in here (once).
static func preloading(dir: String) -> bool:
	var job = _preloads.get(dir)
	if job == null:
		return false
	_lock.lock()
	var done: bool = job["done"]
	_lock.unlock()
	if not done:
		return true
	job["thread"].wait_to_finish()
	_preloads.erase(dir)
	if job["lib"] != null and not _loaded.has(dir.get_file()):
		_register(dir.get_file(), job["lib"], job["abc"], job["name"])
	return false


## The mod's ABC blocks, parsed.
static func _read_abc(dir: String) -> Array:
	var out: Array = []
	var i := 0
	while FileAccess.file_exists(dir.path_join("abc_%d.bin" % i)):
		var a := FlashAbc.parse(FileAccess.get_file_as_bytes(dir.path_join("abc_%d.bin" % i)))
		if a != null:
			out.append(a)
		i += 1
	return out


static func _register(digest: String, lib: FlashLibrary, abcs: Array, source_path: String) -> FlashSwfMod:
	Flash.add_library(lib)
	var mod := FlashSwfMod.new()
	_loaded[digest] = mod
	mod.library = lib
	lib.is_mod = true
	lib.mod = mod
	for a in abcs:
		a.host = mod
		a.source = source_path.get_file()
		mod.abc.append(a)
	return mod


## Converts (or reuses the cached conversion of) a SWF and loads it as a library.
static func load_mod(bytes: PackedByteArray, source_path: String = "") -> FlashSwfMod:
	var digest := _sha256(bytes)
	if _loaded.has(digest):
		return _loaded[digest]
	var dir := cache_root.path_join(digest)
	if _jobs.has(dir):
		_wait_for(dir)   # converting on a thread, or waiting for one
	if _preloads.has(dir):   # being read on its thread: it is taken in when done
		while preloading(dir):
			OS.delay_msec(1)
		if _loaded.has(digest):
			return _loaded[digest]
	if not is_converted(dir):
		_fast_webp()
		var t0 := Time.get_ticks_msec()
		if not convert_swf(bytes, dir, Flash.base_library.scale if Flash.base_library else 2.0):
			push_error("SWF mod: could not convert %s" % source_path)
			return null
		print("SWF mod converted: %s (%d ms)" % [source_path.get_file() if source_path else digest, Time.get_ticks_msec() - t0])
	var lib := FlashLibrary.load_from(dir)
	if lib == null:
		return null
	return _register(digest, lib, _read_abc(dir), source_path)


## Deletes the conversion in `dir` (a cache folder: <cache_root>/<SHA-256 of the mod>), e.g. one made by an older
## converter. Anything else is left alone.
static func delete_conversion(dir: String) -> void:
	var digest := dir.get_file()
	if dir.get_base_dir() != cache_root or digest.length() != 64 or not digest.is_valid_hex_number() \
			or not DirAccess.dir_exists_absolute(dir):
		return
	_lock.lock()
	_converted_dirs.erase(dir)
	_lock.unlock()
	# natively: Godot's DirAccess, made and dropped once per file (thousands) on several converter threads at once,
	# corrupted the heap (garbage text in the log, then a crash); the loop below only for a native library without it
	if ClassDB.class_has_method(&"SWFFile", &"remove_tree"):
		var swf: Object = ClassDB.instantiate(&"SWFFile")
		if swf.remove_tree(ProjectSettings.globalize_path(dir)) >= 0:
			return
	for sub in DirAccess.get_directories_at(dir):
		var sd := dir.path_join(sub)
		for f in DirAccess.get_files_at(sd):
			DirAccess.remove_absolute(sd.path_join(f))
		DirAccess.remove_absolute(sd)
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)


## A converted library shipped with the game (art of a Loader mod, without its code): its symbols are created with
## create(class name). Loaded once.
static func load_art(dir: String) -> FlashSwfMod:
	if _loaded.has(dir):
		return _loaded[dir]
	var lib := Flash.load_library(dir)
	if lib == null:
		push_error("SWF art not found: %s" % dir)
		return null
	var mod := FlashSwfMod.new()
	_loaded[dir] = mod
	mod.library = lib
	lib.is_mod = true
	lib.mod = mod
	return mod


## A new instance of the library class `cls` ("headorigin"), every clip in it stopped on its first frame (the
## clips' own frame scripts only stopped them); null if there is no such class.
func create(cls: String) -> FlashDisplayObject:
	var id := _class_id(cls)
	if id < 0:
		return null
	var o = create_class_instance(id)
	if o is FlashDisplayObject:
		_stop_all(o)
		return o
	return null


static func _stop_all(o) -> void:
	if o is FlashMovieClip:
		o.stop()
	if o is FlashSprite:
		for i in o.numChildren:
			_stop_all(o.getChildAt(i))


static func _sha256(bytes: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish().hex_encode()


# ---------------------------------------------------------------- conversion (port of tools/swfconv/convert.py)

static func convert_swf(bytes: PackedByteArray, out_dir: String, scale: float) -> bool:
	var swf: Object = ClassDB.instantiate(&"SWFFile")
	if swf.open(bytes) != OK:
		return false
	delete_conversion(out_dir)   # an older conversion: nothing of it stays (other names, another format)
	for sub in ["shapes", "sounds", "bitmaps", "binary", "fonts"]:
		DirAccess.make_dir_recursive_absolute(out_dir.path_join(sub))
	var info: Dictionary = swf.get_info()
	var lib := {"version": 1, "converterVersion": CONVERTER_VERSION, "width": info["width"], "height": info["height"],
		"fps": info["fps"], "scale": scale, "classes": {}, "chars": {}, "imageFormat": "webp", "edgesFixed": true}
	var chars: Dictionary = lib["chars"]
	var symbols: Dictionary = swf.get_symbol_classes()
	for cid in symbols:
		if int(cid) == 0:
			lib["documentClass"] = symbols[cid]
		else:
			lib["classes"][symbols[cid]] = int(cid)
	var exports: Dictionary = swf.get_exports()
	for cid in exports:
		if not lib["classes"].has(exports[cid]):
			lib["classes"][exports[cid]] = int(cid)
	var all_chars: Dictionary = swf.get_characters()
	var grids: Dictionary = swf.get_scaling_grids()
	var morph_uses := {}
	for cid in all_chars:
		if stop_converting:
			return false
		if all_chars[cid]["type"] == "sprite":
			var tl := _build_timeline(swf.get_timeline(int(cid)), morph_uses)
			tl["t"] = "sprite"
			if grids.has(cid):
				tl["grid"] = grids[cid]
			chars[str(cid)] = tl
	var root := _build_timeline(swf.get_timeline(-1), morph_uses)
	var scenes: Array = swf.get_scenes()
	if not scenes.is_empty():
		root["scenes"] = scenes
	lib["root"] = root
	var root_sym := root.duplicate()
	root_sym["t"] = "sprite"
	chars["0"] = root_sym   # the main timeline as a symbol, so it is created like any other

	var fills := _costume_fill_shapes(chars, root)
	fills.merge(_blend_shapes(chars, root, "erase"))
	var clip_masks := _clip_mask_shapes(chars, root)
	var alpha_shapes := _blend_shapes(chars, root, "alpha")
	var blob := PackedByteArray()
	# Shapes are rendered and saved on the save threads (_render_job, one result Dictionary each); their entries and
	# hit masks are put together here once all are done, in queue order, so library.json and hitmasks.bin are the
	# same whatever the threads' timing. The entries get their places in `chars` now (null until then), in file order.
	var batch := {"done": Semaphore.new(), "n": 0}
	var pending: Array = []   # [where (chars or a morph's "ratios"), key, image name, result]
	var queue_shape := func(where: Dictionary, key: String, cid: int, ratio: int, img_name: String) -> void:
		var res := {}
		where[key] = null
		pending.append([where, key, img_name, res])
		_save_async(_render_job.bind(swf, cid, ratio, scale, fills.has(cid), out_dir.path_join("shapes"), img_name,
			res, clip_masks.has(cid), alpha_shapes.has(cid)), batch)
	for cid in all_chars:
		if stop_converting:
			_save_wait(batch)
			return false
		var t: String = all_chars[cid]["type"]
		var id := int(cid)
		match t:
			"shape", "text":
				queue_shape.call(chars, str(id), id, -1, ("s%d" if t == "shape" else "t%d") % id)
			"morph":
				var entry := {"t": "morph", "ratios": {}}
				chars[str(id)] = entry
				for ratio in morph_uses.get(id, {0: true}):
					queue_shape.call(entry["ratios"], str(ratio), id, ratio, "m%d_%d" % [id, ratio])
			"edittext":
				chars[str(id)] = swf.get_edit_text(id)
			"bitmap":
				var img: Image = swf.get_bitmap(id)
				if img != null:
					img.save_png(out_dir.path_join("bitmaps/%d.png" % id))
					chars[str(id)] = {"t": "bitmap", "file": "bitmaps/%d.png" % id}
				else:
					chars[str(id)] = {"t": "bitmap"}
			"sound":
				var snd: Dictionary = swf.get_sound(id)
				if int(snd.get("format", -1)) == 2:
					var f := FileAccess.open(out_dir.path_join("sounds/%d.mp3" % id), FileAccess.WRITE)
					f.store_buffer(snd["data"])
					f.close()
					chars[str(id)] = {"t": "sound", "file": "sounds/%d.mp3" % id}
				else:
					chars[str(id)] = {"t": "sound"}
			"binary":
				var f := FileAccess.open(out_dir.path_join("binary/%d.bin" % id), FileAccess.WRITE)
				f.store_buffer(swf.get_binary(id))
				f.close()
				chars[str(id)] = {"t": "binary", "file": "binary/%d.bin" % id}
			"font":
				chars[str(id)] = _convert_font(swf, id, out_dir)
			"button":
				chars[str(id)] = {"t": "empty"}
	_save_wait(batch)
	if stop_converting:
		return false   # (its images may be missing: no library.json, so it is converted again)
	for p in pending:
		var r: Dictionary = p[3]
		var e := {}
		if not r.is_empty():
			e = {"img": p[2], "x": r["x"], "y": r["y"], "w": r["w"], "h": r["h"], "hm": [blob.size(), r["hw"], r["hh"]]}
			if r.has("ma"):
				e["ma"] = r["ma"]
			if r.has("drawn"):
				e["drawn"] = true
			if r.has("as"):
				e["as"] = true
			blob.append_array(r["hit"])
		if is_same(p[0], chars):
			chars[p[1]] = {"t": "empty"} if e.is_empty() else e.merged({"t": "shape"})
		else:
			p[0][p[1]] = null if e.is_empty() else e
	var hf :=FileAccess.open(out_dir.path_join("hitmasks.bin"), FileAccess.WRITE)
	hf.store_buffer(blob)
	hf.close()
	var blocks: Array = swf.get_abc_blocks()
	for i in blocks.size():
		var af := FileAccess.open(out_dir.path_join("abc_%d.bin" % i), FileAccess.WRITE)
		af.store_buffer(blocks[i])
		af.close()
	var jf := FileAccess.open(out_dir.path_join("library.json"), FileAccess.WRITE)
	jf.store_string(JSON.stringify(lib))
	jf.close()
	return true


## An embedded font as a font file the game loads (FlashRuntime.get_font): DefineFont2 / 3 glyphs written as TrueType,
## DefineFont4's OpenType font as is. A device font (no glyphs) keeps only its name (a system font then).
static func _convert_font(swf: Object, id: int, out_dir: String) -> Dictionary:
	if not swf.has_method("get_font"):   # (an older native library: the fonts once it can read them, is_converted)
		return {"t": "font", "name": "", "unread": true}
	var fd: Dictionary = swf.get_font(id)
	var e := {"t": "font", "name": str(fd.get("name", ""))}
	var bytes: PackedByteArray = fd["otf"] if fd.has("otf") else TTF_WRITER.build(fd)
	if not bytes.is_empty():
		var file := "fonts/%d.%s" % [id, "otf" if fd.has("otf") else "ttf"]
		var f := FileAccess.open(out_dir.path_join(file), FileAccess.WRITE)
		if f != null:
			f.store_buffer(bytes)
			f.close()
			e["file"] = file
	return e


## On a save thread: renders one shape (a morph at one ratio), saves its image(s) and puts the render's numbers
## (x, y, w, h, hit, hw, hh, ma; "drawn" when a drawn copy was saved, "as" for an alpha-split image) into `res`,
## which stays empty for no image.
static func _render_job(swf: Object, cid: int, ratio: int, scale: float, fill: bool, shapes_dir: String,
		img_name: String, res: Dictionary, clip_mask := false, alpha_split := false) -> void:
	var r: Dictionary
	if clip_mask:
		r = swf.render(cid, ratio, scale, 0.0, true)
	elif alpha_split:
		r = swf.render(cid, ratio, scale, 0.0, false, true)
		fill = false   # (no grown colour fill: its colour is not drawn)
	else:
		r = swf.render(cid, ratio, scale, COSTUME_FILL_GROW if fill else 0.0)
	if r.is_empty() or r["empty"]:
		return
	if alpha_split and not clip_mask:
		r["as"] = true
	var grown: Image = r["image"]
	r.erase("image")
	if fill:
		# as drawn, placed in an image the size of the grown one: the entry (bounds, hit mask) stays the same and
		# only the picture changes, so a shape can never show one image at the other's position
		var d: Dictionary = swf.render(cid, ratio, scale, 0.0)
		if not d.is_empty() and not d["empty"]:
			var drawn: Image = d["image"]
			var padded := Image.create_empty(grown.get_width(), grown.get_height(), false, drawn.get_format())
			padded.blit_rect(drawn, Rect2i(Vector2i.ZERO, drawn.get_size()),
				Vector2i(roundi((d["x"] - r["x"]) * scale), roundi((d["y"] - r["y"]) * scale)))
			swf.fix_alpha_edges(padded)
			padded.save_webp(shapes_dir.path_join(img_name + DRAWN_SUFFIX + ".webp"))
			r["drawn"] = true
	# what Godot's importer does for the game's own art, done once here instead of at every load: transparent pixels
	# take their neighbours' colour, so filtering draws no dark seams where two pieces meet (SWFFile.fix_alpha_edges =
	# Image.fix_alpha_edges, faster). Lossless WebP keeps those pixels exactly.
	swf.fix_alpha_edges(grown)
	grown.save_webp(shapes_dir.path_join(img_name + ".webp"))
	res.merge(r)


## Ids of the characters placed (directly or in nested sprites) inside a sprite placed as rgbFill / rgbFill2.
static func _costume_fill_shapes(chars: Dictionary, root: Dictionary) -> Dictionary:
	var found := {}
	var todo: Array = []
	for tl in [root] + chars.values():
		for p in tl.get("places", []):
			if str(p.get("n", "")) in COSTUME_FILLS:
				todo.append(int(p["c"]))
	while not todo.is_empty():
		var cid: int = todo.pop_back()
		if found.has(cid):
			continue
		found[cid] = true
		var tl = chars.get(str(cid))
		if tl is Dictionary:
			for p in tl.get("places", []):
				todo.append(int(p["c"]))
	return found


## Ids of the shapes placed only as timeline clip masks (never drawn): Flash masks with their geometry, so they are
## rendered as coverage (a bikini's mask filled with a gradient from 0 to 50 % alpha masks fully, not fading it out).
static func _clip_mask_shapes(chars: Dictionary, root: Dictionary) -> Dictionary:
	var as_mask := {}
	var drawn := {}
	for tl in [root] + chars.values():
		if not tl is Dictionary:
			continue
		for p in tl.get("places", []):
			var c := int(p["c"])
			if int(p.get("cd", 0)) > 0:
				as_mask[c] = true
			else:
				drawn[c] = true
	var out := {}
	for c in as_mask:
		if not drawn.has(c):
			out[c] = true
	return out


## Ids of the characters drawn only with blend mode `blend` (placed with it, or inside a sprite placed with it; not
## also drawn without it, nor symbols created by code). ALPHA: their shapes are rendered with their coverage and their
## fill's alpha apart (SWFFile.render alpha_split; the "alpha_split" shape shader); clip masks among them keep the
## geometry. ERASE: grown like the colour fills (COSTUME_FILL_GROW).
static func _blend_shapes(chars: Dictionary, root: Dictionary, blend: String) -> Dictionary:
	var in_blend := {}
	var placers: Array = [[-1, root]]   # [id of the placing timeline (-1: the main timeline), timeline]
	for k in chars:
		if chars[k] is Dictionary and chars[k].has("places"):
			placers.append([int(k), chars[k]])
	for pl in placers:
		for p in pl[1]["places"]:
			if p.get("bl") == blend:
				_reach(chars, int(p["c"]), in_blend, "")
	if in_blend.is_empty():
		return in_blend
	# drawn without it: placed (not with it) by the main timeline or by a sprite that is not only under it
	var normal := {}
	for pl in placers:
		if pl[0] < 0 or not in_blend.has(pl[0]):
			for p in pl[1]["places"]:
				if p.get("bl") != blend:
					_reach(chars, int(p["c"]), normal, blend)
	for cid in in_blend.keys():
		if normal.has(cid):
			in_blend.erase(cid)
	return in_blend


## Adds cid and the characters its timeline places (all of them, or only those not placed with blend mode `skip`) to
## `out`.
static func _reach(chars: Dictionary, cid: int, out: Dictionary, skip: String) -> void:
	var todo: Array = [cid]
	while not todo.is_empty():
		var c: int = todo.pop_back()
		if out.has(c):
			continue
		out[c] = true
		var tl = chars.get(str(c))
		if tl is Dictionary:
			for p in tl.get("places", []):
				if skip == "" or p.get("bl") != skip:
					todo.append(int(p["c"]))


static func _r6(v) -> float:
	return snappedf(float(v), 0.000001)


static func _placement_key(p: Dictionary) -> Dictionary:
	var out := {"c": p["id"]}
	var m = p.get("matrix")
	if m != null and m != [1.0, 0.0, 0.0, 1.0, 0.0, 0.0]:
		out["m"] = m.map(_r6)
	var ct = p.get("cxform")
	if ct != null and ct != [1.0, 1.0, 1.0, 1.0, 0, 0, 0, 0]:
		out["ct"] = ct.map(_r6)
	if p.get("ratio", 0):
		out["r"] = p["ratio"]
	if p.get("name", ""):
		out["n"] = p["name"]
	if p.get("clipDepth", 0):
		out["cd"] = p["clipDepth"]
	if p.get("blend", "normal") != "normal":
		out["bl"] = p["blend"]
	if p.get("filters"):
		out["f"] = p["filters"]
	if p.has("visible") and not p["visible"]:
		out["v"] = 0
	if p.get("cacheAsBitmap", 0):
		out["cab"] = 1
	return out


## tools/swfconv/convert.py build_timeline: per-frame display lists of [depth, place index, birth frame].
static func _build_timeline(tl: Array, morph_uses: Dictionary) -> Dictionary:
	var frames_ops: Array = tl[0] if tl.size() > 0 else []
	var labels: Dictionary = tl[1] if tl.size() > 1 else {}
	var places: Array = []
	var index := {}
	var state := {}
	var frames: Array = []
	var sounds := {}
	for fi in frames_ops.size():
		for op in frames_ops[fi]:
			match op["op"]:
				"remove":
					state.erase(int(op["depth"]))
				"sound":
					if not sounds.has(str(fi)):
						sounds[str(fi)] = []
					sounds[str(fi)].append(op["id"])
				"place":
					var d := int(op["depth"])
					if not op["move"] or not state.has(d):
						if not op.has("id"):
							continue
						var cur := {}
						for k in op:
							if not k in ["op", "move", "depth", "hasClipActions"]:
								cur[k] = op[k]
						state[d] = [cur, fi]
					else:
						var cur: Dictionary = state[d][0].duplicate()
						for k in op:
							if not k in ["op", "move", "depth", "hasClipActions"]:
								cur[k] = op[k]
						if op.has("id") and op["id"] != state[d][0]["id"]:
							state[d] = [cur, fi]
						else:
							state[d] = [cur, state[d][1]]
		var row: Array = []
		var depths := state.keys()
		depths.sort()
		for d in depths:
			var key := _placement_key(state[d][0])
			var cid := int(key["c"])
			if not morph_uses.has(cid):
				morph_uses[cid] = {}
			morph_uses[cid][int(key.get("r", 0))] = true
			var sk := JSON.stringify(key, "", true)
			if not index.has(sk):
				index[sk] = places.size()
				places.append(key)
			row.append([d, index[sk], state[d][1]])
		frames.append(row)
	var out := {"places": places, "frames": frames, "labels": labels}
	if not sounds.is_empty():
		out["sounds"] = sounds
	return out


# ---------------------------------------------------------------- instances

## Full AS3 class name of a symbol of this library ("" if none).
func class_of(id: int) -> String:
	if id == 0:
		return library.document_class
	for cls in library.classes:
		if int(library.classes[cls]) == id:
			return cls
	return ""


func _abc_for(cls: String) -> FlashAbc:
	for a in abc:
		if a.class_by_name.has(cls):
			return a
	return null


func instantiate_root() -> FlashDisplayObject:
	library.decode_all()
	var root := _instantiate_root()
	library.forget_decoded()
	return root


func _instantiate_root() -> FlashDisplayObject:
	return instantiate(0)


## What the Loader does to a mod package it loads (prepLoaderMod), before its items are put on: sets the Loader's
## variables the package declares (loader, g, her, him, lProxy), then runs its init() and its initl(loader).
## `loader` (Extensions.loader_stand_in) stands in for the Loader: per-frame listeners, unload functions and lProxy
## hooks; the package's LoadedModPackage ends them when it goes. Loader API it does not have finds nothing (the
## code carries on, as with a missing Loader).
static func run_package_code(root, loader: FlashLoaderStandIn) -> void:
	if root == null or not root.has_meta(&"abc"):
		return
	var a: FlashAbc = root.get_meta(&"abc")
	var cls := str(root.get_meta(&"abc_class", ""))
	var vars := {"loader": loader, "g": g, "her": g.her, "him": g.him, "lProxy": loader.lProxy}
	for k in vars:
		if a.declares(cls, k):
			root.set(k, vars[k])
	FlashAbc.quiet = true
	for n in ["init", "initl"]:
		var m := a.find_method(cls, n)
		if not m.is_empty() and m[0] == 1:
			a.run(m[1], root, [] if n == "init" else [loader])
	FlashAbc.quiet = false


## Creates symbol 'id' (what a timeline PlaceObject or `new Class()` does), then runs its frame-1 script.
func instantiate(id: int, parent = null, place: Dictionary = {}, pidx: int = -1, depth: int = -1,
		birth: int = -1) -> FlashDisplayObject:
	var cls := class_of(id)
	var a := _abc_for(cls) if cls != "" else null
	var script: Script = null
	if a != null:
		for kit in KIT_CLASSES:
			if a.extends_class(cls, kit) or cls == kit:
				script = load(KIT_CLASSES[kit])
	elif KIT_CLASSES.has(cls):
		script = load(KIT_CLASSES[cls])
	Flash._pending_symbol = [library, id, parent, place, pidx, depth, birth]
	var mc: FlashMovieClip = script.new() if script != null else FlashMovieClip.new()
	Flash._pending_symbol = null
	if a != null:
		# a kit class keeps its own fields; the mod's additions to it (a package's `const elasticWaistband = true`,
		# read by its frame script) take their compiled values like any class's
		var own := {}
		if KIT_CLASSES.has(cls):
			for p in script.get_script_property_list():
				own[p["name"]] = true
		var defaults := a.slot_defaults(cls)
		for k in defaults:
			if not own.has(k) and mc.get(k) == null:
				mc.set(k, defaults[k])
		var class_vars := a.class_vars(cls)
		for k in class_vars:
			if not own.has(k) and _class_id(class_vars[k]) >= 0 and mc.get(k) == null:
				mc.set(k, {"__class__": class_vars[k]})
		mc.set_meta(&"abc", a)
		mc.set_meta(&"abc_class", cls)
		var scripts := a.frame_scripts(cls)
		for f in scripts:
			var mi: int = scripts[f]
			mc.addFrameScript(f, func() -> void: a.run(mi, mc))
		if scripts.has(mc._frame):
			mc._run_frame_script(mc._frame)
	return mc


# ---------------------------------------------------------------- FlashAbc host (globals for interpreted code)

func _class_id(n: String) -> int:
	if library.classes.has(n):
		return int(library.classes[n])
	if _short_ids.has(n):
		return _short_ids[n]
	var id := -1
	for cls in library.classes:
		if String(cls).get_slice(".", String(cls).get_slice_count(".") - 1) == n:
			id = int(library.classes[cls])
			break
	_short_ids[n] = id
	return id


func abc_has_global(n: String) -> bool:
	if _has_global.has(n):
		return _has_global[n]
	var found := n in ["trace", "ModTypes", "ModElements", "Math", "ApplicationDomain", "getDefinitionByName", "String",
		"Number", "int", "uint", "Boolean", "Array", "Object", "isNaN", "Event", "MouseEvent", "Dictionary",
		"BlendMode"] \
		or FLASH_CLASSES.has(n) or _class_id(n) >= 0
	if not found:
		for a in abc:
			if a.find_class(n) != "":
				found = true
				break
	_has_global[n] = found
	return found


## Flash classes mod code names (`x is MovieClip`, `new Point(x, y)`): their class objects are {"__class__": name}.
const FLASH_CLASSES := {"MovieClip": true, "Sprite": true, "DisplayObjectContainer": true, "DisplayObject": true,
	"InteractiveObject": true, "Shape": true, "Point": true, "ColorTransform": true, "Function": true, "Vector": true}
const BLEND_MODES := {"NORMAL": "normal", "LAYER": "layer", "MULTIPLY": "multiply", "SCREEN": "screen",
	"LIGHTEN": "lighten", "DARKEN": "darken", "DIFFERENCE": "difference", "ADD": "add", "SUBTRACT": "subtract",
	"INVERT": "invert", "ALPHA": "alpha", "ERASE": "erase", "OVERLAY": "overlay", "HARDLIGHT": "hardlight"}


func abc_global(n: String):
	# classes compiled into the mod (its own copy of the kit's ModTypes / ModElements included) come first
	for a in abc:
		var full := a.find_class(n)
		if full != "":
			return a.class_object(full)
	if FLASH_CLASSES.has(n) or n in ["Array", "Object", "String", "Number", "int", "uint", "Boolean", "Dictionary"]:
		return {"__class__": n}
	match n:
		"BlendMode":
			return BLEND_MODES
		"Event", "MouseEvent":
			return FlashEvent.new("").get_script().get_script_constant_map()
		"ModTypes":
			return ModTypes.new().get_script().get_script_constant_map()
		"ModElements":
			return ModElements.new().get_script().get_script_constant_map()
		"Math":
			return {"__host_object__": "Math"}
		"ApplicationDomain":   # ApplicationDomain.currentDomain (FlashAbc._prop_get): the mod's own classes
			return {"__host_object__": "ApplicationDomain"}
	var id := _class_id(n)
	if id >= 0:
		return {"__class__": n}
	return null


func abc_call_global(n: String, args: Array):
	match n:
		"trace":
			print("[mod] ", " ".join(PackedStringArray(args.map(func(v): return FlashAbc._str(v)))))
			return null
		"getDefinitionByName":
			return {"__class__": str(args[0])} if not args.is_empty() else null
		"String":
			return FlashAbc._str(args[0]) if not args.is_empty() else ""
		"Number":
			return FlashAbc._num(args[0]) if not args.is_empty() else 0.0
		"int", "uint":
			return int(FlashAbc._num(args[0])) if not args.is_empty() else 0
		"Boolean":
			return FlashAbc._truthy(args[0]) if not args.is_empty() else false
		"isNaN":
			return is_nan(FlashAbc._num(args[0])) if not args.is_empty() else true
	return null


## Methods of host objects returned by abc_global / property access (Math, applicationDomain).
func abc_call_object(obj: Dictionary, n: String, args: Array):
	if obj.get("__host_object__") == "appdomain":
		var cname := str(args[0]) if not args.is_empty() else ""
		match n:
			"getDefinition":
				return {"__class__": cname}
			"hasDefinition":
				return abc_has_global(cname)
	if obj.get("__host_object__") == "Math":
		var x := FlashAbc._num(args[0]) if args.size() > 0 else 0.0
		var y := FlashAbc._num(args[1]) if args.size() > 1 else 0.0
		match n:
			"random": return randf()
			"floor": return floorf(x)
			"ceil": return ceilf(x)
			"round": return floorf(x + 0.5)
			"abs": return absf(x)
			"max": return maxf(x, y)
			"min": return minf(x, y)
			"sqrt": return sqrt(x)
			"sin": return sin(x)
			"cos": return cos(x)
			"pow": return pow(x, y)
	return null


func abc_construct(n: String, args: Array):
	match n:
		"Array":
			return args
		"Point", "flash.geom.Point":
			return Vector2(FlashAbc._num(args[0]) if args.size() > 0 else 0.0,
				FlashAbc._num(args[1]) if args.size() > 1 else 0.0)
		"MovieClip", "flash.display.MovieClip":
			return FlashMovieClip.new()
		"Sprite", "flash.display.Sprite":
			return FlashSprite.new()
		"Vector":   # applytype's Vector.<T>(length)
			var v := []
			v.resize(int(FlashAbc._num(args[0])) if not args.is_empty() else 0)
			return v
		"Object", "Dictionary", "flash.utils.Dictionary":
			return {}
		"ColorTransform", "flash.geom.ColorTransform":
			# hairRGB hair mods build their outline colours from string fields, every frame
			var v := [1.0, 1.0, 1.0, 1.0, 0.0, 0.0, 0.0, 0.0]
			for i in mini(args.size(), 8):
				v[i] = FlashAbc._num(args[i])
			return FlashColorTransform.from_array(v)
		"ColorMatrixFilter", "flash.filters.ColorMatrixFilter":
			# pantyhose mods fade the right thigh with the matrix's alpha, as the game's own pantyhose does, every frame
			var m := []
			if not args.is_empty() and args[0] is Array:
				for x in args[0]:
					m.append(FlashAbc._num(x))
			return FlashFilter.colorMatrix(m)
		"DialogueMod", "DialogueMod2":
			# the dialogue lines of packages whose template registers them itself: (type, line, sound, volume, settings),
			# the second one without a sound: (type, line, settings)
			var sound = args[2] if n == "DialogueMod" and args.size() > 2 and args[2] is FlashSound else null
			var at := 4 if n == "DialogueMod" else 2
			return DialogueMod.new(FlashAbc._str(args[0]), FlashAbc._str(args[1]), sound,
				FlashAbc._num(args[3]) if n == "DialogueMod" and args.size() > 3 else 0.8,
				str(args[at]) if args.size() > at and args[at] != null else "") if args.size() > 1 else null
	var id := _class_id(n)
	if id < 0 and FlashLoaderStandIn.GAME_CLASSES.has(n):   # the game's class, from the Loader's eDOM
		return FlashLoaderStandIn.construct(n, args)
	if id < 0:
		if not FlashAbc.quiet:
			push_warning("SWF mod: cannot construct %s" % n)
		return null
	return create_class_instance(id)


## `new X()` for a library class: display symbols are instantiated, sounds become FlashSound.
func create_class_instance(id: int):
	match library.get_char(id).get("t", ""):
		"sprite":
			return instantiate(id)
		"sound":
			return FlashSound.from_library(library, id)
	return Flash.create_char(library, id)
