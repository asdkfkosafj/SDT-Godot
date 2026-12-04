class_name CharacterElementHelper
extends RefCounted
## Port of obj.CharacterElementHelper: one selectable costume / body element (name list, frame selection on its
## components, one or two RGB fills, save-data strings). The new menu (MenuSchema.element) shows its list and colours.

var elementNameList: Array
var findFunction: Callable
var selectFunction: Callable
var fillFunction: Callable
var selection: int = 0
var nameDictionary: Dictionary = {}
var defaultRGB: Dictionary = {}
var defaultRGB2: Dictionary = {}
## Port: the slot is a picker in the menu (usePicker): stepping to a built-in item forgets the worn mod
## (updateMenuList without a name).
var haveMenuList := false
## No-op until the slot is a picker (the original would throw).
var updateMenuList: Callable = func(_n: String = "") -> void: pass
## The slot has a colour (rgbFill) / a second colour (rgbFill2): useColours.
var haveRGBFill := false
var haveRGBFill2 := false
var rgb1 = {"r": 0, "g": 0, "b": 0, "a": 1}
var rgb2 = {"r": 0, "g": 0, "b": 0, "a": 1}
## Port: every colour picker shows its alpha (the allalphasliders extension sets this).
static var all_alpha := false
## Port: the second colour is for mods only (the game's items have no rgbFill2 parts): the new menu shows it only
## while a mod is worn in this slot.
var rgbFill2ForMods := false
## Port: the items' own colours are ignored, the picked ones stay (the removedefaultrgb extension sets this).
var ignoreDefaultRGB := false
var components: Array = []
var associatedModType := ""
var listeners: Array = []
## Port extension: mod items from the Mods folders offered after the built-in options (see ModCatalog), and the
## one currently applied through this picker (-1: a built-in option is selected).
var modEntries: Array = []
var modEntryIndex := -1
## Port: a worn mod without rgbFill parts (the colours do nothing on it) gets a tint of the whole piece instead: hue,
## saturation, lightness and contrast like the hair tint, and an opacity. Saved in the code field "wholeTint"; a
## new item in the slot starts untinted.
const BLANK_HSL := {"h": 0, "s": 1, "l": 1, "c": 1}
var wholeHSL := BLANK_HSL.duplicate()
var wholeAlpha := 1.0
var _tinted: Array = []
var _tintableFor: Array = []
var _tintable := false   # the worn pieces have no colour parts (canTintWhole)


func _init(names: Array, selecter: Callable = Callable(), filler: Callable = Callable(), finder: Callable = Callable()) -> void:
	elementNameList = names
	selectFunction = selecter
	fillFunction = filler
	for n in elementNameList:
		nameDictionary[n] = true
	if finder.is_valid():
		findFunction = finder
	else:
		findFunction = func(n: String) -> void: CharacterControl.findName(n, elementNameList, select)
	selection = 0


func registerComponents(newComponents: Array, modType: String = "", addClickListener: bool = true) -> void:
	components = newComponents.duplicate()
	associatedModType = modType
	if addClickListener:
		for item in newComponents:
			item.addEventListener(FlashEvent.CLICK, componentClicked)
			item.mouseChildren = false
	if not selectFunction.is_valid():
		selectFunction = func(_i: int) -> void:
			for c in components:
				tryToSetFrameLabel(c, selectedName)
	if not fillFunction.is_valid():
		fillFunction = defaultFillFunction


func hideAll() -> void:
	for c in components:
		c.visible = false


func showAll() -> void:
	for c in components:
		c.visible = true


func defaultFillFunction(c, fillName: String = "rgbFill") -> void:
	var ct := FlashColorTransform.new(1, 1, 1, c.a, c.r, c.g, c.b)
	for comp in components:
		tryToSetFill(comp, fillName, ct)


func shuffle(c1: AlphaRGBObject, c2: AlphaRGBObject, noneChance: float = -1.0) -> void:
	var i := int(floor(randf() * (elementNameList.size() - 1))) + 1
	if noneChance != -1 and randf() < noneChance:
		i = 0
	select(i)
	if haveRGBFill:
		setFill(c1, "rgbFill")
	if haveRGBFill2:
		setFill(c2, "rgbFill2")


