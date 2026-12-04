class_name FlashLoaderStandIn
extends RefCounted
## Port: what a mod package's code gets as the Loader (its `loader` variable in init(), the argument of initl(loader),
## FlashSwfMod.run_package_code). One per package put on; the package's LoadedModPackage ends it (unload) when the
## package goes, so its per-frame code and hooks stop with its items. (The Loader ran a mod's unload functions only
## when all mods were cleared: a costume swapped for another kept its per-frame code running.)
##
## What it offers of the Loader's API: addEventListener / removeEventListener for "enterFrame" and addEnterFrame /
## removeEnterFrame (run each game tick), registerUnloadFunction, unloadMod (nothing to do: the Loader went on to its
## next queued mod), loadManual / loadManualIndex / loadCustomFull (a display object of the mod put into the game's;
## it comes off with the package), getLoaderClass for Modules.lProxy (hooks on game methods, through the port's hook points: Hooks),
## lDOM / eDOM getDefinition (the Loader's and the game's classes: GAME_CLASSES), the variables g / her / him, and
## the objects extensions offer by name (SDTExtension.loader_comms, e.g. hairRGB_comm). Anything else is null.
## Game state a package's code replaces (RESTORED, keep_game_state) is put back when the package goes, in whatever
## order the packages go.

var comms: Dictionary
var lProxy := LProxyClass.new()   # Modules.lProxy (the class mods get from getLoaderClass or their lProxy variable)
var _frame: Array[Callable] = []
var _unload: Array[Callable] = []
var _ended := false
## The package being put on (LoadedModPackage): loadManual's pieces count as its items.
var package = null
var _saved: Array = []   # [object, property, value] of RESTORED at the start
## The game's classes mods may ask the game's ApplicationDomain (eDOM) for: name -> GDScript class.
const GAME_CLASSES := {"obj.him.Penis": "res://src/obj/him/Penis.gd"}
## Game state Loader code mods set (a penis mod: his penis width profile): object path -> properties.
const RESTORED := {"him": ["penisType1", "penisType2", "penisTypes"]}


func _init(p_comms: Dictionary = {}) -> void:
	comms = p_comms


## The stand-ins that keep game state (keep_game_state), in the order their packages went on.
static var _keeping: Array = []


## RESTORED as it is now goes back when the package goes (as far as no package put on later changed it since:
## _put_back_state).
func keep_game_state() -> void:
	if _ended or _keeping.has(self):
		return
	for o in RESTORED:
		var obj = g.get(o) if g != null else null
		if obj != null:
			for k in RESTORED[o]:
				var v = obj.get(k)
				_saved.append([obj, k, v.duplicate() if v is Array else v])
	_keeping.append(self)


## Puts back what this package's code changed of RESTORED, whatever order the packages go in. A value a package put
## on later saved as it found it (this package's) is handed down: that one puts back the value from before this one.
## A value no later package changed since goes back now.
func _put_back_state() -> bool:
	var i := _keeping.find(self)
	if i < 0:
		return false
	_keeping.remove_at(i)
	var later: Array = _keeping.slice(i)
	var changed := false
	for s in _saved:
		if not is_instance_valid(s[0]):
			continue
		var now = s[0].get(s[1])
		var after = now   # the value this package left: what the next package found
		for l in later:
			var ls = l._saved_entry(s[0], s[1])
			if ls != null:
				after = ls[2]
				break
		for l in later:
			var ls = l._saved_entry(s[0], s[1])
			if ls != null and ls[2] == after:
				ls[2] = s[2].duplicate() if s[2] is Array else s[2]
		if now == after and now != s[2]:
			s[0].set(s[1], s[2].duplicate() if s[2] is Array else s[2])
			changed = changed or s[0] == g.him
	return changed


func _saved_entry(obj, prop: String):
	for s in _saved:
		if s[0] == obj and s[1] == prop:
			return s
	return null


