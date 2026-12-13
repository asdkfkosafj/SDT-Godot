class_name SDTExtension
extends RefCounted
## Port extension (not in the original game): base class of every extension, built in (src/ext/<name>/) or a
## plugin (Mods/Plugins/<name>/). Extensions change the game only through this API (hooks, tick callbacks,
## settings), so all of them can be switched off at once ("Vanilla mode") and the 1:1 game code stays as it was.
##
## A minimal extension:
##
##     extends SDTExtension
##
##     func _init() -> void:
##         id = "example"
##         title = "Example"
##
##     func _setup() -> void:                       # declare settings (called once, before loading saved values)
##         setting("strength", 0.5, {"label": "Strength", "min": 0.0, "max": 1.0})
##
##     func _enable() -> void:                      # register hooks and tick callbacks
##         on_tick(_tick)
##         hook_after(&"Her.passOut", func(c): print("passed out"))
##
##     func _tick() -> void:
##         pass
##
## Everything registered with on_tick / on_late_tick / hook_before / hook_after / on_event / charcode_field is removed
## automatically when the extension is disabled; _disable() only has to undo changes it made to the game itself.

var id := ""
var title := ""
var description := ""
var author := ""
var version := ""
## Built-in extensions ship with the game; plugins come from Mods/Plugins.
var builtin := true
## A plugin's folder (absolute path); "" for built-in extensions.
var folder := ""
## Whether the extension is on when the player has not chosen yet.
var default_enabled := false
## Set by Extensions while the extension is on.
var enabled := false

var _settings: Dictionary = {}   # key -> {"value", "default", "label", "desc", "min", "max", "step", "options"}
var _setting_order: Array = []


# ---------------------------------------------------------------- overridable

## Declare settings here with setting().
func _setup() -> void:
	pass


## Called when the extension is switched on (at startup if it is enabled).
func _enable() -> void:
	pass


## Called when the extension is switched off, after its hooks and tick callbacks were removed.
func _disable() -> void:
	pass


## Called after a setting changed (from the options screen or set_setting()).
func _setting_changed(_key: String, _value) -> void:
	pass


## Objects a Loader mod finds on the loader its package's initl(loader) gets, by name (e.g. "hairRGB_comm": mods
## made for the Loader mod hairRGB check for it and behave differently without it). Asked while this extension
## is on, each time a mod package is put on (Extensions.loader_stand_in, FlashLoaderStandIn).
func loader_comms() -> Dictionary:
	return {}


# ---------------------------------------------------------------- tick and hooks

## Runs `fn` every game tick, before the game's own tick (timelines, then the game's ENTER_FRAME logic).
func on_tick(fn: Callable) -> void:
	Extensions._add_tick(self, fn, false)


## Runs `fn` every game tick, after the game's own logic (before masks follow moved objects).
func on_late_tick(fn: Callable) -> void:
	Extensions._add_tick(self, fn, true)


## Drives the game's auto mode: `fn() -> Vector2` gives the point she aims at each tick while auto mode is on, in
## place of the game's own modes (AutomaticControl.set_driver: mode(name), aim_to(x)). False if another extension
## drives already. Stops with stop_driving() or when this extension is switched off.
func drive_auto(fn: Callable) -> bool:
	return g.automaticControl.set_driver(fn, id) if g.automaticControl != null else false


func stop_driving() -> void:
	if g.automaticControl != null:
		g.automaticControl.clear_driver(id)


## For the log: `fn` returns a short tag ("x-ray") while something this extension draws shows, else "". PERF lines
## give the share of frames with each tag, HITCH lines the tags of that frame. Called once a frame: keep it cheap.
func perf_tag(fn: Callable) -> void:
	Extensions._perf_tags.append([self, fn])


## Runs `fn(call: Hooks.Call)` before the game method `name` ("Class.method"); see Hooks.
func hook_before(name: StringName, fn: Callable, priority := 0, target: Object = null) -> void:
	_check_point(name, false)
	Hooks.add_before(name, fn, id, priority, target)


func hook_after(name: StringName, fn: Callable, priority := 0, target: Object = null) -> void:
	_check_point(name, false)
	Hooks.add_after(name, fn, id, priority, target)


## Adds a modifier to the value point `name` ("Class.target"); see Hooks (value points). Returns its id for
## Hooks.remove_modifier(); all of an extension's modifiers go when it is switched off.
func modify(name: StringName, spec: Dictionary) -> int:
	_check_point(name, true)
	return Hooks.add_modifier(name, spec, id)