func componentClicked(_e = null) -> void:
	if g.shiftDown:
		findName("None")
		if associatedModType:
			g.customElementLoader.clearModTypes([associatedModType])
		updateMenuList.call()
		g.saveData.saveCharData()


func prepForMod(title: String, overwrite: bool = false) -> void:
	if overwrite:
		findName("None")
		if associatedModType:
			g.customElementLoader.clearModTypes([associatedModType])
	updateMenuList.call(title)


static func tryToSetFrameLabel(mc, label: String) -> void:
	if mc:
		for fl in mc.currentLabels:
			if fl["name"] == label:
				mc.gotoAndStop(label)
				return
		mc.gotoAndStop("None")


static func tryToSetFill(mc, fillName: String, ct: FlashColorTransform) -> void:
	if mc:
		tryToSetFillChildren(mc, fillName, ct)


static func tryToSetFillChildren(mc, fillName: String, ct: FlashColorTransform) -> void:
	for i in mc.numChildren:
		var c = mc.getChildAt(i)
		if c.flash_name == fillName:
			c.colorTransform = ct
		if c is FlashSprite:
			tryToSetFillChildren(c, fillName, ct)


func registerListener(fn: Callable) -> void:
	listeners.append(fn)


func setStartRGB(c) -> void:
	rgb1 = c


func setDefaultRGB(n: String, c1 = null, c2 = null) -> void:
	if nameDictionary.get(n):
		defaultRGB[g.dataName(n)] = c1
		defaultRGB2[g.dataName(n)] = c2


func updateList() -> void:
	if haveMenuList:
		updateMenuList.call()


func beingUsed() -> bool:
	return selectedName != "None"


## Port: a built-in item or a clothing mod is worn (a mod sets the built-in item to "None"), also one put on outside
## the picker (its pieces are in this slot).
func inUse() -> bool:
	return beingUsed() or modEntryIndex >= 0 or not _modPieces().is_empty()


## Port (the Loader mod nooptionalcharcodes, built in): written even when the slot is empty (the game left these
## fields out then), so loading the code onto another character empties the slot instead of keeping hers.
func getOptionalDataString(key: String) -> String:
	return ";" + key + ":" + getDataString()


static func _rgbString(c) -> String:
	return ",%s,%s,%s,%s" % [c.r, c.g, c.b, g.sigRound(3, c.a)]


func getDataString() -> String:
	return g.dataName(elementNameList[selection]) + (_rgbString(rgb1) if haveRGBFill else "") + (_rgbString(rgb2) if haveRGBFill2 else "")


func loadDataString(s: String) -> void:
	clearWholeTint()
	var vals := s.split(",")
	findFunction.call(String(vals[0]))
	# port: a name that is not one of this slot's (a Loader character's MoreClothing item) is the installed mod of
	# that name (ModCatalog.find_named), if there is one
	if g.modCatalog != null:
		if elementNameList.any(func(n): return g.dataName(n) == g.dataName(vals[0])):
			g.modCatalog.forget_named(self)
		else:
			g.modCatalog.find_named(self, vals[0], func(e): _wearModEntry(e, vals))
	_readFills(vals)


func _readFills(vals: PackedStringArray) -> void:
	if vals.size() == 5:
		readRGB(Array(vals.slice(1, 5)), "rgbFill")
		if haveRGBFill2 and getDefaultRGB2():
			setFill(getDefaultRGB2(), "rgbFill2")
	elif vals.size() == 9:
		readRGB(Array(vals.slice(1, 5)), "rgbFill")
		readRGB(Array(vals.slice(5)), "rgbFill2")


func getDefaultRGB():
	if ignoreDefaultRGB:
		return null
	return defaultRGB.get(g.dataName(elementNameList[selection]))


func getDefaultRGB2():
	if ignoreDefaultRGB:
		return null
	return defaultRGB2.get(g.dataName(elementNameList[selection]))


