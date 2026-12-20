class_name MenuSchema
extends RefCounted
## Port addition (not in the original game): the sections, groups and controls of the new menu (SDTMenu), and the
## generated settings pages of extensions. The controls read and set the game state through its owners
## (GameOptions, CharacterControl, Her, Him, ...) and carry an id and a scope (global / character / position).
## The control spec format is described in MenuWidgets.


static func _save_char() -> void:
	g.saveData.saveCharData()


## Her throat bulge is saved with her character while throatcumbulge is on (code field throatvanillabulge).
static func _bulge_per_char() -> bool:
	return Extensions.is_on("throatcumbulge")


static func _save_bulge() -> void:
	GameOptions.saveThroatBulge()
	if _bulge_per_char():
		_save_char()


# ---------------------------------------------------------------- control helpers

static func toggle(label: String, tip: String, get_fn: Callable, set_fn: Callable, extra := {}) -> Dictionary:
	return _with({"type": "toggle", "label": label, "tip": tip, "get": get_fn, "set": set_fn}, extra)


## A classic checkbox: on = its state, clicking calls its handler (which flips the setting and the box).
static func check(label: String, tip: String, box: Callable, handler: Callable, extra := {}) -> Dictionary:
	return toggle(label, tip, func(): return box.call().on, func(on: bool):
		if on != box.call().on:
			handler.call(), extra)


## A classic slider (SDTSlider, 0..1 handle position): moves the handle, then calls its "sliderChanged" handler;
## "handleReleased" when let go; reset = the classic default button.
static func slider(label: String, tip: String, sl: Callable, changed: Callable, released: Callable,
		reset := Callable(), extra := {}) -> Dictionary:
	var s := {"type": "slider", "label": label, "tip": tip,
		"get": func(): return sl.call().currentValue(1000) / 1000.0,
		"set": func(v: float): sl.call().setPos(v); changed.call(),
		"release": released}
	if reset.is_valid():
		s["reset"] = reset
	return _with(s, extra)


## A list with options; index() and pick(i).
static func pick(label: String, tip: String, options: Callable, index: Callable, pick_fn: Callable, extra := {}) -> Dictionary:
	return _with({"type": "pick", "label": label, "tip": tip, "options": options, "index": index, "pick": pick_fn}, extra)


## A classic arrow list (◄ name ►): pick(i) presses the arrows until the index is i.
static func arrows(label: String, tip: String, options: Callable, index: Callable, left: Callable, right: Callable,
		extra := {}) -> Dictionary:
	return pick(label, tip, options, index, func(i: int):
		for _guard in 64:
			var cur: int = index.call()
			if cur < i:
				right.call()
			elif cur > i:
				left.call()
			if index.call() == cur:
				break, extra)


static func choice(label: String, tip: String, options, get_fn: Callable, set_fn: Callable, extra := {}) -> Dictionary:
	return _with({"type": "choice", "label": label, "tip": tip, "options": options, "get": get_fn, "set": set_fn}, extra)


## One thing done in two places, side by side under column names (a "heads" row above them): `cells` are two specs
## (setting_control, ...), one per name in `heads`. The row takes the cells' level; its reset sets both back.
static func pair(label: String, heads: Array, cells: Array, extra := {}) -> Dictionary:
	var tips: PackedStringArray = []
	for i in cells.size():
		tips.append("%s: %s" % [heads[i] if i < heads.size() else "", cells[i].get("tip", "")])
	var spec := {"type": "pair", "label": label, "tip": "\n".join(tips), "heads": heads, "cells": cells,
		"restore": func(): MenuFold.reset(cells)}
	if cells[0].has("level"):
		spec["level"] = cells[0]["level"]
	return _with(spec, extra)


## The column names over the pair rows that follow (`level` "detail": the line inside the Fine-tune fold).
static func heads(names: Array, level := "") -> Dictionary:
	var spec := {"type": "heads", "label": "", "heads": names}
	if level != "":
		spec["level"] = level
	return spec


static func actions(label: String, tip: String, buttons: Array, extra := {}) -> Dictionary:
	return _with({"type": "actions", "label": label, "tip": tip, "buttons": buttons}, extra)


## A colour (CharacterControl RGB {r, g, b, a}): get() returns it, setter(c, fill) applies it.
static func colour(label: String, tip: String, get_fn: Callable, setter: Callable, fill := "rgbFill", alpha := true,
		extra := {}) -> Dictionary:
	return _with({"type": "color", "label": label, "tip": tip, "alpha": alpha, "get": get_fn,
		"set": func(c: Dictionary): setter.call(c, fill), "release": _save_char}, extra)


static func hsl(label: String, tip: String, get_fn: Callable, apply: Callable, remove: Callable) -> Dictionary:
	return {"type": "hsl", "label": label, "tip": tip, "get": get_fn, "set": apply, "remove": func(): remove.call(); _save_char(),
		"release": _save_char}


## A game switch kept in g (GameOptions): on = g.<key>, set = GameOptions.set<Key>(on), which saves it. Global.
static func option(label: String, tip: String, key: String, extra := {}) -> Dictionary:
	var setter := Callable(GameOptions, "set" + key[0].to_upper() + key.substr(1))
	return toggle(label, tip, func(): return bool(g.get(key)), func(on: bool): setter.call(on),
		_with({"id": key, "scope": "global"}, extra))


static func note(text: String) -> Dictionary:
	return {"type": "note", "text": text}


static func _with(spec: Dictionary, extra: Dictionary) -> Dictionary:
	spec.merge(extra, true)
	return spec


## The list page of a costume slot (ModPickList).
static func _element_list(label: String, helper: Callable) -> Dictionary:
	var parent := _list_parent("clothes")
	return {"title": label, "parent": parent,
		"builtins": func(): return helper.call().elementNameList,
		"entries": func(): return helper.call().modEntries,
		"index": func():
			var h: CharacterElementHelper = helper.call()
			return h.elementNameList.size() + h.modEntryIndex if h.modEntryIndex >= 0 else h.selection,
		"pick": func(i: int):
			var h: CharacterElementHelper = helper.call()
			var cur: int = h.elementNameList.size() + h.modEntryIndex if h.modEntryIndex >= 0 else h.selection
			h._step(i - cur)}


## The page a list page goes back to: the one it was opened from (a list opened from a list: that one's).
static func _list_parent(default: String) -> String:
	var m: SDTMenu = SDTMenu.instance
	if m == null:
		return default
	if m.section == ModPickList.SECTION:
		return str(m._find_section(ModPickList.SECTION).get("parent", default))
	return m.section if m.query == "" else default


## A costume slot (CharacterElementHelper): the list (built-in items, then clothing mods) and its colours.
## How many colours of other slots a slot's row can hold (_guests).
const GUEST_COLOURS := 6
## The most body piece colour swatches shown (_body_colours).
const BODY_COLOURS := 10


## The worn body pieces' colours (ModCatalog.body_swatches): one swatch for each colour a piece has parts of.
static func _body_colours() -> Dictionary:
	var swatches := func() -> Array: return g.modCatalog.body_swatches() if g.modCatalog != null else []
	var colors: Array = []
	for i in BODY_COLOURS:
		var sw := func(): var all: Array = swatches.call(); return all[i] if i < all.size() else null
		colors.append({"type": "color", "label": "", "release": _save_char, "alpha": CharacterElementHelper.all_alpha,
			"label_fn": func(): var s = sw.call(); return s[0] if s != null else "",
			"visible": func(): return sw.call() != null,
			"get": func(): var s = sw.call(); return s[1].call() if s != null else null,
			"set": func(c: Dictionary):
				var s = sw.call()
				if s != null:
					s[2].call(c)})
	return {"type": "colors", "label": "Body piece colours", "keywords": "moreclothing body colour",
		"tip": "The colours of the body pieces that are on, for the parts their mods made colourable. Point at a swatch to see its piece. A colour chosen here stays over the slot's and over one the mod's own code gives it.",
		"scope": "character", "visible": func(): return not swatches.call().is_empty(), "colors": colors}


