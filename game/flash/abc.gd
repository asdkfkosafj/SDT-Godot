class_name FlashAbc
extends RefCounted
## ActionScript 3 bytecode (ABC, from DoABC tags) for SWF mods: a parser and a small interpreter for the code mods
## actually run - timeline frame scripts (the "frameN" methods Flash CS compiles them into), such as
## `this.modType = ModTypes.BOTTOMS` or `registerMod(Skirt); modName = "..."`, and a package's initl
## (FlashSwfMod.run_package_code: init() and initl(loader), with closures that keep their outer variables, the
## mod's own classes' static methods, and per-frame listeners on FlashLoaderStandIn). The SDT mod kit's own classes
## (SDTMods.ModPackage, ModTypes, ...) are implemented natively by the game, not interpreted.

var strings: PackedStringArray = [""]
var ints: Array = [0]
var uints: Array = [0]
var doubles: Array = [NAN]
var namespaces: Array = [[0, ""]]      # [kind, name]
var ns_sets: Array = [[]]
var multinames: Array = [{}]           # {kind, name, ns}
var _mn_names: Array = []              # multiname index -> its name, or null for a run-time name (on the stack)
var _found_methods: Dictionary = {}    # "class|name" -> find_method's answer (mod code asks each frame)
var _class_objects: Dictionary = {}    # class name -> class_object
var methods: Array = []                # {params, name}
var bodies: Dictionary = {}            # method index -> {code: PackedByteArray, locals: int}
var instances: Array = []              # {name, super, traits, iinit}
var classes: Array = []                # {cinit, traits}
var class_by_name: Dictionary = {}     # "pkg.Name" -> index

var _d: PackedByteArray
var _p := 0


static func parse(bytes: PackedByteArray) -> FlashAbc:
	var a := FlashAbc.new()
	a._d = bytes
	a._p = 4  # minor, major version
	if not a._parse():
		return null
	a._d = PackedByteArray()
	for mn in a.multinames:
		var late: bool = mn.get("kind") in ["multinamel", "rtqnamel"]
		a._mn_names.append(null if late else String(mn.get("name", "")))
	return a


# ---------------------------------------------------------------- reading

func _u8() -> int:
	if _p >= _d.size():
		return 0
	_p += 1
	return _d[_p - 1]


func _u30() -> int:
	var v := 0
	var shift := 0
	for i in 5:
		var b := _u8()
		v |= (b & 0x7f) << shift
		shift += 7
		if not b & 0x80:
			break
	return v


func _s32() -> int:
	var v := _u30()
	if v & 0x80000000:
		v -= 0x100000000
	return v


func _parse() -> bool:
	var n := _u30()
	for i in range(1, n):
		ints.append(_s32())
	n = _u30()
	for i in range(1, n):
		uints.append(_u30())
	n = _u30()
	for i in range(1, n):
		doubles.append(_d.decode_double(_p) if _p + 8 <= _d.size() else 0.0)
		_p += 8
	n = _u30()
	for i in range(1, n):
		var ln := _u30()
		strings.append(_d.slice(_p, _p + ln).get_string_from_utf8())
		_p += ln
	n = _u30()
	for i in range(1, n):
		var kind := _u8()
		namespaces.append([kind, strings[_u30()]])
	n = _u30()
	for i in range(1, n):
		var set: Array = []
		for k in _u30():
			set.append(_u30())
		ns_sets.append(set)
	n = _u30()
	for i in range(1, n):
		multinames.append(_read_multiname())
	n = _u30()
	for i in n:
		var pc := _u30()
		_u30()  # return type
		for k in pc:
			_u30()
		var name_i := _u30()
		var flags := _u8()
		if flags & 0x08:
			for k in _u30():
				_u30()
				_u8()
		if flags & 0x80:
			for k in pc:
				_u30()
		methods.append({"params": pc, "name": strings[name_i] if name_i < strings.size() else ""})
	n = _u30()
	for i in n:  # metadata
		_u30()
		var items := _u30()
		for k in items * 2:
			_u30()
	var class_count := _u30()
	for i in class_count:
		var inst := {"name": _qname(_u30()), "super": _qname(_u30())}
		var flags := _u8()
		if flags & 0x08:
			_u30()
		for k in _u30():
			_u30()
		inst["iinit"] = _u30()
		inst["traits"] = _read_traits()
		instances.append(inst)
		class_by_name[inst["name"]] = i
	for i in class_count:
		classes.append({"cinit": _u30(), "traits": _read_traits()})
	n = _u30()
	for i in n:  # scripts
		_u30()
		_read_traits()
	n = _u30()
	for i in n:
		var m := _u30()
		_u30()  # max stack
		var locals := _u30()
		_u30()  # init scope depth
		_u30()  # max scope depth
		var ln := _u30()
		bodies[m] = {"code": _d.slice(_p, _p + ln), "locals": locals, "exc": [], "act": {}}
		_p += ln
		for k in _u30():
			var from := _u30()
			var to := _u30()
			var target := _u30()
			_u30()  # exception type
			_u30()  # variable name
			bodies[m]["exc"].append([from, to, target])
		for t in _read_traits():   # the activation's variables (locals that closures share): name -> slot
			if t.has("slot"):
				bodies[m]["act"][t["name"]] = t["slot"]
	return _p <= _d.size()


func _read_multiname() -> Dictionary:
	var kind := _u8()
	match kind:
		0x07, 0x0D:
			var ns := _u30()
			var name_i := _u30()
			return {"kind": "qname", "ns": namespaces[ns][1] if ns < namespaces.size() else "", "name": strings[name_i]}
		0x0F, 0x10:
			return {"kind": "rtqname", "name": strings[_u30()]}
		0x11, 0x12:
			return {"kind": "rtqnamel"}
		0x09, 0x0E:
			var name_i := _u30()
			_u30()
			return {"kind": "multiname", "name": strings[name_i]}
		0x1B, 0x1C:
			_u30()
			return {"kind": "multinamel"}
		0x1D:
			var q := _u30()
			for k in _u30():
				_u30()
			return {"kind": "typename", "name": multinames[q].get("name", "") if q < multinames.size() else ""}
	return {"kind": "unknown"}