func readRGB(vals: Array, fillName: String) -> void:
	# AS3 Number(): "" is 0, spaces and hex are accepted; anything else (or a missing value) is NaN = rejected
	var v: Array = []
	for i in 4:
		var x := AS3.Number(vals[i]) if i < vals.size() and vals[i] != null else NAN
		if is_nan(x):
			return
		v.append(x)
	var r := Maths.round(maxf(0.0, minf(255.0, v[0])))
	var gg := Maths.round(maxf(0.0, minf(255.0, v[1])))
	var b := Maths.round(maxf(0.0, minf(255.0, v[2])))
	var a := maxf(0.0, minf(1.0, v[3]))
	setFill({"r": int(r), "g": int(gg), "b": int(b), "a": a}, fillName)


## Port: makes the slot a picker of the menu (the classic menu's arrow list did this).
func usePicker() -> void:
	haveMenuList = true
	updateMenuList = func(n: String = "") -> void:
		if not n:
			modEntryIndex = -1


## Port: the slot has a colour, and a second colour if `second` (the classic menu's colour buttons did this).
func useColours(second := false) -> void:
	haveRGBFill = true
	if second:
		haveRGBFill2 = true


## Kept for plugins: usePicker (the classic widget is gone).
func registerMenuList(_ml = null) -> void:
	usePicker()


## Shows 'n' in a picker's label, shrunk to fit.
static func setPickerLabel(ml, n: String) -> void:
	var label = ml.itemLabel
	label.text = n
	label.scaleX = 1
	label.scaleY = 1
	label.y = -7
	if label.textWidth > 82:
		label.scaleX = 82.0 / label.textWidth
		label.scaleY = label.scaleX
		label.y = 2 - label.textHeight * 0.5
	label.x = 19 - label.width * 0.5


func _step(d: int) -> void:
	var n := elementNameList.size()
	var cur := n + modEntryIndex if modEntryIndex >= 0 else selection
	var i := maxi(0, mini(n + modEntries.size() - 1, cur + d))
	if i == cur and i >= n:
		return
	clearWholeTint()
	var worn := _wornModEntry()
	if associatedModType:
		g.customElementLoader.clearModTypes([associatedModType])
	if not worn.is_empty():
		g.modCatalog.remove(worn)
	modEntryIndex = -1
	if i < n:
		select(i)
		updateMenuList.call()
	else:
		findName("None")
		g.modCatalog.apply(modEntries[i - n])
		modEntryIndex = i - n
		updateMenuList.call(modEntries[i - n]["title"])
	g.modCatalog.check_worn()   # a mod moved to another slot may have come off with this one's type
	g.saveData.saveCharData()


## Port: the catalog entry of the mod worn in this slot, also when the slot does not know it (modEntryIndex -1: put
## on by a saved character or from another list), so that its other items (a dress's skirt and legs) come off with it.
func _wornModEntry() -> Dictionary:
	if modEntryIndex >= 0 and modEntryIndex < modEntries.size():
		return modEntries[modEntryIndex]
	var cel = g.customElementLoader
	if cel == null or g.modCatalog == null:
		return {}
	var mine := _modPieces()
	if mine.is_empty():
		return {}
	for pkg in cel.loadedModPackages:
		for lm in pkg.modElements:
			if lm.active and mine.has(lm.modElement):
				var e: Dictionary = g.modCatalog.entry_of(pkg)
				if e.get("helper") == self:   # (a bikini's bottoms worn here from the Bra list: its top stays)
					return e
	return {}


## Port: puts on a catalog entry as this slot's choice (as stepping to it does), with the code's colours.
func _wearModEntry(e: Dictionary, vals: PackedStringArray) -> void:
	findName("None")
	if not g.modCatalog.is_applied(e):
		g.modCatalog.apply(e)
	modEntryIndex = modEntries.find(e)
	updateMenuList.call(e["title"])
	_readFills(vals)


## Kept for plugins: useColours (the classic button is gone).
func registerRGBButton(_button = null, _swatch: Array = [], _xPos: float = 0, _showAlpha: bool = true) -> void:
	haveRGBFill = true


## Kept for plugins: useColours(true) (the classic button is gone).
func registerSecondaryRGBButton(_button = null, _swatch: Array = [], _xPos: float = 0, _showAlpha: bool = true) -> void:
	haveRGBFill2 = true


func select(i: int) -> void:
	selection = i
	selectFunction.call(selection)
	if haveRGBFill:
		setFill(getDefaultRGB() if getDefaultRGB() else rgb1, "rgbFill")
	if haveRGBFill2:
		setFill(getDefaultRGB2() if getDefaultRGB2() else rgb2, "rgbFill2")
	if haveMenuList:
		updateMenuList.call()
	for fn in listeners:
		fn.call(elementNameList[selection])