## Whether slot h's colour `fill` ("rgbFill" / "rgbFill2") does something on what she wears there. A worn mod
## without colourable parts gets the whole-piece tint instead; a colour a worn mod's code colours its own parts with
## shows as well (a bodysuit's seams from the Bra colour); a mod's colours only with parts they colour.
static func _colour_shows(h: CharacterElementHelper, fill: String) -> bool:
	var first := fill == "rgbFill"
	if not (h.haveRGBFill if first else h.haveRGBFill2):
		return false
	if h.codeReads("rgb1" if first else "rgb2"):
		return true
	if not h.inUse() or h.canTintWhole() or h.codeColoursPieces():
		return false
	# her built-in item uses it (the game's items have no second colour in some slots), or a worn mod piece has a part
	# it colours that the mod's code does not colour itself
	return h.beingUsed() and (first or not h.rgbFill2ForMods) or h.modFillLive(fill) \
		or h._modPieces().is_empty() and h.modEntryIndex >= 0 and h.modEntryIndex < h.modEntries.size() \
			and not h.modEntries[h.modEntryIndex].get("moved", false)   # (a moved mod's pieces are in its own slot)


## Whether slot h's colours show in its own row: not when the worn item that uses them is listed under another of
## `slots` (they show there, _guests), unless h's own built-in item is on too.
static func _colours_home(h: CharacterElementHelper, slots: Array) -> bool:
	var home := h.colourHome()
	return home == h or h.beingUsed() or not slots.any(func(s): return s[1].call() == home)


static var _guest_cache: Dictionary = {}


## The colours of other `slots` shown in slot x's row: the worn item listed under x uses them (its pieces are there
## or its code reads them). [[label, helper, fill, alpha], ...], once a frame per slot (not a tick: the open menu
## pauses the game's ticks).
static func _guests(x: CharacterElementHelper, slots: Array) -> Array:
	var c = _guest_cache.get(x)
	if c != null and c[0] == Engine.get_process_frames():
		return c[1]
	var out: Array = []
	for s in slots:
		var y: CharacterElementHelper = s[1].call()
		if y == null or y == x or y.colourHome() != x:
			continue
		for f in [["rgbFill", " colour"], ["rgbFill2", " second colour"]]:
			if _colour_shows(y, f[0]):
				out.append([s[0] + f[1], y, f[0], s[2] or CharacterElementHelper.all_alpha])
	_guest_cache[x] = [Engine.get_process_frames(), out]
	return out


## A costume slot (CharacterElementHelper): the list (built-in items, then clothing mods) and its colours. `slots`
## ([label, helper, alpha] of the page's slots): a worn item's colours from those slots show with it (_guests).
## id: the list row's id (scope character).
static func element(label: String, tip: String, helper: Callable, alpha := false, slots: Array = [], id := "") -> Array:
	var out: Array = []
	out.append(pick(label, tip,
		func():
			var h: CharacterElementHelper = helper.call()
			return h.elementNameList + h.modEntries.map(func(e): return e["title"]),
		func():
			var h: CharacterElementHelper = helper.call()
			return h.elementNameList.size() + h.modEntryIndex if h.modEntryIndex >= 0 else h.selection,
		func(i: int):
			var h: CharacterElementHelper = helper.call()
			var cur: int = h.elementNameList.size() + h.modEntryIndex if h.modEntryIndex >= 0 else h.selection
			h._step(i - cur), _with({"keywords": "clothes costume", "wide": true,
			"list": func(): return _element_list(label, helper)}, {"id": id, "scope": "character"} if id else {})))
	# a worn mod without colourable parts gets the whole-piece tint and opacity instead of the colours
	var whole := func(): return helper.call().canTintWhole()
	var vis1 := func(): return _colour_shows(helper.call(), "rgbFill") and _colours_home(helper.call(), slots)
	var vis2 := func(): return _colour_shows(helper.call(), "rgbFill2") and _colours_home(helper.call(), slots)
	alpha = alpha or CharacterElementHelper.all_alpha
	var colors: Array = [
		colour(label + " colour", "", func(): return helper.call().rgb1, func(c, f): helper.call().setFill(c, f),
			"rgbFill", alpha, {"visible": vis1}),
		colour(label + " second colour", "", func(): return helper.call().rgb2, func(c, f): helper.call().setFill(c, f),
			"rgbFill2", alpha, {"visible": vis2})]
	var guests := func(): return _guests(helper.call(), slots) if not slots.is_empty() else []
	for i in (GUEST_COLOURS if not slots.is_empty() else 0):
		var guest := func(): var gs: Array = guests.call(); return gs[i] if i < gs.size() else null
		colors.append({"type": "color", "label": "", "release": _save_char,
			"label_fn": func(): var gc = guest.call(); return gc[0] if gc != null else "",
			"alpha": func(): var gc = guest.call(); return gc[3] if gc != null else true,
			"visible": func(): return guest.call() != null,
			"get": func():
				var gc = guest.call()
				if gc == null:
					return null
				return gc[1].rgb1 if gc[2] == "rgbFill" else gc[1].rgb2,
			"set": func(c: Dictionary):
				var gc = guest.call()
				if gc != null:
					gc[1].setFill(c, gc[2])})
	out.append({"type": "colors", "label": label + " colours", "tip": "", "keywords": "clothes costume colour", "scope": "character",
		"visible": func(): return vis1.call() or vis2.call() or not guests.call().is_empty(), "colors": colors})
	out.append(_with(hsl(label + " tint", "This mod has no colourable parts: shifts the whole piece's hue, saturation, lightness and contrast.",
		func(): return helper.call().wholeHSL,
		func(c): var h: CharacterElementHelper = helper.call(); h.setWholeTint(c, h.wholeAlpha),
		func(): var h: CharacterElementHelper = helper.call(); h.setWholeTint(CharacterElementHelper.BLANK_HSL, h.wholeAlpha)),
		{"visible": whole, "keywords": "clothes costume colour tint hue", "scope": "character"}))
	out.append({"type": "slider", "label": label + " opacity", "tip": "How visible the whole piece is.",
		"min": 0.0, "max": 1.0, "visible": whole, "keywords": "clothes costume alpha opacity transparent", "scope": "character",
		"get": func(): return helper.call().wholeAlpha,
		"set": func(v: float): var h: CharacterElementHelper = helper.call(); h.setWholeTint(h.wholeHSL, v),
		"release": _save_char,
		"reset": func(): var h: CharacterElementHelper = helper.call(); h.setWholeTint(h.wholeHSL, 1.0); _save_char()})
	return out


# ---------------------------------------------------------------- sections

static func sections() -> Array:
	return [_her(), _clothes(), _him(), _scene(), _positions(), _positions_edit(), _behaviour(), _effects(), _dialogue(),
		_mods(), _characters(), _settings(), _help(), _mod_list_page()]