func _qname(i: int) -> String:
	if i <= 0 or i >= multinames.size():
		return ""
	var m: Dictionary = multinames[i]
	var ns: String = m.get("ns", "")
	return (ns + "." if ns != "" else "") + String(m.get("name", ""))


func _read_traits() -> Array:
	var out: Array = []
	for i in _u30():
		var t := {"name": String(multinames[_u30()].get("name", ""))}
		var kind := _u8()
		var tt := kind & 0x0f
		t["kind"] = tt
		match tt:
			0, 6:
				t["slot"] = _u30()
				_u30()
				var vi := _u30()
				if vi:
					t["value"] = _const_value(vi, _u8())
			1, 2, 3:
				_u30()
				t["method"] = _u30()
			4, 5:
				_u30()
				t["index"] = _u30()
		if kind & 0x40:
			for k in _u30():
				_u30()
		out.append(t)
	return out


func _const_value(i: int, kind: int):
	match kind:
		0x01:
			return strings[i] if i < strings.size() else ""
		0x03:
			return ints[i] if i < ints.size() else 0
		0x04:
			return uints[i] if i < uints.size() else 0
		0x06:
			return doubles[i] if i < doubles.size() else 0.0
		0x0A:
			return false
		0x0B:
			return true
	return null


# ---------------------------------------------------------------- class info

## Frame scripts of a class and its superclasses defined in this ABC: {frame index: method index}.
func frame_scripts(cls: String) -> Dictionary:
	var out := {}
	var chain: Array = []
	var c := cls
	while class_by_name.has(c) and not chain.has(c):
		chain.push_front(c)
		c = instances[class_by_name[c]]["super"]
	for name_ in chain:
		for t in instances[class_by_name[name_]]["traits"]:
			if t["kind"] == 1 and String(t["name"]).begins_with("frame") and String(t["name"]).substr(5).is_valid_int():
				out[int(String(t["name"]).substr(5)) - 1] = t["method"]
	return out


## Declared instance variables with default values (slots / consts).
func slot_defaults(cls: String) -> Dictionary:
	var out := {}
	var c := cls
	var seen := {}
	while class_by_name.has(c) and not seen.has(c):
		seen[c] = true
		for t in instances[class_by_name[c]]["traits"]:
			if (t["kind"] == 0 or t["kind"] == 6) and t.has("value") and not out.has(t["name"]):
				out[t["name"]] = t["value"]
		c = instances[class_by_name[c]]["super"]
	return out


## Instance variables that start as a class (`public var line1:Class = ModPackage_line1`, how a mod built with Flex
## names its embedded sounds): variable -> class name. Such a value is no constant of the variable: the constructor,
## which is not run, sets it (getlocal0, getlex <class>, initproperty <variable>).
var _class_vars: Dictionary = {}

func class_vars(cls: String) -> Dictionary:
	if _class_vars.has(cls):
		return _class_vars[cls]
	var out := {}
	if class_by_name.has(cls):
		var inst: Dictionary = instances[class_by_name[cls]]
		var vars := {}
		for t in inst["traits"]:
			if t["kind"] == 0 or t["kind"] == 6:
				vars[t["name"]] = true
		var code: PackedByteArray = bodies.get(inst["iinit"], {}).get("code", PackedByteArray())
		var pc := code.find(0xD0) if not vars.is_empty() else -1
		while pc >= 0:
			if pc + 1 < code.size() and code[pc + 1] == 0x60:
				var value := _read_u30(code, pc + 2)
				if value[1] < code.size() and (code[value[1]] == 0x68 or code[value[1]] == 0x61):
					var into: int = _read_u30(code, value[1] + 1)[0]
					if value[0] < multinames.size() and into < multinames.size():
						var n := String(multinames[into].get("name", ""))
						var c := find_class(String(multinames[value[0]].get("name", "")))
						if vars.has(n) and c != "":
							out[n] = c
			pc = code.find(0xD0, pc + 1)
	_class_vars[cls] = out
	return out


## True if cls or a superclass in this ABC declares the instance variable n (with or without a default).
func declares(cls: String, n: String) -> bool:
	var c := cls
	var seen := {}
	while class_by_name.has(c) and not seen.has(c):
		seen[c] = true
		for t in instances[class_by_name[c]]["traits"]:
			if (t["kind"] == 0 or t["kind"] == 6) and t["name"] == n:
				return true
		c = instances[class_by_name[c]]["super"]
	return false


## Static constants of a class (e.g. a mod's own compiled SDTMods.ModTypes).
func static_consts(cls: String) -> Dictionary:
	var out := {}
	if class_by_name.has(cls):
		for t in classes[class_by_name[cls]]["traits"]:
			if (t["kind"] == 0 or t["kind"] == 6) and t.has("value"):
				out[t["name"]] = t["value"]
	return out


## Full name of a class defined here by full or short name ("" if none).
func find_class(n: String) -> String:
	if class_by_name.has(n):
		return n
	for c in class_by_name:
		if String(c).get_slice(".", String(c).get_slice_count(".") - 1) == n:
			return c
	return ""


## Instance method / getter trait of cls or its superclasses: [kind, method index] or [].
func find_method(cls: String, n: String) -> Array:
	var ck := cls + "|" + n
	var found = _found_methods.get(ck)
	if found != null:
		return found
	found = []
	var c := cls
	var seen := {}
	while class_by_name.has(c) and not seen.has(c) and found.is_empty():
		seen[c] = true
		for t in instances[class_by_name[c]]["traits"]:
			if t["name"] == n and (t["kind"] == 1 or t["kind"] == 2):
				found = [t["kind"], t["method"]]
				break
		c = instances[class_by_name[c]]["super"]
	_found_methods[ck] = found
	return found