func setFill(c, fillName: String) -> void:
	if c:
		if fillFunction.is_valid():
			fillFunction.call(c, fillName)
		if fillName == "rgbFill":
			rgb1 = c
		elif fillName == "rgbFill2":
			rgb2 = c
		if Hooks.has(&"CharacterElementHelper.setFill"):   # HOOK
			Hooks.after(&"CharacterElementHelper.setFill", self, [c, fillName])


## Port: a mod is worn in this slot, none of its pieces has rgbFill or rgbFill2 parts (the menu then offers the
## whole-piece tint instead of the colours), and no package's code colours them (codeColours). The parts are looked
## at again only when the slot's mod pieces change; the code's reads once a tick (they are noted only once the code
## has run: often in its first frame after the piece went on).
func canTintWhole() -> bool:
	return _plainPieces() and not bool(_codeColours().get("pieces", false))


## Port: the worn mod's pieces in this slot have no rgbFill parts and a package's code colours them (with the colours
## it reads, codeReads): this slot's colours show only where that code reads them.
func codeColoursPieces() -> bool:
	return _plainPieces() and bool(_codeColours().get("pieces", false))


## A mod is worn in this slot and none of its pieces has rgbFill or rgbFill2 parts. Cached until the pieces change.
func _plainPieces() -> bool:
	var pieces := _modPieces()
	if pieces != _tintableFor:
		_tintableFor = pieces
		_tintable = not pieces.is_empty() and not pieces.any(_hasFillParts)
	return _tintable


## Port: whether this slot's colour `fill` ("rgbFill" / "rgbFill2") reaches a worn mod piece: one has a part of that
## name whose colour no package's code sets itself (FlashAbc.coloured: a dress's bottoms copy its top's colour).
func modFillLive(fill: String) -> bool:
	_codeColours()
	if not _live.has(fill):
		var parts: Array = []
		for p in _modPieces():
			_namedParts(p, fill, parts)
		_live[fill] = parts.any(func(o): return not _setByCode.any(func(d: Dictionary): return d.has(o)))
	return _live[fill]


## Port: a worn mod package's code reads this slot's colour `key` ("rgb1" / "rgb2"): it colours its own parts with
## it (a bodysuit's seams and shading from the Bra colours), so the menu shows that colour.
func codeReads(key: String) -> bool:
	return bool(_codeColours().get(key, false))


var _codeFor := -1
var _code: Dictionary = {}
var _home: CharacterElementHelper = null
var _setByCode: Array = []   # FlashAbc.coloured of the worn packages with code
var _live: Dictionary = {}    # modFillLive's answers this tick


## Port: the slot whose menu row shows this slot's colours: the one the worn mod's catalog entry is listed under when
## a worn package has pieces here or its code reads this slot's colours (a bodysuit picked as a top: its seam
## colours are the Bra slot's, shown with the top); otherwise this slot. Once a tick.
func colourHome() -> CharacterElementHelper:
	_codeColours()
	return _home if _home != null else self


## What the worn mod packages do with this slot, once a tick: {rgb1, rgb2: a package's code reads that colour
## (FlashAbc.watched_reads, noted since setupCodeReads); pieces: a package whose code reads some slot's colour owns a
## piece here}, and _home (colourHome).
func _codeColours() -> Dictionary:
	if _codeFor == Flash.tick_count:
		return _code
	_codeFor = Flash.tick_count
	_code = {}
	_home = null
	_setByCode = []
	_live = {}
	var cel = g.customElementLoader
	if cel == null:
		return _code
	var mine := _modPieces()
	for pkg in cel.loadedModPackages:
		var worn := false
		var here := false
		for lm in pkg.modElements:
			if lm.active and is_instance_valid(lm.modElement):
				worn = true
				here = here or mine.has(lm.modElement)
		if not worn:
			continue
		var reads: Dictionary = {}
		if pkg.loaderStandIn != null and is_instance_valid(pkg.modRoot) and pkg.modRoot.has_meta(&"abc"):
			reads = pkg.modRoot.get_meta(&"abc").watched_reads
			var set_by: Dictionary = pkg.modRoot.get_meta(&"abc").coloured
			if not set_by.is_empty() and not _setByCode.has(set_by):
				_setByCode.append(set_by)
		var read := false
		for k in ["rgb1", "rgb2"]:
			if reads.get(k, {}).has(self):
				_code[k] = true
				read = true
		if here and not reads.is_empty():
			_code["pieces"] = true
		if (here or read) and _home == null and g.modCatalog != null:
			var h = g.modCatalog.entry_helper(pkg)
			if h is CharacterElementHelper:
				_home = h
	return _code