## The page a picker's list button opens (ModPickList): its built-in items and mods by folder, with a search. Hidden;
## its name and Back page are set when it opens.
static func _mod_list_page() -> Dictionary:
	return {"id": ModPickList.SECTION, "name": "Mods", "hidden": true, "parent": "clothes", "search": false, "groups": [
		{"title": "", "controls": [{"type": "custom", "label": "", "tip": ModPickList.HELP, "build": ModPickList.build}]}]}


## The body positions page (the built-in positions extension fills it; its button shows only while that is on). The
## game runs while it is shown ("live"), so the player sees the positions they pick.
static func _positions() -> Dictionary:
	return {"id": "positions", "name": "Positions", "owner": "positions", "live": true, "groups": []}


## Its editor page (opened from it; the extension fills it).
static func _positions_edit() -> Dictionary:
	return load("res://src/ext/positions/position_editor.gd").section()


static func _her() -> Dictionary:
	var cc := func(): return g.characterControl
	return {"id": "her", "name": "Her", "groups": [
		{"title": "Character", "controls": [
			pick("Character", "Switches to another character: the game's own, then stored ones (C and X also step through them).",
				func(): return MenuCharacters.shown_names(), func(): return MenuCharacters.shown_index(),
				func(i): MenuCharacters.select_shown(i)),
			actions("", "", [["Manage characters…", func(): close_then(CharactersPanel.open_editor),
				"Save her current look as a character; rename, update, delete or reorder stored ones."],
				["Shuffle her look", func(): cc.call().shuffle(), "Random hair, colours and clothes (Shift+/)."]],
				{"keywords": "store save character delete rename edit order"}),
			actions("", "", [["Codes and backups…", func(): SDTMenu.instance.show_section("characters"),
				"Character codes (her look as text) and backups of the stored characters."]],
				{"keywords": "character code backup import export loader"}),
			_with({"type": "text", "label": "Name in dialogue", "placeholder": "the character's own",
				"tip": "The name dialogue lines use for her. Empty: the character's own name.",
				"id": "customName", "scope": "global", "get": func(): return g.customName,
				"set": func(t: String):
					if t != g.customName:
						GameOptions.setCustomName(t)}, {}),
		]},
		{"title": "Face", "controls": [
			pick("Iris", "Iris shape; its colour beside it.", func(): return CharacterControl.irisTypeList,
				func(): return cc.call().currentIris, func(i: int): cc.call().chooseIris(i),
				{"id": "iris", "scope": "character",
				"swatch": colour("Iris colour", "", func(): return cc.call().irisRGB, func(c, f): cc.call().setIrisFill(c, f))}),
			colour("Sclera", "The whites of her eyes.", func(): return cc.call().scleraRGB, func(c, f): cc.call().setSclera(c, f),
				"rgbFill", true, {"scope": "character"}),
			pick("Eyebrows", "Eyebrow shape; its fill and line colours beside it.", func(): return CharacterControl.eyebrowsTypeList,
				func(): return cc.call().currentEyebrows, func(i: int): cc.call().chooseEyebrows(i),
				{"id": "eyebrow", "scope": "character", "swatch": [
					colour("Eyebrow fill", "", func(): return cc.call().eyebrowFillRGB, func(c, f): cc.call().setEyebrowFill(c, f)),
					colour("Eyebrow line", "", func(): return cc.call().eyebrowLineRGB, func(c, f): cc.call().setEyebrowLine(c, f))]}),
			pick("Nose", "", func(): return CharacterControl.noseTypeList, func(): return cc.call().currentNose,
				func(i: int): cc.call().chooseNose(i), {"id": "nose", "scope": "character"}),
			pick("Ears", "", func(): return CharacterControl.earTypeList, func(): return cc.call().currentEar,
				func(i: int): cc.call().chooseEar(i), {"id": "ear", "scope": "character"}),
			_with({"type": "slider", "label": "Freckles", "tip": "How many freckles she has; their colour beside it.",
				"id": "freckleAmount", "scope": "character", "step": 0.01, "get": func(): return g.frecklesAmount / 100.0,
				"set": func(v: float): cc.call().setFreckleAmount(Maths.round(v * 100)), "release": _save_char,
				"reset": func(): cc.call().resetFreckles(),
				"swatch": colour("Freckles colour", "", func(): return cc.call().frecklesRGB, func(c, f): cc.call().setFreckles(c, f))}, {}),
		]},
		{"title": "Makeup", "controls": [
			colour("Eye shadow", "", func(): return cc.call().eyeShadowRGB, func(c, f): cc.call().setEyeShadow(c, f),
				"rgbFill", true, {"scope": "character"}),
			_with({"type": "slider", "label": "Mascara", "tip": "How much mascara she wears (it runs when she cries); its colour beside it.",
				"id": "mascaraAmount", "scope": "character", "step": 0.01, "get": func(): return g.mascaraAmount / 100.0,
				"set": func(v: float): cc.call().setMascaraAmount(Maths.round(v * 100), false), "release": _save_char,
				"reset": func(): cc.call().setMascaraAmount(CharacterControl.DEFAULT_MASCARA),
				"swatch": colour("Mascara colour", "", func(): return cc.call().mascaraRGB, func(c, f): cc.call().setMascara(c, f))}, {}),
			colour("Blush", "", func(): return cc.call().blushRGB, func(c, f): cc.call().setBlush(c, f), "rgbFill", true,
				{"scope": "character"}),
			colour("Lipstick", "", func(): return cc.call().lipstickRGB, func(c, f): cc.call().setLipstick(c, f), "rgbFill", true,
				{"scope": "character"}),
			colour("Nail polish", "", func(): return cc.call().nailPolishRGB, func(c, f): cc.call().setNailPolish(c, f),
				"rgbFill", true, {"scope": "character"}),
		]},
		{"title": "Hair", "controls": [
			pick("Hairstyle", "The game's hairstyles, then hair mods from the Mods folders.",
				func(): return cc.call().hairNames(), func(): return cc.call().hairIndex(), func(i: int): cc.call().chooseHair(i),
				{"id": "hair", "scope": "character", "list": func(): return {"title": "Hairstyle", "parent": "her",
					"builtins": func(): return cc.call().charNames,
					"entries": func(): return g.modCatalog.hair_entries if g.modCatalog else [],
					"index": func(): return cc.call().hairIndex(), "pick": func(i: int): cc.call().chooseHair(i)}}),
			_with(hsl("Hair tint", "Shifts the hair's hue, saturation, lightness and contrast.", func(): return cc.call().hairHSL,
				func(c): cc.call().applyHairHSL(c), func(): cc.call().removeHairHSL()), {"scope": "character"}),
		]},
		{"title": "Body", "controls": [
			pick("Skin", "Skin tone; fine-tune it with the skin tint below.", func(): return CharacterControl.skinNameList,
				func(): return cc.call().currentSkin, func(i: int): cc.call().chooseSkin(i), {"id": "skin", "scope": "character"}),
			_with(hsl("Skin tint", "Shifts her skin's hue, saturation, lightness and contrast.", func(): return cc.call().skinHSL,
				func(c): cc.call().applySkinHSL(c), func(): cc.call().removeSkinHSL()), {"scope": "character"}),
			actions("", "", [["Clear all tints", func(): cc.call().clearTints(), "Removes the hair, skin and his skin tints."]]),
			_with({"type": "slider", "label": "Body size", "tip": "", "id": "bodyScale", "scope": "character", "step": 0.01,
				"get": func(): return g.her.bodySize,
				"set": func(v: float): g.her.setBodyScaleFromSlider(Maths.round(v * 100) / 100.0), "release": _save_char,
				"reset": func(): g.her.setDefaultBodyScale(); _save_char()}, {}),
			_with({"type": "slider", "label": "Breast size", "tip": "", "id": "breasts", "scope": "character",
				"step": 1.0 / 149, "get": func(): return cc.call().breastSize / 149.0,
				"set": func(v: float): cc.call().chooseBreasts(Maths.round(v * 149), false),
				"release": func(): cc.call().saveBreasts(),
				"reset": func(): cc.call().chooseBreasts(cc.call().defaultBreastSize())}, {}),
			{"type": "custom", "label": "Body mods", "wide": true, "keywords": "body mod thighs breasts shape",
				"tip": "Mods that change her body (thicker thighs, other breasts...) from Mods/Clothing. Several can be on.",
				"build": func(): return ModSwitchList.build(ModCatalog.BODY_MODS_LIST, _toggle_body, "None found in Mods/Clothing.",
					ModSwitchList.page.bind("Body mods", ModCatalog.BODY_MODS_LIST, _toggle_body, "her"))},
			_code_mods_row(ModCatalog.CODE_HER_LIST, "her"),
		]},
		{"title": "Penis", "controls": element("Penis", "Gives her a penis (futa) or a strapon.",
				func(): return g.her._penisControl.penisControl, false, [], "herPenis") + [
			# 0..1 of her size range in steps of 0.01 (the classic sliders' steps); the length keeps the width's ratio
			_with({"type": "slider", "label": "Penis length", "tip": "", "id": "herPenisLength", "scope": "character",
				"step": 0.01, "get": func(): return g.her._penisControl.penisLengthSlider,
				"set": func(v: float): g.her._penisControl.setPenisLength(Maths.round(v * 100) / 100.0), "release": _save_char,
				"reset": func(): g.her._penisControl.mbDefaultPenisLengthClicked(),
				"visible": func(): return g.her._penisControl.currentPenisID != 0}, {}),
			_with({"type": "slider", "label": "Penis width", "tip": "", "id": "herPenisWidth", "scope": "character",
				"step": 0.01, "get": func(): return g.her._penisControl.penisWidthSlider,
				"set": func(v: float): g.her._penisControl.setPenisWidth(Maths.round(v * 100) / 100.0), "release": _save_char,
				"reset": func(): g.her._penisControl.mbDefaultPenisWidthClicked(),
				"visible": func(): return g.her._penisControl.currentPenisID != 0}, {}),
		]},
		{"title": "Arms", "controls": [
			pick("Left arm", "Where she keeps her left arm.", func(): return Her.armPositionsFor(true),
				func(): return Her.armPositionsFor(true).find(Her.armPositions[g.her.currentLeftArmPosition]),
				func(i: int): g.her.chooseLeftArmPosition(Her.armPositions.find(Her.armPositionsFor(true)[i])),
				{"id": "herLeftArm", "scope": "character"}),
			pick("Right arm", "Where she keeps her right arm.", func(): return Her.armPositionsFor(false),
				func(): return Her.armPositionsFor(false).find(Her.armPositions[g.her.currentRightArmPosition]),
				func(i: int): g.her.chooseRightArmPosition(Her.armPositions.find(Her.armPositionsFor(false)[i])),
				{"id": "herRightArm", "scope": "character"}),
		]},
		{"title": "Voice", "controls": []},   # (the voices extension's rows)
	]}


