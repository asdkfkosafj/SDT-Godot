class_name FlashLoaderStandIn
extends RefCounted
## Port: what a mod package's code gets as the Loader (its `loader` variable in init(), the argument of initl(loader),
## FlashSwfMod.run_package_code). One per package put on; the package's LoadedModPackage ends it (unload) when the
## package goes, so its per-frame code and hooks stop with its items. (The Loader ran a mod's unload functions only
## when all mods were cleared: a costume swapped for another kept its per-frame code running.)
##
## What it offers of the Loader's API: addEventListener / removeEventListener for "enterFrame" (run each game tick),
## registerUnloadFunction, unloadMod (nothing to do: the Loader went on to its next queued mod), getLoaderClass for
## Modules.lProxy (hooks on game methods, through the port's hook points: Hooks), the variables g / her / him, and
## the objects extensions offer by name (SDTExtension.loader_comms, e.g. hairRGB_comm). Anything else is null.

var comms: Dictionary
var lProxy := LProxyClass.new()   # Modules.lProxy (the class mods get from getLoaderClass or their lProxy variable)
var _frame: Array[Callable] = []
var _unload: Array[Callable] = []
var _ended := false


func _init(p_comms: Dictionary = {}) -> void:
	comms = p_comms


func _get(property: StringName):
	match property:
		&"g":
			return g
		&"her":
			return g.her
		&"him":
			return g.him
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


func registerUnloadFunction(fn) -> void:
	if fn is Callable and not _ended:
		_unload.append(fn)


func unloadMod() -> void:
	pass


func getLoaderClass(n) -> Variant:
	return lProxy if str(n) == "Modules.lProxy" else null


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