## Names this extension registered that the game has no hook point / value point for ("hook point X", "value point
## Y"): their handlers never run. Shown in the Extensions list and logged once each.
var unknown_points: Array[String] = []

## Why this plugin was stopped ("" while it is fine): an error in its code switches it off for the session, a crash
## of the game while its code ran switches it off at the next start (see Extensions, "guard"). Shown in the
## Extensions list; cleared when the player switches it on again.
var fault := ""


## Declares a hook point / value point this extension runs itself (see Hooks.declare_hook_point), so other
## extensions can use it without a warning.
func declare_hook_point(name: StringName) -> void:
	Hooks.declare_hook_point(name)


func declare_value_point(name: StringName) -> void:
	Hooks.declare_value_point(name)


func _check_point(name: StringName, value: bool) -> void:
	if Hooks.is_value_point(name) if value else Hooks.is_hook_point(name):
		return
	var what := "%s %s" % ["value point" if value else "hook point", name]
	if what in unknown_points:
		return
	unknown_points.append(what)
	push_warning("extension %s: the game has no %s (a typo, or a point that was removed): it never runs" % [id, what])


## Removes this extension's modifiers from the value point `name`, or from every point when no name is given (e.g.
## when a setting that added them is switched off).
func unmodify(name: StringName = &"") -> void:
	Hooks.remove_modifiers(id, name)


## Her mood, including extended moods (see Moods).
func mood() -> String:
	return Moods.current()


## Runs `fn(...)` when the event `name` happens (see Extensions.EVENTS).
func on_event(name: String, fn: Callable) -> void:
	Extensions._add_event(self, name, fn)


## Adds a field to the character code (see CharCode): `getter()` returns the value String (or null to leave it
## out), `setter(value: String, load: CharCode.Load)` applies it, `reset(load)` applies the default when a full
## code lacks the field. after_mods: apply once the code's mods have loaded. saved_if: a bool setting ("optout":
## "code") that switches the field on and off at once: while it is off, loading a code does not change the value,
## and the field's value as a code loaded meanwhile had it is written back unchanged (as an unknown field is), so a
## character saved meanwhile keeps it. Switching it off leaves the field out of her code at once.
func charcode_field(key: String, getter: Callable, setter: Callable, reset := Callable(), after_mods := false,
		saved_if := "") -> void:
	if saved_if != "":
		var saved := func() -> bool: return bool(get_setting(saved_if))
		var get0 := getter
		var set0 := setter
		var reset0 := reset
		var kept := [null]   # the value the last code had while saving was off (null: none)
		getter = func():
			return get0.call() if saved.call() else kept[0]
		setter = func(v, l):
			kept[0] = null if saved.call() else v
			if saved.call():
				set0.call(v, l)
		reset = func(l):
			kept[0] = null
			if saved.call() and reset0.is_valid():
				reset0.call(l)
	CharCode.add_field(key, id, getter, setter, reset, after_mods)


## A menu row's "scope" for a value that goes in the character code while the bool setting `saved_if` is on (see
## charcode_field): the row has the per-character mark only then.
func scope_if(saved_if: String) -> Callable:
	return func(): return "character" if get_setting(saved_if) else ""


## Adds triggers and variables to DialogueActions: `setup(da)` runs now if DialogueActions is on, and again each time
## it is switched on. What it registers (da.register_trigger, da.vars.register / register_read / register_write /
## add_listener) is removed when this extension is disabled. To register more later (e.g. from a trigger), wrap it in
## `da.run_addon(id, func(d): ...)`.
func on_dialogueactions(setup: Callable) -> void:
	Extensions._add_da_addon(self, setup)


## Adds a control to the new in-game menu (SDTMenu): `spec` is a control spec (MenuWidgets: type, label, tip, get /
## set, ...), shown in `section` ("her", "behaviour", "effects", ...) under `group` (one of the section's groups, such
## as "Face", or a new group), at the group's end or, with "after": "<label>", after that row. Tagged with the
## extension's name; removed when the extension is disabled.
func menu_control(section: String, group: String, spec: Dictionary) -> void:
	var s := spec.duplicate()
	s["owner"] = id
	s["section"] = section
	s["group"] = group
	SDTMenu.add_control(s)