## Static method trait of cls: its method index, or -1.
func find_static_method(cls: String, n: String) -> int:
	var ck := cls + "|static|" + n
	var found = _found_methods.get(ck)
	if found != null:
		return found
	found = -1
	if class_by_name.has(cls):
		for t in classes[class_by_name[cls]]["traits"]:
			if t["name"] == n and t["kind"] == 1:
				found = t["method"]
				break
	_found_methods[ck] = found
	return found


## The class object of cls (what its name means in code): its static variables (constants with their values, the
## others null until its static initializer sets them), "__class__" and "__abc__". One per class, so the static
## variables keep their values; the static initializer runs when it is first made.
func class_object(cls: String) -> Dictionary:
	var o = _class_objects.get(cls)
	if o != null:
		return o
	o = {}
	if class_by_name.has(cls):
		for t in classes[class_by_name[cls]]["traits"]:
			if t["kind"] == 0 or t["kind"] == 6:
				o[t["name"]] = t.get("value")
	o["__class__"] = cls
	o["__abc__"] = self
	_class_objects[cls] = o
	if class_by_name.has(cls):
		run(classes[class_by_name[cls]]["cinit"], o)
	return o


## True if cls is (or extends) base within this ABC.
func extends_class(cls: String, base: String) -> bool:
	var c := cls
	var seen := {}
	while c != "" and not seen.has(c):
		if c == base:
			return true
		seen[c] = true
		if not class_by_name.has(c):
			return false
		c = instances[class_by_name[c]]["super"]
	return false


# ---------------------------------------------------------------- interpreter

const _GLOBAL := &"__global__"
static var _warned: Dictionary = {}


func _in() -> String:
	return " (%s)" % source if source != "" else ""


static var quiet := false   # no warnings (code run without the Loader, e.g. a package's initl: it fails as expected)


static func _warn(msg: String) -> void:
	if quiet:
		return
	if not _warned.has(msg):
		_warned[msg] = true
		push_warning(msg)
var source := ""         # the mod's file name, for warnings
var _thrown := ""         # a call failed (Flash would throw a TypeError): caught by the method's try block, if any
var host: Object = null   # resolves globals / classes: host.abc_global(name) -> value, host.abc_construct(name, args)
## Property names whose reads on host objects are noted (watch_reads): name -> true. Empty: nothing is noted.
static var _watched: Dictionary = {}
## What this code read of the watched names: name -> {object: true} (CharacterElementHelper: which slots' colours a
## package's code colours its pieces with).
var watched_reads: Dictionary = {}


## The colour parts (rgbFill...) this code set a colour transform on: object -> true (a dress whose bottoms follow
## its top's colour: the bottoms' own colour does nothing there, CharacterElementHelper.modFillLive).
var coloured: Dictionary = {}


## The static methods taken as values: method index -> Callable, one per method (as abc_bound for instance methods),
## so that removeEventListener / removePost find them again.
var static_bound: Dictionary = {}


## Notes from now on which host objects interpreted code reads property `n` of (watched_reads).
static func watch_reads(n: String) -> void:
	_watched[n] = true


## Runs method 'mi' with 'this' and returns its result. Unsupported instructions abort the method with a warning.
## run(): opcode -> its case in the instruction match (255: unsupported). A GDScript match tests its patterns one
## after the other (about 20 ns each), so the cases are numbered with the most used first.
static var _OP_GROUP: PackedByteArray = _op_groups()

static func _op_groups() -> PackedByteArray:
	var t := PackedByteArray()
	t.resize(256)
	t.fill(255)
	for k in _GROUP_OPS.size():
		for o in _GROUP_OPS[k]:
			t[o] = k
	return t

const _GROUP_OPS := [
	[0xD0, 0xD1, 0xD2, 0xD3],
	[0x66, 0x61, 0x68, 0x6A],
	[0x24],
	[0xD4, 0xD5, 0xD6, 0xD7],
	[0x02, 0x09, 0x82, 0x08, 0xF0, 0xF1],
	[0x46, 0x4F, 0x4C, 0x4A],
	[0x10, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17, 0x18, 0x19, 0x1A, 0x0C, 0x0D, 0x0E, 0x0F],
	[0x30, 0x1C],
	[0x2A],
	[0x29],
	[0xA0, 0xA1, 0xA2, 0xA3, 0xA4, 0xC5, 0xC6, 0xC7, 0xA8, 0xA9, 0xAA, 0xA5, 0xA6, 0xA7],
	[0xAB, 0xAC, 0xAD, 0xAE, 0xAF, 0xB0],
	[0x5D, 0x5E, 0x5F, 0x60],
	[0x80, 0x86],
	[0x47],
	[0x2C, 0x2D, 0x2E, 0x2F],
	[0x20, 0x21],
	[0x26],
	[0x27],
	[0x48],
	[0x75, 0x84],
	[0x73, 0x83, 0x74, 0x88],
	[0x70, 0x85],
	[0x62, 0x63],
	[0x92, 0x94, 0xC2, 0xC3],
	[0x96],
	[0x6C, 0x6D],
	[0x41],
	[0x42],
	[0x55],
	[0x56],
	[0x2B],
	[0x1D],
	[0x5A],
	[0x64, 0x65],
	[0x87],
	[0x90, 0xC4],
	[0x91, 0xC0],
	[0x93, 0xC1],
	[0xEF],
	[0x57],
	[0x40],
	[0x25],
	[0x28],
	[0x49],
	[0x76, 0x81],
	[0x77, 0x89],
	[0x95],
	[0x53],
	[0x32],
	[0x1E, 0x23],
	[0xB3, 0xB1],
	[0xB2],
	[0x67],
	[0xB4],
	[0x03],
	[0x1B],
]