static func _toggle_body(on: bool, e: Dictionary) -> void:
	if on:
		g.modCatalog.apply(e)
	else:
		g.modCatalog.remove_entry(e)


## The row of the Loader code mods moved to one of her, his or the scene's lists (ModCatalog.CODE_TARGETS); it shows
## only while that list has mods.
static func _code_mods_row(key: String, back: String) -> Dictionary:
	return {"type": "custom", "label": "Code mods", "wide": true, "keywords": "loader code mod script",
		"tip": "Code mods (Mods > Code mods) moved here with a right-click. They stay on for every character.",
		"visible": func(): return g.modCatalog != null and not g.modCatalog.picker_entries.get(key, []).is_empty(),
		"build": func(): return ModSwitchList.build(key, _toggle_body, "None moved here.",
			ModSwitchList.page.bind("Code mods", key, _toggle_body, back))}


## Leash mods (ModCatalog.is_leash), one at a time; the row shows when the Mods folder has any.
static func _leash() -> Dictionary:
	var dh := func(): return Extensions.get_extension("dynamichair")
	var list := func() -> Array: return dh.call().leashes()
	return pick("Leash", "Leash mods from the Mods folders. It hangs from her collar.",
		func(): return ["None"] + list.call().map(func(e): return _leash_title(e["title"])),
		func(): return 1 + list.call().find(dh.call().worn_leash()),
		func(i: int): dh.call().pick_leash(i),
		{"visible": func(): return not list.call().is_empty(), "scope": "character"})


## A leash's colour is her collar's second colour (rgbElement). The row is for when the collar has no such row itself.
static func _leash_colour() -> Dictionary:
	var h := func() -> CharacterElementHelper: return g.characterControl.collarControl
	return colour("Leash colour", "", func(): return h.call().rgb2, func(c, f): h.call().setFill(c, f), "rgbFill2", true,
		{"scope": "character", "visible": func():
			var on: bool = g.modCatalog != null and g.modCatalog.picker_entries.get(ModCatalog.LEASH_LIST, []).any(
				func(e): return g.modCatalog.is_applied(e))
			return on and not (h.call().haveRGBFill2 and h.call().modEntryIndex >= 0)})


## "SDT-LeashFrontDangleLong" -> "Front Dangle Long"
static func _leash_title(title: String) -> String:
	var words := RegEx.create_from_string("([a-z])([A-Z])")
	return words.sub(title.trim_prefix("SDT-").trim_prefix("Leash"), "$1 $2", true).strip_edges()