## Runs `fn()` when the key with Flash key code `keycode` is pressed during play (not while typing in a text field
## or while controls are locked). It is an action the player can rebind in Settings › Hotkeys: `keycode` is its
## default (add Hotkeys.SHIFT / CTRL / ALT for a combination, 0 for none), `label` names it there. `id` keeps a
## changed key when the label is reworded (default: the label).
func on_key(keycode: int, fn: Callable, label := "", id := "") -> void:
	Extensions._add_key(self, keycode, fn, label, id)


## A plugin's own script (path relative to its folder), compiled like its main script. Built-in extensions use
## preload() instead.
func load_script(rel_path: String) -> GDScript:
	return Extensions.compile_script(folder.path_join(rel_path))


## Absolute path of a file in the plugin's folder.
func file_path(rel_path: String) -> String:
	return folder.path_join(rel_path)


# ---------------------------------------------------------------- settings

## Whether the menu shows this extension's settings (its page, the Settings button, its options in search). Override
## to hide them while they can do nothing (a plugin that needs a mod the player does not have); when the answer
## changes, SDTMenu.controls_changed() (or a menu_control() call) makes the menu ask again.
func settings_shown() -> bool:
	return true


## Declares a setting. The default's type is the setting's type (bool, int, float, String). `info` keys, all
## optional: "label", "desc", "min", "max", "step" (numbers), "options" (Array of allowed values), "names" (an int
## setting's values by name, value 0 first: the menu shows the names), "level"
## ("detail": shown under its card's "Fine-tune" fold; "main" or none: always shown), "optout" ("new": a bool that
## turns the feature on for new characters, "code": a bool that saves its state in the character code; shown in the
## menu's one table for them, MenuOptOuts, not on the settings page) with "part" (which feature, when several). The
## options screen is generated from these declarations.
func setting(key: String, default, info: Dictionary = {}) -> void:
	var s := info.duplicate()
	s["default"] = default
	s["value"] = default
	if not _settings.has(key):
		_setting_order.append(key)
	_settings[key] = s


func get_setting(key: String):
	var s = _settings.get(key)
	if s == null:
		push_error("extension %s: unknown setting '%s'" % [id, key])
		return null
	return s["value"]


## Changes a setting, saves it and calls _setting_changed().
func set_setting(key: String, value) -> void:
	var s = _settings.get(key)
	if s == null:
		push_error("extension %s: unknown setting '%s'" % [id, key])
		return
	value = _coerce(s, value)
	if typeof(value) == typeof(s["value"]) and value == s["value"]:
		return
	s["value"] = value
	Extensions._save_setting(self, key, value)
	var prev := Extensions.enter(id)
	_setting_changed(key, value)
	Extensions.leave(prev)


## `fn` wrapped so that errors in it count as this extension's (see `fault`): for callbacks the game's UI calls
## directly, such as a widget's. The menu helpers here already do it; up to two arguments.
func guarded(fn: Callable) -> Callable:
	var eid := id
	return func(a = null, b = null):
		var prev := Extensions.enter(eid)
		var r
		match fn.get_argument_count():
			0: r = fn.call()
			1: r = fn.call(a)
			_: r = fn.call(a, b)
		Extensions.leave(prev)
		return r


## Setting keys in declaration order, with their info ("value", "default", "label", ...).
func settings() -> Array:
	var out := []
	for k in _setting_order:
		var s: Dictionary = _settings[k].duplicate()
		s["key"] = k
		out.append(s)
	return out


func _coerce(s: Dictionary, value):
	match typeof(s["default"]):
		TYPE_BOOL:
			value = bool(value) if not value is String else value.to_lower() in ["1", "true", "yes", "on"]
		TYPE_INT:
			value = int(value)
		TYPE_FLOAT:
			value = float(value)
		TYPE_STRING:
			value = str(value)
		TYPE_COLOR:
			if value is String:
				value = Color.from_string(value, s["default"])
			elif not value is Color:
				value = s["default"]
	if (value is int or value is float) and s.has("min"):
		value = maxf(value, s["min"]) if value is float else maxi(value, s["min"])
	if (value is int or value is float) and s.has("max"):
		value = minf(value, s["max"]) if value is float else mini(value, s["max"])
	if s.has("options") and not value in s["options"]:
		value = s["default"]
	return value


# ---------------------------------------------------------------- files

## Folder for this extension's own files (created on first use). It lives with the save files, so test runs
## with --save-dir never touch the player's data.
func data_dir() -> String:
	var d := Extensions.data_root().path_join(id)
	DirAccess.make_dir_recursive_absolute(d)
	return d