## `outer`: the scope chain a closure was made in (newfunction), where it finds the variables of the functions
## around it.
func run(mi: int, this_obj, args: Array = [], outer: Array = []):
	if _freed(this_obj):
		return null
	var body: Dictionary = bodies.get(mi, {})
	if body.is_empty():
		return null
	var code: PackedByteArray = body["code"]
	var locals: Array = []
	locals.resize(maxi(int(body["locals"]), args.size() + 1))
	locals[0] = this_obj
	for i in args.size():
		locals[i + 1] = args[i]
	var stack: Array = []
	var scopes: Array = []
	_thrown = ""
	var pc := 0
	var steps := 0
	while pc < code.size():
		steps += 1
		if steps > 200000:
			_warn("ABC: step limit in %s%s" % [methods[mi]["name"], _in()])
			return null
		var at := pc
		var op := code[pc]
		pc += 1
		var grp := _OP_GROUP[op]
		if grp < 12:
			match grp:
				0:  # 0xD0, 0xD1, 0xD2, 0xD3
					stack.append(locals[op - 0xD0])
				1:  # 0x66, 0x61, 0x68, 0x6A getproperty, setproperty, initproperty, deleteproperty
					var ni := code[pc]
					if ni < 0x80:
						pc += 1
					else:
						var r := _read_u30(code, pc)
						ni = r[0]
						pc = r[1]
					var value = null
					if op == 0x61 or op == 0x68:
						value = stack.pop_back()
					var key = _mn_names[ni]
					if key == null:
						key = stack.pop_back()
					var obj = stack.pop_back()
					if op == 0x66:
						stack.append(_prop_get(obj, key))
					elif op == 0x6A:
						stack.append(true)
					else:
						_prop_set(obj, key, value)
				2:  # 0x24
					var b := code[pc]
					pc += 1
					stack.append(b - 256 if b > 127 else b)
				3:  # 0xD4, 0xD5, 0xD6, 0xD7
					locals[op - 0xD4] = stack.pop_back()
				4:  # 0x02, 0x09, 0x82, 0x08, 0xF0, 0xF1 nop, label, coerce_a, kill(u30), debugline, debugfile
					if op == 0x08 or op == 0xF0 or op == 0xF1:
						pc = _skip_u30(code, pc)
				5:  # 0x46, 0x4F, 0x4C, 0x4A callproperty, callpropvoid, callproplex, constructprop
					var r := _read_u30(code, pc)
					var r2 := _read_u30(code, r[1])
					pc = r2[1]
					var argc: int = r2[0]
					var call_args := stack.slice(stack.size() - argc) if argc > 0 else []
					stack.resize(stack.size() - argc)
					var key = _mn_names[r[0]]
					if key == null:
						key = stack.pop_back()
					var obj = stack.pop_back()
					var res = _construct(obj, String(key), call_args) if op == 0x4A else _call(obj, String(key), call_args)
					if op != 0x4F:
						stack.append(res)
				6:  # 0x10, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17, 0x18, 0x19, 0x1A, 0x0C, 0x0D, 0x0E, 0x0F
					var off := _s24(code, pc)
					pc += 3
					var jump := false
					match op:
						0x10:
							jump = true
						0x11:
							jump = _truthy(stack.pop_back())
						0x12:
							jump = not _truthy(stack.pop_back())
						_:
							var b = stack.pop_back()
							var a = stack.pop_back()
							match op:
								0x13: jump = _compare(0xAB, a, b)
								0x14: jump = not _compare(0xAB, a, b)
								0x15: jump = _compare(0xAD, a, b)
								0x16: jump = _compare(0xAE, a, b)
								0x17: jump = _compare(0xAF, a, b)
								0x18: jump = _compare(0xB0, a, b)
								0x19: jump = _compare(0xAC, a, b)
								0x1A: jump = not _compare(0xAC, a, b)
								0x0C: jump = not _compare(0xAD, a, b)
								0x0D: jump = not _compare(0xAE, a, b)
								0x0E: jump = not _compare(0xAF, a, b)
								0x0F: jump = not _compare(0xB0, a, b)
					if jump:
						pc += off
				7:  # 0x30, 0x1C pushscope, pushwith
					scopes.append(stack.pop_back())
				8:  # 0x2A
					stack.append(stack.back())
				9:  # 0x29
					stack.pop_back()
				10:  # 0xA0, 0xA1, 0xA2, 0xA3, 0xA4, 0xC5, 0xC6, 0xC7, 0xA8, 0xA9, 0xAA, 0xA5, 0xA6, 0xA7
					var b = stack.pop_back()
					var a = stack.pop_back()
					stack.append(_arith(op, a, b))
				11:  # 0xAB, 0xAC, 0xAD, 0xAE, 0xAF, 0xB0
					var b = stack.pop_back()
					var a = stack.pop_back()
					stack.append(_compare(op, a, b))
		else:
			match grp:
				12:  # 0x5D, 0x5E, 0x5F, 0x60 findpropstrict, findproperty, finddef, getlex
					var r := _read_u30(code, pc)
					pc = r[1]
					var nm := String(multinames[r[0]].get("name", ""))
					var owner = _find_in_scopes(nm, scopes, outer)
					if owner == null:
						owner = _find(this_obj, nm)
					if op == 0x60:
						stack.append(_prop_get(owner, nm))
					else:
						stack.append(owner)
				13:  # 0x80, 0x86 coerce, astype
					pc = _skip_u30(code, pc)
				14:  # 0x47
					return null
				15:  # 0x2C, 0x2D, 0x2E, 0x2F
					var r := _read_u30(code, pc)
					pc = r[1]
					match op:
						0x2C: stack.append(strings[r[0]])
						0x2D: stack.append(ints[r[0]])
						0x2E: stack.append(uints[r[0]])
						0x2F: stack.append(doubles[r[0]])
				16:  # 0x20, 0x21
					stack.append(null)
				17:  # 0x26
					stack.append(true)
				18:  # 0x27
					stack.append(false)
				19:  # 0x48
					return stack.pop_back()
				20:  # 0x75, 0x84
					stack.append(float(_num(stack.pop_back())))
				21:  # 0x73, 0x83, 0x74, 0x88 convert_i / coerce_i / convert_u / coerce_u
					stack.append(int(_num(stack.pop_back())))
				22:  # 0x70, 0x85 convert_s, coerce_s
					var v = stack.pop_back()
					stack.append(_str(v) if not (op == 0x85 and v == null) else null)
				23:  # 0x62, 0x63
					var r := _read_u30(code, pc)
					pc = r[1]
					if r[0] >= locals.size():
						locals.resize(r[0] + 1)
					if op == 0x62:
						stack.append(locals[r[0]])
					else:
						locals[r[0]] = stack.pop_back()
				24:  # 0x92, 0x94, 0xC2, 0xC3 inclocal, declocal (+ _i)
					var r := _read_u30(code, pc)
					pc = r[1]
					locals[r[0]] = _num(locals[r[0]]) + (1 if op == 0x92 or op == 0xC2 else -1)
				25:  # 0x96
					stack.append(not _truthy(stack.pop_back()))
				26:  # 0x6C, 0x6D getslot, setslot
					var r := _read_u30(code, pc)
					pc = r[1]
					if op == 0x6D:
						var v = stack.pop_back()
						var o = stack.pop_back()
						if o is Dictionary:
							o[r[0]] = v
					else:
						var o = stack.pop_back()
						stack.append(o.get(r[0]) if o is Dictionary else null)
				27:  # 0x41 call
					var r := _read_u30(code, pc)
					pc = r[1]
					var call_args := stack.slice(stack.size() - r[0]) if r[0] > 0 else []
					stack.resize(stack.size() - r[0])
					stack.pop_back()  # receiver
					var fn = stack.pop_back()
					stack.append(fn.callv(call_args) if fn is Callable and fn.is_valid() else null)
				28:  # 0x42 construct
					var r := _read_u30(code, pc)
					pc = r[1]
					var call_args := stack.slice(stack.size() - r[0]) if r[0] > 0 else []
					stack.resize(stack.size() - r[0])
					var cls_obj = stack.pop_back()
					if host != null and cls_obj is Dictionary and cls_obj.has("__class__"):
						stack.append(host.abc_construct(String(cls_obj["__class__"]), call_args))
					else:
						stack.append(null)
				29:  # 0x55 newobject
					var r := _read_u30(code, pc)
					pc = r[1]
					var o := {}
					for i in r[0]:
						var v = stack.pop_back()
						var k = stack.pop_back()
						o[str(k)] = v
					stack.append(o)
				30:  # 0x56 newarray
					var r := _read_u30(code, pc)
					pc = r[1]
					var a := stack.slice(stack.size() - r[0]) if r[0] > 0 else []
					stack.resize(stack.size() - r[0])
					stack.append(a)
				31:  # 0x2B
					var a = stack.pop_back()
					var b = stack.pop_back()
					stack.append(a)
					stack.append(b)
				32:  # 0x1D popscope
					scopes.pop_back()
				33:  # 0x5A newcatch (its scope object)
					pc = _skip_u30(code, pc)
					stack.append({})
				34:  # 0x64, 0x65 getglobalscope, getscopeobject
					var idx := 0
					if op == 0x65:
						idx = code[pc]
						pc += 1
					stack.append(scopes[idx] if op == 0x65 and idx < scopes.size() else this_obj)
				35:  # 0x87 astypelate
					stack.pop_back()
				36:  # 0x90, 0xC4
					stack.append(-_num(stack.pop_back()))
				37:  # 0x91, 0xC0
					stack.append(_num(stack.pop_back()) + 1)
				38:  # 0x93, 0xC1
					stack.append(_num(stack.pop_back()) - 1)
				39:  # 0xEF debug
					pc += 1
					pc = _skip_u30(code, pc)
					pc += 1
					pc = _skip_u30(code, pc)
				40:  # 0x57 newactivation (slots kept by index; "__slots__": the names, for closures)
					stack.append({"__slots__": body["act"]})
				41:  # 0x40 newfunction: a closure over the current scope chain (activations shared, not copied)
					var r := _read_u30(code, pc)
					pc = r[1]
					var fm: int = r[0]
					var chain: Array = outer + scopes
					stack.append(func(...fargs: Array): return run(fm, this_obj, fargs, chain))
				42:  # 0x25
					var r := _read_u30(code, pc)
					pc = r[1]
					var v: int = r[0] & 0xFFFF   # (a negative value is written as 30 bits: only its low 16 count)
					stack.append(v - 0x10000 if v & 0x8000 else v)
				43:  # 0x28
					stack.append(NAN)
				44:  # 0x49 constructsuper
					var r := _read_u30(code, pc)
					pc = r[1]
					stack.resize(stack.size() - r[0] - 1)
				45:  # 0x76, 0x81
					stack.append(_truthy(stack.pop_back()))
				46:  # 0x77, 0x89
					pass
				47:  # 0x95
					var v = stack.pop_back()
					stack.append("string" if v is String else "number" if (v is int or v is float) else "boolean" if v is bool \
						else "undefined" if v == null else "object")
				48:  # 0x53 applytype: Vector.<T> (`new <MovieClip>[a, b]`): an Array here
					var r := _read_u30(code, pc)
					pc = r[1]
					stack.resize(stack.size() - r[0])   # the type parameters
					stack.pop_back()   # Vector
					stack.append({"__class__": "Vector"})
				49:  # 0x32 hasnext2 (for-in / for-each: object and index registers)
					var r := _read_u30(code, pc)
					var r2 := _read_u30(code, r[1])
					pc = r2[1]
					var o = locals[r[0]]
					var idx := int(_num(locals[r2[0]]))
					if idx < _iter_keys(o).size():
						locals[r2[0]] = idx + 1
						stack.append(true)
					else:
						locals[r[0]] = null
						stack.append(false)
				50:  # 0x1E, 0x23 nextname, nextvalue
					var idx := int(_num(stack.pop_back())) - 1
					var o = stack.pop_back()
					var keys := _iter_keys(o)
					if idx < 0 or idx >= keys.size():
						stack.append(null)
					elif op == 0x1E:
						stack.append(keys[idx])
					else:
						stack.append(o[keys[idx]] if (o is Array or o is Dictionary) else _prop_get(o, keys[idx]))
				51:  # 0xB3, 0xB1 istypelate, instanceof
					var t = stack.pop_back()
					stack.append(_is_type(stack.pop_back(), t))
				52:  # 0xB2 istype
					var r := _read_u30(code, pc)
					pc = r[1]
					var nm := String(multinames[r[0]].get("name", ""))
					stack.append(_is_type(stack.pop_back(), {"__class__": nm}))
				53:  # 0x67 getouterscope
					var r := _read_u30(code, pc)
					pc = r[1]
					stack.append(outer[r[0]] if r[0] < outer.size() else this_obj)
				54:  # 0xB4 in
					var o = stack.pop_back()
					var k = stack.pop_back()
					stack.append(_iter_keys(o).has(k) if not o is Object else _has(o, str(k)))
				55:  # 0x03 throw: to the method's catch block, if any (lenient: else on)
					stack.pop_back()
					_thrown = "ABC: exception thrown in %s%s" % [methods[mi]["name"], _in()]
				56:  # 0x1B lookupswitch
					var dflt := _s24(code, pc)
					var r := _read_u30(code, pc + 3)
					var cases: int = r[0]
					var idx := int(_num(stack.pop_back()))
					var off := dflt
					if idx >= 0 and idx <= cases:
						off = _s24(code, r[1] + idx * 3)
					pc = at + off
				_:
					_warn("ABC: unsupported instruction 0x%02x in %s%s; script stopped" % [op, methods[mi]["name"], _in()])
					return null
		if _thrown != "":
			# inside a try block: on to its catch, as Flash does; elsewhere the script carries on (lenient)
			var msg := _thrown
			_thrown = ""
			var caught := false
			for h in body["exc"]:
				if at >= h[0] and at < h[1]:
					stack.clear()
					stack.append({"message": "TypeError"})
					scopes.clear()
					pc = h[2]
					caught = true
					break
			if not caught:
				_warn(msg)
	return null