static func _clothes() -> Dictionary:
	var cc := func(): return g.characterControl
	# [label, helper, alpha]: a worn item's colours from any of these slots show with it (element, _guests)
	var slots: Array = []
	for e in [["Headwear", "headwearControl", false], ["Eyewear", "eyewearControl", false],
			["Earrings", "earringControl", false], ["Collar", "collarControl", false], ["Gag", "gagControl", false],
			["Top", "topControl", true], ["Bra", "braControl", false], ["Armwear", "armwearControl", false],
			["Cuffs", "cuffsControl", false], ["Bottoms", "bottomsControl", false], ["Panties", "pantiesControl", false],
			["Legwear", "legwearControl", true], ["Second legwear", "legwearBControl", true],
			["Footwear", "footwearControl", false], ["Ankle cuffs", "ankleCuffsControl", false],
			["Tongue", "tonguePiercingControl", false], ["Nipples", "nipplePiercingControl", false],
			["Belly", "bellyPiercingControl", false]]:
		slots.append([e[0], func(): return cc.call().get(e[1]), e[2]])
	var head: Array = []
	for e in [["Headwear", "headwearControl"], ["Eyewear", "eyewearControl"], ["Earrings", "earringControl"],
			["Collar", "collarControl"], ["Gag", "gagControl"]]:
		head.append_array(element(e[0], "", func(): return cc.call().get(e[1]), false, slots, e[1].trim_suffix("Control")))
		if e[0] == "Collar":
			head.append(_leash())
			head.append(_leash_colour())
	var upper: Array = []
	for e in [["Top", "topControl", true], ["Bra", "braControl", false], ["Armwear", "armwearControl", false],
			["Cuffs", "cuffsControl", false]]:
		upper.append_array(element(e[0], "", func(): return cc.call().get(e[1]), e[2], slots, e[1].trim_suffix("Control")))
	var lower: Array = []
	for e in [["Bottoms", "bottomsControl", false], ["Panties", "pantiesControl", false], ["Legwear", "legwearControl", true],
			["Second legwear", "legwearBControl", true], ["Footwear", "footwearControl", false],
			["Ankle cuffs", "ankleCuffsControl", false]]:
		lower.append_array(element(e[0], "", func(): return cc.call().get(e[1]), e[2], slots, e[1].trim_suffix("Control")))
	var pierce: Array = []
	for e in [["Tongue", "tonguePiercingControl"], ["Nipples", "nipplePiercingControl"], ["Belly", "bellyPiercingControl"]]:
		pierce.append_array(element(e[0], "", func(): return cc.call().get(e[1]), false, slots, e[1].trim_suffix("Control")))
	var tan := func(): return g.her.tan
	return {"id": "clothes", "name": "Clothes", "groups": [
		{"title": "Outfit", "controls": [
			actions("", "", [["Load a costume…", func(): MenuCharacters.choose_costume(),
				"Puts on a stored character's clothes; her body stays."]]),
		]},
		{"title": "Head and neck", "controls": head},
		{"title": "Upper body", "controls": upper},
		{"title": "Lower body", "controls": lower},
		{"title": "Body pieces", "controls": [
			{"type": "custom", "label": "Body pieces", "wide": true, "keywords": "moreclothing body armband",
				"tip": "Clothing worn besides the slots above (MoreClothing's body slot): an armband, a harness... Several can be on. A mod goes here when Mods/Clothing/names.txt names it with \"> body\", or when none of its pieces has a slot (a tail on a hair layer).",
				"build": func(): return ModSwitchList.build(ModCatalog.BODY_LIST, _toggle_body, "None (see the tip).",
					ModSwitchList.page.bind("Body pieces", ModCatalog.BODY_LIST, _toggle_body, "clothes"))},
			_body_colours(),
		]},
		{"title": "Piercings", "controls": pierce},
		{"title": "Tan lines", "controls": [
			pick("Tan", "", func(): return tan.call()._tanNameList, func(): return tan.call()._currentTanID,
				func(i: int): tan.call().chooseTan(i), {"id": "herTan", "scope": "character"}),
			_with({"type": "slider", "label": "Tan strength", "tip": "", "id": "herTanAlpha", "scope": "character",
				"step": 0.01, "get": func(): return tan.call()._currentTanAlpha,
				"set": func(v: float): tan.call().setTanAlpha(Maths.round(v * 100) / 100.0), "release": _save_char,
				"reset": func(): tan.call().resetAlpha()}, {}),
		]},
	]}


static func _him() -> Dictionary:
	var him := func(): return g.him
	var penis: Array = element("Penis", "", func(): return g.him.penisControl, false, [], "hisPenis")
	# 0..1 of his size range, in steps of 0.01 (the classic sliders' steps); the length keeps the width's ratio
	penis.append(_with({"type": "slider", "label": "Length", "tip": "", "id": "hisPenisLength", "scope": "character",
		"step": 0.01, "get": func(): return g.him.penisLengthSlider,
		"set": func(v: float): g.him.setPenisLength(Maths.round(v * 100) / 100.0), "release": _save_char,
		"reset": func(): g.him.loadPenisScales(Him.DEFAULT_PENIS_SIZE, g.him.penisWidthScale); _save_char()}, {}))
	penis.append(_with({"type": "slider", "label": "Width", "tip": "", "id": "hisPenisWidth", "scope": "character",
		"step": 0.01, "get": func(): return g.him.penisWidthSlider,
		"set": func(v: float): g.him.setPenisWidth(Maths.round(v * 100) / 100.0), "release": _save_char,
		"reset": func(): g.him.loadPenisScales(g.him.penisLengthScale, g.him.penisLengthScale); _save_char()}, {}))
	penis.append(toggle("Bukkake mode", "The game's hidden mode: out of her mouth his penis aims with the mouse, and a click makes him cum. Not saved: off at the next start.",
		func(): return g.bukkakeMode, func(on: bool): GameOptions.setBukkakeMode(on),
		{"id": "bukkakeMode", "scope": "global", "keywords": "bukkake aim cum facial hidden"}))
	# his clothes (the classic menu's body page): top and bottoms on the male body, footwear on both
	var male := func(): return g.him.currentBodyID == 0
	var clothes: Array = []
	for e in [["Top", "topControl"], ["Bottoms", "bottomsControl"]]:
		for spec in element(e[0], "", func(): return g.him.bodies[0].get(e[1]), false, [], "his" + e[0]):
			var vis = spec.get("visible")
			spec["visible"] = (func(): return male.call() and vis.call()) if vis is Callable else male
			clothes.append(spec)
	clothes.append_array(element("Footwear", "Loafers on his male body, heels on the futa body.",
		func(): return Him.feet_control(g.him.currentBody), false, [], "hisFootwear"))
	return {"id": "him", "name": "Him", "groups": [
		{"title": "Body", "controls": [
			pick("Body", "", func(): return Him.bodyNameList, func(): return him.call().currentBodyID,
				func(i: int): him.call().chooseBody(i), {"id": "hisBody", "scope": "character"}),
			pick("Skin", "", func(): return him.call().currentBody.skinNameList,
				func(): return him.call().currentBody.currentSkinID, func(i: int): him.call().currentBody.chooseSkin(i),
				{"id": "hisSkin", "scope": "character"}),
			_with({"type": "slider", "label": "Breasts", "tip": "His breast size on the futa body.", "id": "hisBreasts",
				"scope": "character", "step": 1.0 / 149, "get": func(): return him.call().bodies[1].breastSize / 149.0,
				"set": func(v: float): him.call().bodies[1].chooseBreasts(Maths.round(v * 149)), "release": _save_char,
				"reset": func(): him.call().bodies[1].chooseBreasts(HimFemaleBody.DEFAULT_BREAST_SIZE); _save_char(),
				"visible": func(): return him.call().currentBody is HimFemaleBody}, {}),
			_with(hsl("Skin tint", "Shifts his skin's hue, saturation, lightness and contrast.",
				func(): return g.characterControl.hisSkinHSL, func(c): g.characterControl.applyHisSkinHSL(c),
				func(): g.characterControl.removeHisSkinHSL()), {"scope": "character"}),
			toggle("Show his body", "Off: only his penis shows.", func(): return not g.him.bodyHidden,
				func(on: bool): g.him.setBodyHidden(not on)),
			_code_mods_row(ModCatalog.CODE_HIM_LIST, "him"),
		]},
		{"title": "Clothes", "controls": clothes},
		{"title": "Arms", "controls": [
			pick("Right arm", "Holding: his hand is on her head. Free: he lets go.", func(): return Him.armPositions,
				func(): return him.call().currentArmPosition, func(i: int): him.call().chooseArm(i),
				{"id": "himArmPos", "scope": "global"}),
			pick("Left arm", "Holding Leash: he holds the end of her leash (Clothes > Head and neck).", func(): return Him.leftArmPositions,
				func(): return him.call().currentLeftArmPosition,
				func(i: int):
					him.call().chooseLeftArm(i)
					Extensions.get_extension("dynamichair").left_arm_changed(), {"id": "himLeftArmPos", "scope": "global"}),
		]},
		{"title": "Penis", "controls": penis},
		{"title": "Balls", "controls": [
			pick("Balls", "", func(): return him.call().ballsNameArray, func(): return him.call().currentBalls,
				func(i: int): him.call().chooseBalls(i), {"id": "balls", "scope": "character"}),
			_with({"type": "slider", "label": "Size", "tip": "", "id": "ballSize", "scope": "character", "step": 0.01,
				"get": func(): return g.him.ballSizeSlider,
				"set": func(v: float): g.him.setBallSize(Maths.round(v * 100) / 100.0), "release": _save_char,
				"reset": func(): g.him.setBallScale(Him.DEFAULT_BALL_SIZE); _save_char()}, {}),
		]},
		{"title": "Cum", "controls": []},   # (extensions' rows: spurts, colour)
	]}