func _get(property: StringName):
	match property:
		&"g":
			return g
		&"her":
			return g.her
		&"him":
			return g.him
		&"lDOM", &"eDOM":   # the Loader's and the game's ApplicationDomain (getDefinition)
			return self
	return comms.get(String(property))


func hasOwnProperty(n: String) -> bool:
	return n in ["g", "her", "him"] or comms.has(n)


func addEventListener(type, fn, _capture = false, _priority = 0, _weak = false) -> void:
	if _ended or not fn is Callable or str(type) != "enterFrame":
		return
	if not _frame.has(fn):
		_frame.append(fn)
	Flash.add_enter_frame(self, _tick)


func removeEventListener(type, fn, _capture = false) -> void:
	if str(type) != "enterFrame":
		return
	_frame.erase(fn)
	if _frame.is_empty():
		Flash.remove_enter_frame(self, _tick)


func addEnterFrame(fn) -> void:
	addEventListener("enterFrame", fn)


func removeEnterFrame(fn) -> void:
	removeEventListener("enterFrame", fn)


## The Loader's loadManual: puts a display object of the mod into one of the game's (at `index`: loadManualIndex).
## It counts as the package's item (a LoadedMod of type ModCatalog.CODE_TYPE), so it comes off with the package.
func loadManual(o, parent, index = -1) -> void:
	if _ended or not o is FlashDisplayObject or not parent is FlashSprite:
		return
	var i := int(FlashAbc._num(index)) if index != null else -1
	if i >= 0:
		parent.addChildAt(o, mini(i, parent.numChildren))
	else:
		parent.addChild(o)
	if package != null:
		var lm := LoadedMod.new(package, {"modType": ModCatalog.CODE_TYPE}, o)
		g.customElementLoader.instancedModElements.append(lm)
		package.addElement(lm)


func loadManualIndex(o, parent, index) -> void:
	loadManual(o, parent, maxi(0, int(FlashAbc._num(index))))


## The Loader's loadCustomFull(object, "<file>|<path>", "x:..;y:..;r:..;a:.."): loadManual into the game object at
## <path> ("Her.torso.chestUnderCostume": from her, him or g), placed by the settings (r: rotation in degrees).
func loadCustomFull(o, where, settings = "") -> void:
	var path := str(where).get_slice("|", 1) if str(where).contains("|") else str(where)
	var parts := path.split(".", false)
	if parts.is_empty():
		return
	var target = {"her": g.her, "him": g.him, "g": g}.get(parts[0].to_lower())
	for i in range(1, parts.size()):
		target = target.get(parts[i]) if target is Object else null
	if not target is FlashSprite:
		if not FlashAbc.quiet:
			push_warning("Loader mod: loadCustomFull target not found: %s" % path)
		return
	if o is FlashDisplayObject:
		for kv in str(settings).split(";", false):
			var v := FlashAbc._num(kv.get_slice(":", 1))
			match kv.get_slice(":", 0).strip_edges():
				"x": o.x = v
				"y": o.y = v
				"r": o.rotation_degrees = v
				"a": o.alpha = v
	loadManual(o, target)


func registerUnloadFunction(fn) -> void:
	if fn is Callable and not _ended:
		_unload.append(fn)


func unloadMod() -> void:
	pass


## lDOM.getDefinition / hasDefinition (lDOM is this stand-in): the Loader's classes mods ask for.
func getDefinition(n) -> Variant:
	return getLoaderClass(n)


func hasDefinition(n) -> bool:
	return getLoaderClass(n) != null


func getLoaderClass(n) -> Variant:
	if str(n) == "Modules.lProxy":
		return lProxy
	return {"__class__": str(n)} if GAME_CLASSES.has(str(n)) else null


## `new` of a GAME_CLASSES class (FlashSwfMod.abc_construct).
static func construct(n: String, args: Array):
	if not GAME_CLASSES.has(n):
		return null
	var cls: GDScript = load(GAME_CLASSES[n])
	match args.size():
		0: return cls.new()
		1: return cls.new(args[0])
		2: return cls.new(args[0], args[1])
	return cls.new(args[0], args[1], args[2])