static func _read_u30(code: PackedByteArray, pc: int) -> Array:
	var v := 0
	var shift := 0
	for i in 5:
		if pc >= code.size():
			break
		var b := code[pc]
		pc += 1
		v |= (b & 0x7f) << shift
		shift += 7
		if not b & 0x80:
			break
	return [v, pc]


static func _skip_u30(code: PackedByteArray, pc: int) -> int:
	return _read_u30(code, pc)[1]


static func _s24(code: PackedByteArray, pc: int) -> int:
	var v := code[pc] | (code[pc + 1] << 8) | (code[pc + 2] << 16)
	return v - 0x1000000 if v & 0x800000 else v


static func _truthy(v) -> bool:
	if v == null:
		return false
	if v is bool:
		return v
	if v is int:
		return v != 0
	if v is float:
		return v != 0.0 and not is_nan(v)
	if v is String:
		return v != ""
	return true


static func _num(v) -> float:
	if v is int or v is float:
		return v
	if v is bool:
		return 1.0 if v else 0.0
	if v is String:
		return float(v) if v.is_valid_float() else NAN
	return 0.0 if v == null else NAN


static func _str(v) -> String:
	if v == null:
		return "null"
	if v is float and v == floorf(v) and absf(v) < 1e15:
		return str(int(v))
	return str(v)