static func _scene() -> Dictionary:
	return {"id": "scene", "name": "Scene", "groups": [
		{"title": "Background", "controls": [
			pick("Background", "The game's backgrounds, then background mods and images from Mods/Backgrounds (B toggles the background).",
				func(): return g.characterControl.backgroundNames(), func(): return g.characterControl.backgroundIndex(),
				func(i: int): g.characterControl.pickBackground(i), {"id": "background", "scope": "character"}),
			_code_mods_row(ModCatalog.CODE_SCENE_LIST, "scene"),
		]},
		{"title": "Camera", "controls": [
			_with({"type": "slider", "label": "Zoom", "tip": "", "id": "sceneZoom", "scope": "global", "step": 0.01,
				"get": func(): return g.sceneZoom, "set": func(v: float): GameOptions.setZoom(v, false),
				"release": func(): GameOptions.setZoom(g.sceneZoom), "reset": GameOptions.resetZoom}, {}),
			option("Mirror the scene", "Flips the scene left to right.", "mirrored"),
		]},
		{"title": "Overlays", "controls": []},   # (extensions' rows: overlay mods)
		{"title": "Play", "controls": [
			toggle("Auto mode", "He moves by himself (A).", func(): return g.autoModeOn,
				func(on: bool): GameOptions.setAutoMode(on), {"id": "autoModeOn", "scope": "global"}),
			pick("Auto mode style", "How auto mode moves: Normal, Soft, Hard, or Self (she moves).",
				func(): return AutomaticControl.autoModeNameList, func(): return g.autoMode,
				func(i: int): GameOptions.setAutoStyle(i), {"id": "autoMode", "scope": "global"}),
			choice("Mouse control", "The game's two control styles.", ["Style 1", "Style 2"],
				func(): return "Style 1" if g.animationControl.currentAnimationID == 1 else "Style 2",
				func(v: String): GameOptions.setControlStyle(1 if v == "Style 1" else 2),
				{"id": "controlStyle", "scope": "global", "visible": func(): return not Extensions.is_on("positions")}),
			option("Invert controls", "", "invertControls"),
			actions("", "Every key the game and the extensions use (also in Settings › Hotkeys).",
				[["Edit hotkeys…", func(): close_then(HotkeyPanel.open_editor), "The hotkey editor: every action and its key."]],
				{"keywords": "hotkey hotkeys key keys shortcut keyboard bind rebind"}),
		]},
	]}


## Behaviour: how she reacts, by situation. Groups without rows of their own are there for the extensions' rows, in
## this order (a group no extension fills is not shown).
static func _behaviour() -> Dictionary:
	# its cards fold (all open at first: MenuFold) and reset as a whole; "default": the game's starting values of its
	# checkboxes (g.gd), for that reset
	return {"id": "behaviour", "name": "Behaviour", "fold": {}, "groups": [
		{"title": "Mood", "controls": [
			_with({"type": "chips", "label": "", "tip": "How she reacts: her face, eyes, breathing and dialogue. Normal, Happy, Angry and Ahegao are the game's own moods; the outlined ones come from extensions.",
				"options": func(): return Moods.selectable(), "get": func(): return Moods.current(),
				"marked": func(m): return not m in Moods.VANILLA,
				"id": "mood", "scope": "character",
				"set": func(m: String):
					g.her.setMood(m)
					_save_char(), "keywords": "mood emotion"}, {}),
		]},
		{"title": "Resistance", "controls": [
			# 0..100 in whole steps (the classic sliders' steps)
			_with({"type": "slider", "label": "Resistance", "tip": "How much she resists at first; it wears off while you play.",
				"id": "introResistance", "scope": "global", "step": 0.01, "get": func(): return g.introResistance / 100.0,
				"set": func(v: float): GameOptions.setIntroResistance(Maths.round(v * 100), false),
				"release": GameOptions.saveIntroResistance, "reset": GameOptions.resetIntroResistance}, {}),
			_with({"type": "slider", "label": "Throat resistance", "tip": "How hard it is to go deep.",
				"id": "throatResistance", "scope": "character", "step": 0.01, "get": func(): return g.throatResistance / 100.0,
				"set": func(v: float): g.her.setThroatResistance(Maths.round(v * 100)), "release": _save_char,
				"reset": func(): g.her.setThroatResistance(g.defaultThroatResistance); _save_char()}, {}),
			toggle("Reset resistance for each character", "", func(): return g.resetIntroOnNewChar,
				func(on: bool): GameOptions.setResetIntroOnNewChar(on), {"id": "resetIntroOnNewChar", "scope": "global"}),
		]},
		{"title": "Mouth", "controls": [
			option("Tongue", "She sticks her tongue out at times.", "tongue", {"default": true}),
		]},
		{"title": "Throat", "controls": [
			option("Gagging", "", "gagging", {"default": true}),
			# 0..1 = the classic slider's handle: 0..1.5 in steps of 0.01. Per character while throatcumbulge is on (its
			# code field throatvanillabulge keeps it)
			_with({"type": "slider", "label": "Throat bulge", "tip": "How much her throat bulges.", "id": "throatBulgeAmount",
				"scope": func(): return "character" if _bulge_per_char() else "global",
				"step": 1.0 / 150, "get": func(): return g.throatBulgeAmount / 1.5,
				"set": func(v: float): GameOptions.setThroatBulge(Maths.round(v * 150) / 100.0, false),
				"release": _save_bulge, "reset": func(): GameOptions.setThroatBulge(1.0, false); _save_bulge()}, {}),
		]},
		{"title": "Deep throat and hilt", "controls": []},
		{"title": "Swallowing", "controls": []},
		{"title": "Breath and passing out", "controls": [
			option("Breathing", "", "breathing", {"default": true}),
			option("Coughing", "", "coughing", {"default": true}),
		]},
		{"title": "Exhaustion", "controls": []},
		{"title": "Speech", "controls": []},
		{"title": "Spanking", "controls": []},
	]}