func registerToRemove(_o = null) -> void:
	pass


## The package went: its unload functions run, then its listeners and hooks go.
func unload() -> void:
	if _ended:
		return
	_ended = true
	for fn in _unload:
		if fn.is_valid():
			fn.call()
	_unload.clear()
	_frame.clear()
	Flash.remove_enter_frame(self, _tick)
	lProxy.restoreProxies(true)
	if _put_back_state() and g.him != null and is_instance_valid(g.him):
		g.him.currentPenis = g.him.penisTypes[g.him.currentPenisID]


func _tick() -> void:
	for fn in _frame.duplicate():
		if fn.is_valid():
			fn.call(null)


## The Loader's Modules.lProxy class: createProxy(object, "method") hooks a game method. Here a proxy is a pair of
## handlers on the port's hook point of that method (Hooks, "<Class>.<method>", for that object only); a method with
## no hook point gives a proxy that never runs.
class LProxyClass:
	extends RefCounted
	var _proxies: Array = []

	func createProxy(target, method) -> LProxy:
		var p = checkProxied(target, method)
		if p == null:
			p = LProxy.new(target, str(method))
			_proxies.append(p)
		return p

	func checkProxied(target, method) -> LProxy:
		for p in _proxies:
			if p.target == target and p.methodName == str(method):
				return p
		return null

	func restoreProxies(all := false) -> void:
		for p in _proxies:
			p.restoreProxy(all)


## One hooked method. pre functions get the call's arguments, and a value one returns replaces the method (which then
## does not run); post functions get the result, or nothing, as with the Loader.
class LProxy:
	extends RefCounted
	var target
	var methodName: String
	var hooked := true
	var pre: Array = []    # [function, persists]
	var post: Array = []
	var _hook: StringName = &""
	var _on := false

	func _init(p_target, p_method: String) -> void:
		target = p_target
		methodName = p_method
		if p_target is Object and p_target.get_script() != null:
			var h := StringName("%s.%s" % [p_target.get_script().get_global_name(), p_method])
			if Hooks.is_hook_point(h):
				_hook = h

	func addPre(fn, persists = false) -> void:
		if fn is Callable:
			pre.append([fn, persists])
			_sync()

	func addPost(fn, persists = false) -> void:
		if fn is Callable:
			post.append([fn, persists])
			_sync()

	func removePre(fn) -> void:
		for i in pre.size():
			if pre[i][0] == fn:
				pre.remove_at(i)
				break
		_sync()

	func removePost(fn) -> void:
		for i in post.size():
			if post[i][0] == fn:
				post.remove_at(i)
				break
		_sync()

	func restoreProxy(all = false) -> void:
		if all:
			pre.clear()
			post.clear()
		else:
			pre = pre.filter(func(e): return e[1])
			post = post.filter(func(e): return e[1])
		_sync()

	func _sync() -> void:
		var want := _hook != &"" and is_instance_valid(target) and not (pre.is_empty() and post.is_empty())
		if want and not _on:
			Hooks.add_before(_hook, _before, "", 0, target)
			Hooks.add_after(_hook, _after, "", 0, target)
			_on = true
		elif not want and _on:
			Hooks.remove(_hook, _before)
			Hooks.remove(_hook, _after)
			_on = false

	func _before(c) -> void:
		if pre.is_empty():
			return
		var r = null
		for e in pre.duplicate():
			var v = e[0].callv(c.args)
			if v != null:
				r = v
		if r != null:   # the method does not run (nor the after-handlers): the post functions run here
			_run_post(r)
			c.cancel(r)

	func _after(c) -> void:
		_run_post(c.result)

	func _run_post(r) -> void:
		for e in post.duplicate():
			if r != null:
				e[0].call(r)
			else:
				e[0].call()