static func _arith(op: int, a, b):
	match op:
		0xA0, 0xC5:
			if a is String or b is String:
				return _str(a) + _str(b)
			if a is Array and b is Array:
				return a + b
			return _num(a) + _num(b)
		0xA1, 0xC6:
			return _num(a) - _num(b)
		0xA2, 0xC7:
			return _num(a) * _num(b)
		0xA3:
			return _num(a) / _num(b) if _num(b) != 0 else (INF if _num(a) > 0 else -INF if _num(a) < 0 else NAN)
		0xA4:
			return fmod(_num(a), _num(b))
		0xA8:
			return int(_num(a)) & int(_num(b))
		0xA9:
			return int(_num(a)) | int(_num(b))
		0xAA:
			return int(_num(a)) ^ int(_num(b))
		0xA5:
			return int(_num(a)) << (int(_num(b)) & 31)
		0xA6, 0xA7:
			return int(_num(a)) >> (int(_num(b)) & 31)
	return null


static func _compare(op: int, a, b) -> bool:
	if a is StringName:   # (a Godot name read by game code is text to the mod)
		a = String(a)
	if b is StringName:
		b = String(b)
	match op:
		0xAB:
			if (a is int or a is float) and (b is int or b is float):
				return a == b
			if typeof(a) == typeof(b):
				return a == b
			if a == null or b == null:
				return a == null and b == null
			return _num(a) == _num(b)
		0xAC:
			return typeof(a) == typeof(b) and a == b if not ((a is int or a is float) and (b is int or b is float)) else a == b
	if a is String and b is String:
		match op:
			0xAD: return a < b
			0xAE: return a <= b
			0xAF: return a > b
			0xB0: return a >= b
	var x := _num(a)
	var y := _num(b)
	match op:
		0xAD: return x < y
		0xAE: return x <= y
		0xAF: return x > y
		0xB0: return x >= y
	return false


# ---- property access on host objects

func _abc_method(obj: Object, n: String) -> Array:
	if obj.has_meta(&"abc_class"):
		var a: FlashAbc = obj.get_meta(&"abc")
		return a.find_method(String(obj.get_meta(&"abc_class")), n)
	return []


func _has(obj: Object, n: String) -> bool:
	if _kind(obj, n) != NEITHER or not _abc_method(obj, n).is_empty():
		return true
	return obj is FlashMovieClip and (obj._named.has(n) or obj._dyn.has(n))


## The property names of obj's class (its script, else its engine class). get_property_list builds the whole list
## (about 130 us on a movie clip) and mod code looks up a global name like ColorTransform each frame: the names are
## kept per class.
static var _class_props: Dictionary = {}