static func _effects() -> Dictionary:
	return {"id": "effects", "name": "Effects", "groups": [
		{"title": "Fluids", "controls": [
			option("Spit", "", "spit"),
			option("Tears", "", "tears"),
			option("Sweat", "", "sweat"),
			option("Nostril spray", "", "nostrilSpray"),
		]},
		{"title": "Makeup wear", "controls": [
			option("Running mascara", "Her mascara runs with her tears (needs Tears).", "mascara", {"enabled": func(): return g.tears}),
			option("Smudging", "Lipstick and mascara smudge on contact.", "smudging"),
			toggle("Lipstick smearing", "Her lipstick smears onto him.", func(): return g.smearLipstick,
				func(on: bool): g.characterControl.setLipstickSmearing(on), {"id": "smearLipstick", "scope": "character"}),
		]},
		{"title": "X-ray", "controls": []},
		{"title": "Counters", "controls": []},
		{"title": "Clean up", "controls": [
			actions("", "", [["Clear all", func(): GameOptions.clearAll()], ["Cum", func(): GameOptions.clearCum()],
				["Spit", func(): g.strandControl.clearSpitStrands()], ["Lipstick", func(): g.him.clearLipstick()],
				["Mascara", func(): g.her.clearMascara()]], {"keywords": "clear clean wipe"}),
		]},
	]}


static func _dialogue() -> Dictionary:
	return {"id": "dialogue", "name": "Dialogue", "groups": [
		{"title": "Dialogue", "controls": [
			option("Show dialogue", "", "dialogue"),
			pick("Dialogue", "Default, a dialogue file from Mods/Dialogue, or a dialogue mod (.swf) from the Mods folders, some with recorded lines (voiced). Loading one replaces the current dialogue.",
				func(): return Dialogue.fileNames(), func(): return g.dialogueControl.fileChoice(),
				func(i: int): g.dialogueControl.chooseFile(i), {"id": "dialogueFile", "scope": "character"}),
			actions("", "", [["Load…", func(): g.dialogueControl.browseFile(), "Loads a dialogue file from anywhere."],
				["Save…", func(): g.dialogueControl.saveFile()], ["Edit…", func(): close_then(DialogueEditorPanel.open_editor), "The dialogue editor: line types, lines, actions."],
				["Default", func(): g.dialogueControl.useDefault(), "Back to the game's own dialogue."]]),
		]},
		{"title": "Look", "controls": []},   # (extensions' rows: subtitles, dialogue box mods)
	]}


## Runs fn after closing the menu (for screens that open over the game, like the dialogue editor).
static func close_then(fn: Callable) -> void:
	if SDTMenu.instance != null:
		SDTMenu.instance.close_menu()
	fn.call()


static func _mods() -> Dictionary:
	return {"id": "mods", "name": "Mods", "groups": [
		{"title": "Load", "controls": [
			actions("", "Loads a file once. To load it every time, put it in the matching Mods folder.", [
				["Mod…", func(): g.customElementLoader.browseModClicked()],
				["Hair…", func(): g.customElementLoader.browseCustomHairClicked()],
				["Background…", func(): g.customElementLoader.browseCustomBackgroundClicked()]], {"keywords": "import swf"}),
			actions("", "", [["Character codes and backups…", func(): SDTMenu.instance.show_section("characters"),
				"Character codes (her look as text), backups of the stored characters, the Loader's characters."]],
				{"keywords": "character code backup import loader"}),
		]},
		{"title": "Code mods", "controls": [
			{"type": "custom", "label": "", "wide": true, "keywords": "loader code mod script penis",
				"tip": "Mods made for the Loader that work by code (other art for his penis...), from the Mods folders. "
					+ "They stay on for every character. One that needs a part of the Loader the game does not have does nothing. "
					+ "Right-click one to move it to Her, Him or Scene.",
				"build": func(): return ModSwitchList.build(ModCatalog.CODE_LIST, _toggle_body, "None in the Mods folders.",
					ModSwitchList.page.bind("Code mods", ModCatalog.CODE_LIST, _toggle_body, "mods"))},
		]},
		{"title": "New characters and codes", "controls": [
			{"type": "custom", "label": "", "tip": MenuOptOuts.HELP, "build": MenuOptOuts.build, "specs": MenuOptOuts.specs,
				"keywords": "new characters character code save start default opt"},
		]},
		{"title": "Extensions", "controls": [
			{"type": "custom", "label": "", "build": MenuExtensions.build_list},
		]},
	]}


## Character codes and backups (opened from Her › Character and Mods › Load).
static func _characters() -> Dictionary:
	return {"id": "characters", "name": "Codes and backups", "hidden": true, "parent": "her", "groups": [
		{"title": "Character code", "controls": [
			_with({"type": "text", "label": "Code", "placeholder": "paste a character code",
				"tip": "Her whole look and settings as text: paste one and press Load, or Generate one from her current look.",
				"get": func(): return CharacterCode.codeText, "set": func(t: String): CharacterCode.codeText = t,
				"wide": true, "live": true}, {}),   # live: Load / Copy read it without the field losing focus first
			actions("", "", [["Load", func(): CharacterCode.applyText()], ["Generate", func(): CharacterCode.generateText()],
				["Copy", func(): DisplayServer.clipboard_set(CharacterCode.codeText), "Copies the code."]]),
		]},
		{"title": "Character list", "controls": [
			actions("", "", [["Save backup…", func(): CharacterBackups.saveFile(), "All stored characters in one file (CustomChars.sdt)."],
				["Load backup…", func(): CharacterBackups.browseFile(), "Characters from a backup file, or from a Flash save (ChoIrrumatio.sol)."]],
				{"keywords": "characters backup import export sol"}),
			actions("", "", [["Import from the Loader…", func(): LoaderImport.choose(),
				"Pick the Loader's folder: its stored characters come in with the clothing and hair mods they wear (copied into Mods/, never over your files)."]],
				{"keywords": "loader import characters mods moreclothing"}),
			toggle("Replace the list when loading", "Off: loaded characters are added to the list.",
				func(): return g.overwriteCharList, func(on: bool): GameOptions.setOverwriteCharList(on),
				{"id": "overwriteCharList", "scope": "global"}),
		]},
	]}