## Notes which slots' colours mod package code reads (codeReads). Once, at start.
static func setupCodeReads() -> void:
	FlashAbc.watch_reads("rgb1")
	FlashAbc.watch_reads("rgb2")


static func _namedParts(mc, n: String, out: Array) -> void:
	if not mc is FlashSprite:
		return
	for i in mc.numChildren:
		var c = mc.getChildAt(i)
		if c.flash_name == n:
			out.append(c)
		_namedParts(c, n, out)


func isWholeTinted() -> bool:
	return not _blank(wholeHSL) or wholeAlpha < 1.0


static func _blank(hsl: Dictionary) -> bool:
	return float(hsl["h"]) == 0.0 and float(hsl["s"]) == 1.0 and float(hsl["l"]) == 1.0 and float(hsl["c"]) == 1.0


## hsl: {h, s, l, c} as the hair tint. From a code the mod may still be loading: its pieces take the tint when
## they are placed (resetFills).
func setWholeTint(hsl: Dictionary, a: float) -> void:
	wholeHSL = hsl.duplicate()
	wholeAlpha = clampf(a, 0.0, 1.0)
	_applyWholeTint()


func clearWholeTint() -> void:
	wholeHSL = BLANK_HSL.duplicate()
	wholeAlpha = 1.0
	_untint()


func _untint() -> void:
	for p in _tinted:
		if is_instance_valid(p):
			p.filters = p.get_meta(&"wholeTintFilters", [])
			p.remove_meta(&"wholeTintFilters")
			p.alpha = 1.0
	_tinted = []


func _applyWholeTint() -> void:
	_untint()
	if not isWholeTinted() or not canTintWhole():
		return
	var f := FlashFilter.colorMatrix(g.getCMFMatrix(wholeHSL["h"], wholeHSL["s"], wholeHSL["l"], wholeHSL["c"]))
	_tinted = _modPieces()
	for p in _tinted:
		var own: Array = p.filters
		p.set_meta(&"wholeTintFilters", own)
		p.filters = own if _blank(wholeHSL) else own + [f]
		p.alpha = wholeAlpha


## The display objects of the mods worn in this slot (those placed in the targets of its mod types).
func _modPieces() -> Array:
	var cel = g.customElementLoader
	if cel == null:
		return []
	var targets := {}
	for h in cel.modTargetHelpers.values():
		if h.characterElementHelper == self:
			for t in h.targetDictionary.values():
				targets[t] = true
	var out: Array = []
	for lm in cel.instancedModElements:
		# another slot's piece drawn in this slot's container (a bikini's waistband strands in the bottoms layer) is
		# not this slot's
		if associatedModType != "" and lm.modType != associatedModType:
			continue
		var m = lm.modElement
		if is_instance_valid(m) and m is FlashDisplayObject and targets.has(m.parent):
			out.append(m)
	return out


static func _hasFillParts(mc) -> bool:
	if not mc is FlashSprite:
		return false
	for i in mc.numChildren:
		var c = mc.getChildAt(i)
		if c.flash_name == "rgbFill" or c.flash_name == "rgbFill2" or _hasFillParts(c):
			return true
	return false


func findName(n: String) -> void:
	findFunction.call(n)


func resetElement() -> void:
	select(selection)


func resetFills() -> void:
	if haveRGBFill:
		setFill(rgb1, "rgbFill")
	if haveRGBFill2:
		setFill(rgb2, "rgbFill2")
	if isWholeTinted():
		_applyWholeTint()


var nameList: Array:
	get:
		return elementNameList

var selectedName: String:
	get:
		return elementNameList[selection]