static func _prop_names(obj: Object) -> Dictionary:
	var key = obj.get_script()
	if key == null:
		key = obj.get_class()
	var names: Dictionary = _class_props.get(key, {})
	if names.is_empty():
		for p in obj.get_property_list():
			names[p["name"]] = true
		_class_props[key] = names
	return names


## What name n is on obj's class: a METHOD (has_method), else a PROPERTY (script or engine), else NEITHER. Kept per
## class like _prop_names: has_method on each property access was a large part of a mod's per-frame cost.
enum {METHOD, PROPERTY, NEITHER}
static var _class_kinds: Dictionary = {}

static func _kind(obj: Object, n: String) -> int:
	var key = obj.get_script()
	if key == null:
		key = obj.get_class()
	var kinds = _class_kinds.get(key)
	if kinds == null:
		kinds = {}
		_class_kinds[key] = kinds
	var r = kinds.get(n)
	if r == null:
		r = METHOD if obj.has_method(n) else PROPERTY if _prop_names(obj).has(n) else NEITHER
		kinds[n] = r
	return r


## True for an object the runtime has freed (Flash.dispose_later): mod code still holding one sees null.
static func _freed(v) -> bool:
	return typeof(v) == TYPE_OBJECT and not is_instance_valid(v)


## The scope object that holds variable n: an activation of a function around the code (a closure's outer
## variables), or a class object whose static method or variable it is. null: none (then _find).
func _find_in_scopes(n: String, scopes: Array, outer: Array):
	for list in [scopes, outer]:
		for i in range(list.size() - 1, -1, -1):
			var s = list[i]
			if s is Dictionary:
				var sl = s.get("__slots__")
				if sl != null:
					if sl.has(n):
						return s
				elif s.has("__abc__") and (s.has(n) or s["__abc__"].find_static_method(s["__class__"], n) >= 0):
					return s
	return null


## The keys a for-in / for-each loop goes over: an array's indexes, an object's own names.
static func _iter_keys(o) -> Array:
	if o is Array:
		return range(o.size())
	if o is Dictionary:
		return o.keys().filter(func(k): return not (k is String and k.begins_with("__")))
	if o is FlashMovieClip:
		return o._dyn.keys()
	return []


## `v is T` for the Flash classes mods test (and the mod's own classes).
static func _is_type(v, t) -> bool:
	if v == null:
		return false
	var n := String(t["__class__"]) if t is Dictionary and t.has("__class__") else ""
	match n.get_slice(".", n.get_slice_count(".") - 1):
		"":
			return true
		"MovieClip":
			return v is FlashMovieClip
		"Sprite", "DisplayObjectContainer":
			return v is FlashSprite
		"DisplayObject", "InteractiveObject":
			return v is FlashDisplayObject
		"Array", "Vector":
			return v is Array
		"String":
			return v is String
		"Number":
			return v is float or v is int
		"int", "uint":
			return v is int or (v is float and v == floorf(v))
		"Boolean":
			return v is bool
		"Function":
			return v is Callable
		"Object":
			return true
		"Dictionary":
			return v is Dictionary
		"Sound":
			return v is FlashSound
	if v is Object and v.has_meta(&"abc_class"):
		var a: FlashAbc = v.get_meta(&"abc")
		return a.extends_class(String(v.get_meta(&"abc_class")), n)
	return false


func _find(this_obj, n: String):
	if _freed(this_obj):
		return null
	if this_obj is Object and _has(this_obj, n):
		return this_obj
	if host != null and host.abc_has_global(n):
		return _GLOBAL
	return this_obj


func _prop_get(obj, key):
	if _freed(obj):
		return null
	if obj is StringName and obj == _GLOBAL:
		return host.abc_global(String(key)) if host != null else null
	if obj is Dictionary:
		var sl = obj.get("__slots__")
		if sl != null:   # an activation: its variables by slot
			var si = sl.get(str(key))
			return obj.get(si) if si != null else null
		if obj.has("__abc__") and not obj.has(str(key)):   # a static method, as a value
			var smi: int = obj["__abc__"].find_static_method(obj["__class__"], str(key))
			if smi >= 0:
				var sa: FlashAbc = obj["__abc__"]
				var sf = sa.static_bound.get(smi)
				if sf == null:
					sf = func(...fa: Array): return sa.run(smi, obj, fa)
					sa.static_bound[smi] = sf
				return sf
		match obj.get("__host_object__"):
			"Math":
				if str(key) == "PI":
					return PI
			"transform":
				match str(key):
					"colorTransform": return obj["obj"].colorTransform
					"matrix": return obj["obj"].matrix
			"loaderInfo":
				if str(key) == "applicationDomain":
					return {"__host_object__": "appdomain"}
			"ApplicationDomain":
				if str(key) == "currentDomain":
					return {"__host_object__": "appdomain"}
		return obj.get(str(key))
	if obj is Array:
		if str(key) == "length":
			return obj.size()
		var i := int(_num(key))
		return obj[i] if i >= 0 and i < obj.size() else null
	if obj is String:
		return obj.length() if str(key) == "length" else null
	if obj is Vector2:   # a Point
		match str(key):
			"x": return obj.x
			"y": return obj.y
			"length": return obj.length()
		return null
	if obj is Object:
		var k := str(key)
		if obj is FlashDisplayObject:
			if k == "name":   # the instance name (the Godot node's name can differ, and is a StringName)
				return obj.flash_name
			if k == "transform":
				return {"__host_object__": "transform", "obj": obj}
			if k == "loaderInfo":
				return {"__host_object__": "loaderInfo"}
		if _watched.has(k):
			watched_reads.get_or_add(k, {})[obj] = true
		var kind := _kind(obj, k)
		# a named child (MainHair, outline, ...) comes before a method of that name; a property comes first (obj.get
		# finds a child through _get only when the class has no property of that name)
		if kind != PROPERTY and obj is FlashMovieClip:
			var c = obj._named.get(k)
			if c != null:
				return c
		if kind == METHOD:
			return Callable(obj, k)
		var v = obj.get(k)
		if v == null:
			var m := _abc_method(obj, k)
			if not m.is_empty():
				var a: FlashAbc = obj.get_meta(&"abc")
				var mi: int = m[1]
				if m[0] == 2:
					return a.run(mi, obj)
				# one Callable per method and object, so that removeEventListener / removePost find it again
				var bound: Dictionary = obj.get_meta(&"abc_bound") if obj.has_meta(&"abc_bound") else {}
				var f = bound.get(mi)
				if f == null:
					f = func(...fa: Array): return a.run(mi, obj, fa)
					bound[mi] = f
					obj.set_meta(&"abc_bound", bound)
				return f
		return v
	return null