static func _settings() -> Dictionary:
	return {"id": "settings", "name": "Settings", "groups": [
		{"title": "Window", "controls": [
			choice("Window size", "Size of the game window (shrunk to fit a smaller screen). The game fills its height; the room beside it holds the menu.",
				PortSettings.WINDOW_SIZES, func(): return PortSettings.window_size(), func(v: String): PortSettings.set_window_size(v),
				{"dropdown": true}),
			toggle("Fullscreen", "Fill the whole screen. Off: back to the window size above.",
				func(): return PortSettings.fullscreen(), func(on: bool): PortSettings.set_fullscreen(on)),
			toggle("Blurred sides", "Beside the game: a blurred copy of the background. Off: black.",
				func(): return PortSettings.blurred_sides(), func(on: bool): PortSettings.set_value("window", "blurred_sides", on)),
		]},
		{"title": "Menu", "controls": [
			choice("Menu side", "Which side of the screen the menu opens on. The developer panel (Developer mode) opens on the other side.", ["Right", "Left"],
				func(): return PortSettings.get_value("menu", "side", "Right"),
				func(v: String):
					PortSettings.set_value("menu", "side", v)
					SDTMenu.instance.side_setting_changed()),
			toggle("Pause while the menu is open", "Off: the scene keeps playing while you change things.",
				func(): return SDTMenu.pause_on_open(),
				func(on: bool):
					PortSettings.set_value("menu", "pause", on)
					SDTMenu.instance.pause_setting_changed()),
			toggle("Open at the screen edge", "During play the menu opens when the mouse stays at its edge of the screen for a moment, and closes when the mouse leaves it (as the original game's menu did). Not while his penis is out.",
				func(): return g.hoverOptions, func(on: bool): GameOptions.setHoverOptions(on),
				{"id": "hoverOptions", "scope": "global", "keywords": "hover open edge mouse"}),
			toggle("Developer mode", "A second panel with tools for testing and debugging, on the side opposite the menu. Its DEBUG tab shows when the mouse comes close to that edge.",
				SDTMenu.dev_mode_enabled, SDTMenu.set_dev_mode, {"keywords": "debug developer tools"}),
		]},
		{"title": "Graphics", "controls": [
			# (the classic menu's Quality is not here: it set Flash's vector quality, which the port does not use)
			choice("FPS limit", "Frame rate limit. Off: as many frames as the computer can draw. Monitor: your screen's refresh rate. A limit keeps the graphics card from drawing frames the screen cannot show.",
				PortSettings.FPS_LIMITS, func(): return PortSettings.fps_limit(), func(v: String): PortSettings.set_fps_limit(v)),
			choice("MSAA", "Edge smoothing of strands, drawn shapes and the edges of turned body parts. Off is fastest on weak graphics cards.",
				PortSettings.MSAA_LEVELS.keys(), func(): return PortSettings.msaa(), func(v: String): PortSettings.set_msaa(v),
				{"visible": PortSettings.msaa_supported}),
			choice("Render scale", "Draws the game at a lower resolution and stretches it to the window: faster on weak graphics cards, a little softer. The menu stays sharp. 100 %: full resolution.",
				PortSettings.RENDER_SCALES, func(): return PortSettings.render_scale(), func(v: String): PortSettings.set_render_scale(v)),
			choice("Renderer", "Takes effect at the next start. Standard: Vulkan. OpenGL: for graphics drivers where the game closes at start or draws wrong. OpenGL has no edge smoothing: the MSAA setting is hidden there. When the standard renderer fails at start, the game switches to OpenGL by itself. In use now: %s." % PortSettings.renderer_now(),
				PortSettings.RENDERERS, func(): return PortSettings.renderer(), func(v: String): PortSettings.set_renderer(v),
				{"keywords": "vulkan opengl direct3d d3d12 driver crash"}),
			option("Strand shading", "", "strandShaders"),
			option("Show the mouse pointer", "", "showMouse"),
			option("Double-size screenshots", "Screenshots (/) at twice the size.", "doubleSizeScreenshot"),
		]},
		{"title": "Sound", "controls": [
			_with({"type": "slider", "label": "Volume", "tip": "", "id": "volume", "scope": "global",
				"get": func(): return 0.0 if g.mute else g.soundControl.globalVol,
				"set": func(v: float): GameOptions.setVolume(v, false),
				"release": func(): GameOptions.setVolume(g.soundControl.globalVol),
				"reset": func(): GameOptions.setVolume(1.0)}, {}),
			option("Intro sound", "", "introSound"),
		]},
	] + hotkey_groups()}


## Settings › Hotkeys: opens the hotkey editor (HotkeyPanel).
static func hotkey_groups() -> Array:
	return [{"title": "Hotkeys", "controls": [
		actions("", "Every key the game and the extensions use. Change any of them, with Shift, Ctrl or Alt if you like.",
			[["Edit hotkeys…", func(): close_then(HotkeyPanel.open_editor), "The hotkey editor: every action and its key."]],
			{"keywords": "hotkey hotkeys key keys shortcut keyboard bind rebind"}),
	]}]


static func _help() -> Dictionary:
	return {"id": "help", "name": "Help", "groups": [
		{"title": "Extensions", "controls": [
			note("Options with an orange dot or tag come from an extension. Switch extensions on or off in Mods › Extensions; Vanilla mode switches all of them off."),
		]},
		{"title": "Credits", "controls": [
			note("Original game: Konashion"),
			note("Mods: Colin, DrZombi, Modguy, Pim_gd, Rod, roztoow, sby, SClover13, stuntcock, WeeWillie"),
		]},
	]}


# ---------------------------------------------------------------- extension settings pages

## Pages generated from extensions' settings (one per extension with settings), for search.
static func extension_pages() -> Array:
	var out: Array = []
	for ext in Extensions.all:
		if ext.enabled and not page_settings(ext).is_empty():
			out.append(extension_page(ext.id))
	return out


static func extension_page(ext_id: String) -> Dictionary:
	var ext: SDTExtension = Extensions.by_id.get(ext_id)
	if ext == null:
		return {}
	var groups: Array = []   # a setting's "group" (default "Settings"), in order of first use
	for s in page_settings(ext):
		var title: String = s.get("group", "Settings")
		var grp = null
		for gr in groups:
			if gr["title"] == title:
				grp = gr
		if grp == null:
			grp = {"title": title, "controls": []}
			groups.append(grp)
		grp["controls"].append(setting_control(ext, s["key"]))
	return {"id": "ext:" + ext_id, "name": ext.title if ext.title != "" else ext.id, "hidden": true, "parent": "mods",
		"groups": groups}


## An extension's settings on its own page: not the new-character / character-code switches (MenuOptOuts).
static func page_settings(ext: SDTExtension) -> Array:
	if not ext.settings_shown():
		return []
	return ext.settings().filter(func(s): return not MenuOptOuts.is_opt_out(s))


static func color_dict(c: Color) -> Dictionary:
	return {"r": c.r8, "g": c.g8, "b": c.b8, "a": 1.0}


## The control for one extension setting (from its declaration: type of the default, min / max, options).
static func setting_control(ext: SDTExtension, key: String, extra := {}) -> Dictionary:
	var info: Dictionary = {}
	for s in ext.settings():
		if s["key"] == key:
			info = s
	var label: String = info.get("label", key)
	var tip: String = info.get("desc", "")
	var get_fn := func(): return ext.get_setting(key)
	var spec: Dictionary
	var d = info.get("default")
	if d is int and info.has("names"):   # an int setting shown by name
		var names: Array = info["names"]
		spec = choice(label, tip, names, func(): return str(names[clampi(int(ext.get_setting(key)), 0, names.size() - 1)]),
			func(v: String): ext.set_setting(key, maxi(0, names.find(v))))
	elif info.has("options"):
		spec = choice(label, tip, info["options"].map(func(o): return str(o)), func(): return str(ext.get_setting(key)),
			func(v: String): ext.set_setting(key, v))
	elif d is bool:
		spec = toggle(label, tip, get_fn, func(on: bool): ext.set_setting(key, on))
	elif d is Color:
		spec = {"type": "color", "label": label, "tip": tip, "alpha": false,
			"get": func(): return color_dict(ext.get_setting(key)),
			"set": func(c: Dictionary): ext.set_setting(key, Color8(c["r"], c["g"], c["b"]))}
	elif (d is int or d is float) and info.has("min") and info.has("max"):
		spec = {"type": "slider", "label": label, "tip": tip, "min": float(info["min"]), "max": float(info["max"]),
			"step": 1.0 if d is int else float(info.get("step", 0.0)), "get": func(): return float(ext.get_setting(key)),
			"set": func(v: float): ext.set_setting(key, v), "reset": func(): ext.set_setting(key, d),
			"format": func(v): return str(int(v)) if d is int else str(snappedf(v, 0.01))}
	else:
		spec = {"type": "text", "label": label, "tip": tip, "get": func(): return str(ext.get_setting(key)),
			"set": func(t: String): ext.set_setting(key, t)}
	spec["restore"] = func(): ext.set_setting(key, d)   # back to the extension's default (a card's reset, MenuFold)
	if info.has("level"):   # "detail": under the card's Fine-tune fold
		spec["level"] = info["level"]
	return _with(spec, extra)