func _prop_set(obj, key, value) -> void:
	if _freed(obj):
		return
	if obj is Dictionary and obj.get("__host_object__") == "transform":
		match str(key):
			"colorTransform":
				var o = obj["obj"]
				if not o.has_meta(&"colourLock"):   # (a colour the player chose, ModCatalog.body_colours)
					o.colorTransform = value
				if o.flash_name.begins_with("rgbFill"):   # (an SDT costume's colour parts: rgbFill, rgbFill2)
					coloured[o] = true
			"matrix": obj["obj"].matrix = value
	elif obj is Dictionary:
		var sl = obj.get("__slots__")
		if sl != null:
			var si = sl.get(str(key))
			if si != null:
				obj[si] = value
			return
		obj[str(key)] = value
	elif obj is Array:
		var i := int(_num(key))
		if i >= obj.size():
			obj.resize(i + 1)
		obj[i] = value
	elif obj is Object:
		obj.set(str(key), value)


func _call(obj, n: String, args: Array):
	if _freed(obj):
		return null
	if obj is StringName and obj == _GLOBAL:
		return host.abc_call_global(n, args) if host != null else null
	if obj is Dictionary and obj.has("__host_object__"):
		return host.abc_call_object(obj, n, args) if host != null else null
	if (n == "tryToSetFill" or n == "tryToSetFillChildren") and args.size() == 3 and args[1] is String \
			and args[2] is FlashColorTransform and (args[0] == null or args[0] is FlashSprite):
		# the game's own CharacterControl.tryToSetFill(Children), which mods copy (a package's own method, a static
		# helper class): run natively, it is often their busiest per-frame code. The parts it colours are noted as
		# with a colorTransform set by the code (coloured).
		if args[0] != null:
			CharacterControl.tryToSetFillChildren(args[0], args[1], args[2],
				coloured if args[1].begins_with("rgbFill") else null)
		return null
	if obj is Dictionary:
		if obj.has("__abc__"):   # a static method of the mod's own class
			var smi: int = obj["__abc__"].find_static_method(obj["__class__"], n)
			if smi >= 0:
				return obj["__abc__"].run(smi, obj, args)
		var df = _prop_get(obj, n)
		if df is Callable and df.is_valid():
			return df.callv(args)
	if obj is Callable:
		match n:
			"apply":
				return obj.callv(args[1] if args.size() > 1 and args[1] is Array else [])
			"call":
				return obj.callv(args.slice(1))
	if obj is Array:
		match n:
			"push":
				obj.append_array(args)
				return obj.size()
			"forEach":
				if not args.is_empty() and args[0] is Callable:
					for i in obj.size():
						args[0].call(obj[i], i, obj)
				return null
			"indexOf":
				return obj.find(args[0]) if not args.is_empty() else -1
			"pop":
				return obj.pop_back()
			"shift":
				return obj.pop_front()
			"slice":
				var a0 := int(_num(args[0])) if args.size() > 0 else 0
				var a1: int = int(_num(args[1])) if args.size() > 1 else obj.size()
				return obj.slice(a0, a1)
			"concat":
				var out: Array = obj.duplicate()
				for v in args:
					if v is Array:
						out.append_array(v)
					else:
						out.append(v)
				return out
			"splice":
				var at := int(_num(args[0])) if args.size() > 0 else 0
				if at < 0:
					at = maxi(0, obj.size() + at)
				var cnt: int = maxi(0, int(_num(args[1]))) if args.size() > 1 else obj.size() - at   # (AS3: < 0 removes none)
				var removed: Array = obj.slice(at, at + cnt)
				for k in removed.size():
					obj.remove_at(at)
				for k in range(args.size() - 1, 1, -1):
					obj.insert(at, args[k])
				return removed
			"join":
				return (args[0] if not args.is_empty() else ",").join(PackedStringArray(obj.map(func(v): return _str(v))))
		return null
	if obj is String:
		match n:
			"toLowerCase": return obj.to_lower()
			"toUpperCase": return obj.to_upper()
			"split": return Array(obj.split(str(args[0]))) if not args.is_empty() else [obj]
		return null
	if obj is Object:
		if obj.has_method(n):
			var argc: int = obj.get_method_argument_count(n) if obj.has_method(n) else args.size()
			return obj.callv(n, args.slice(0, argc) if args.size() > argc else args)
		var m := _abc_method(obj, n)
		if not m.is_empty() and m[0] == 1:
			var a: FlashAbc = obj.get_meta(&"abc")
			return a.run(m[1], obj, args)
		var f = obj.get(n)
		if f is Callable and f.is_valid():
			return f.callv(args)
	var msg := "ABC: no method %s on %s%s" % [n, obj.get_class() if obj is Object else type_string(typeof(obj)), _in()]
	if obj == null:
		_thrown = msg
	else:
		_warn(msg)
	return null


func _construct(obj, n: String, args: Array):
	if host == null:
		return null
	# `new this.Cls(...)`: a class object kept in a variable (a game class from the Loader's eDOM.getDefinition)
	if obj is Object and is_instance_valid(obj):
		var v = obj.get(n)
		if v is Dictionary and v.has("__class__"):
			n = String(v["__class__"])
	return host.abc_construct(n, args)
