class_name CharacterCode
extends RefCounted
## The character code ("key:value;..."): made from the game state and loaded back into it. The save data
## (lastCharData), stored characters, the Generate / Load box, code files and DialogueActions use it. Moved out of
## the classic menu (InGameMenu.getSaveDataString / loadData), the order of its steps unchanged. Hook points
## CharacterCode.savedArms (object: her) and CharacterCode.loadData (object: g.characterControl); the classic menu's
## names InGameMenu.savedArms / loadData still work for plugins of API 3. Extension fields: CharCode.

## Set while only a stored character's costume loads (the character menu's costume button, Manage characters'
## "clothes only"): apply() then keeps her body, face and the scene.
static var onlyLoadCostume := false
## The Mods page's Code box (was the classic Modding tab's text field): Generate fills it, Load applies it.
static var codeText := ""


## Generate: her current code in the Code box.
static func generateText() -> void:
	codeText = make()


## Load: applies the code in the Code box.
static func applyText() -> void:
	apply(codeText)


static func _rgba(c) -> String:
	return _s(c.r) + "," + _s(c.g) + "," + _s(c.b) + "," + _s(g.sigRound(3, c.a))


static func _hsl(c) -> String:
	return _s(c.h) + "," + _s(c.s) + "," + _s(c.l) + "," + _s(c.c)


## The character's code ("key:value;..."), the format used by the save data, stored characters and the
## Generate / Load box. Numbers are formatted as AS3 did (no ".0" on whole numbers).
static func make(includeFiles = true) -> String:
	var cc = g.characterControl
	var s: String = ""
	var charName: String = "charName:" + str(cc.currentName)
	var mood: String = "mood:" + g.her.mood
	var bodyScale: String = "bodyScale:" + _s(g.sigRound(6, g.her.bodyScale))
	var armNames: Array = [Her.armPositions[g.her.currentLeftArmPosition], Her.armPositions[g.her.currentRightArmPosition]]
	if Hooks.has_value(&"CharacterCode.savedArms"):   # HOOK value point: her arms the character code saves ([left, right] names; a temporary pose keeps the player's)
		armNames = Hooks.value(&"CharacterCode.savedArms", g.her, armNames)
	var arms: String = "arms:" + g.dataName(armNames[0]) + "," + g.dataName(armNames[1])
	var throat: String = "throatResist:" + _s(g.throatResistance)
	var hair: String = "hair:" + g.dataName(cc.charNames[cc.currentHair]) + "," + ",".join(PackedStringArray(cc.currentElementsStatus.map(func(v): return _s(v))))
	var iris: String = "iris:" + g.dataName(CharacterControl.irisTypeList[cc.currentIris]) + "," + _rgba(cc.irisRGB)
	var breasts: String = "breasts:" + _s(cc.breastSize)
	var skin: String = "skin:" + g.dataName(CharacterControl.skinNameList[cc.currentSkin])
	var nose: String = "nose:" + g.dataName(CharacterControl.noseTypeList[cc.currentNose])
	var ear: String = "ear:" + g.dataName(CharacterControl.earTypeList[cc.currentEar])
	var lipstick: String = "lipstick:" + ("1" if g.smearLipstick else "0") + "," + _rgba(cc.lipstickRGB)
	var eyeshadow: String = "eyeshadow:" + _rgba(cc.eyeShadowRGB)
	var sclera: String = "sclera:" + _rgba(cc.scleraRGB)
	var blush: String = "blush:" + _rgba(cc.blushRGB)
	var freckles: String = "freckles:" + _rgba(cc.frecklesRGB) + "," + _s(g.frecklesAmount)
	var mascara: String = "mascara:" + _rgba(cc.mascaraRGB) + "," + _s(g.mascaraAmount)
	var nailpolish: String = "nailpolish:" + _rgba(cc.nailPolishRGB)
	var eyebrow: String = "eyebrow:" + g.dataName(CharacterControl.eyebrowsTypeList[cc.currentEyebrows]) + "," + _rgba(cc.eyebrowFillRGB) + "," + _rgba(cc.eyebrowLineRGB)
	var hairhsl: String = "hairhsl:" + _hsl(cc.hairHSL)
	var skinhsl: String = "skinhsl:" + _hsl(cc.skinHSL)
	var hisskinhsl: String = "hisskinhsl:" + _hsl(cc.hisSkinHSL)
	var bg: String = "bg:" + _s(g.bgID)
	var him: String = g.him.getDataString()
	var collar: String = "collar:" + cc.collarControl.getDataString()
	var cuffs: String = "cuffs:" + cc.cuffsControl.getDataString()
	var ankleCuffs: String = cc.ankleCuffsControl.getOptionalDataString("ankleCuffs")
	var gag: String = "gag:" + cc.gagControl.getDataString()
	var panties: String = "panties:" + cc.pantiesControl.getDataString()
	var top: String = "top:" + cc.braControl.getDataString()
	var armwear: String = "armwear:" + cc.armwearControl.getDataString()
	var tops: String = cc.topControl.getOptionalDataString("tops")
	var bottoms: String = cc.bottomsControl.getOptionalDataString("bottoms")
	var legwear: String = "legwear:" + cc.legwearControl.getDataString()
	var legwearB: String = cc.legwearBControl.getOptionalDataString("legwearB")
	var footwear: String = "footwear:" + cc.footwearControl.getDataString()
	var eyewear: String = "eyewear:" + cc.eyewearControl.getDataString()
	var headwear: String = "headwear:" + cc.headwearControl.getDataString()
	var tonguePiercing: String = "tonguePiercing:" + cc.tonguePiercingControl.getDataString()
	var nipplePiercing: String = cc.nipplePiercingControl.getOptionalDataString("nipplePiercing")
	var bellyPiercing: String = cc.bellyPiercingControl.getOptionalDataString("bellyPiercing")
	var earring: String = cc.earringControl.getOptionalDataString("earring")
	var tan: String = g.her.tan.getDataString()
	s = charName + ";" if cc.currentName else ""
	s += mood + ";" + bodyScale + ";" + arms + ";" + throat + ";" + hair + ";" + iris + ";" + breasts + ";" + skin + ";" + nose + ";" + ear + g.her.getDataString()
	s += ";" + lipstick + ";" + eyeshadow + ";" + sclera + ";" + blush + ";" + freckles + ";" + mascara + ";" + nailpolish + ";" + eyebrow
	s += ";" + hairhsl + ";" + skinhsl + ";" + hisskinhsl + ";" + bg
	s += ";" + him
	s += ";" + collar + ";" + cuffs + ankleCuffs + ";" + gag + ";" + panties + ";" + top + ";" + armwear + bottoms + tops + ";" + legwear + legwearB + ";" + footwear + ";" + eyewear + ";" + headwear + ";" + tonguePiercing + nipplePiercing + bellyPiercing + earring + ";" + tan
	s += CharCode.save_fields(s)   # HOOK port extension: extension fields and kept unknown fields
	if includeFiles:
		var cel = g.customElementLoader
		if cel.customHairLoaded and cel.proxyHairPackage:
			if cel.proxyHairPackage.hasFilePath():
				s += ";customHair:" + cel.proxyHairPackage.path
		if cel.customBGLoaded and cel.proxyBGPackage:
			if cel.proxyBGPackage.hasFilePath():
				s += ";customBG:" + cel.proxyBGPackage.path
		s += cel.getSwfModsDataString()
	return s


## A mod file of the code was not found: the store's mod list shows which (the classic menu opened its store panel).
static func _modIOError(_e = null) -> void:
	g.characterStore.populateMods()


## Loads a code: param2 saves the character afterwards; param3 / param4 load a stored character (param4) for
## editing.
static func apply(param1, param2 = true, param3 = false, param4 = null):
	var _loc9_ = null
	var _loc10_ = null
	var _loc11_ = null
	var _loc12_ = null
	var _loc13_ = null
	var _loc14_ = null
	var _loc15_ = null
	var _loc16_ = null
	var _loc17_ = null
	var _loc18_ = null
	var _loc19_ = null
	var _loc20_ = null
	var _loc21_ = null
	var _loc22_ = null
	var _loc23_ = null
	var _loc24_ = null
	var _loc25_ = null
	var _loc26_ = 0
	var _loc27_ = null
	var _loc28_ = null
	var _loc29_ = null
	var _loc30_ = null
	var _loc31_ = null
	var _loc32_ = 0
	var _loc5_ = Array(param1.split(";"))
	var _loc6_ = []
	for _loc7_ in _loc5_:
		_loc6_.append(Array(_loc7_.split(":")))
	_loc9_ = ""
	_loc10_ = ""
	_loc11_ = ""
	_loc12_ = ""
	_loc13_ = ""
	_loc14_ = []
	if param3:
		g.customElementLoader.clearInstancedMods()
	if param3:
		g.characterStore.setEditing(true,param4)
	if not CharCode.keep_unlisted:   # HOOK port extension: DialogueActions' [LOAD_CHARCODE] keeps unlisted items
		_resetUnlistedForLoad()
		if g.modCatalog:
			g.modCatalog.forget_named(null)   # port: mods the previous code named, still waiting for the mod scan
	if not onlyLoadCostume:
		for _loc8_ in _loc6_:
			match _loc8_[0]:
				"charName":
					g.characterControl.currentName = _loc8_[1]
				"mood":
					g.her.setMood(_loc8_[1])
				"customHair":
					_loc9_ = ":".join(PackedStringArray(_loc8_.slice(1)))
				"customBG":
					_loc11_ = ":".join(PackedStringArray(_loc8_.slice(1)))
				"bodyScale":
					var bs: float = AS3.Number(_loc8_[1])
					if not is_nan(bs):   # port: a bad value (not a number) keeps her size
						g.her.setBodyScale(bs)
				"arms":
					_loc15_ = Array(_loc8_[1].split(","))
					if _loc15_.size() == 1:
						g.her.findLeftArmPosition(_loc15_[0])
						g.her.findRightArmPosition(_loc15_[0])
					elif _loc15_.size() == 2:
						g.her.findLeftArmPosition(_loc15_[0])
						g.her.findRightArmPosition(_loc15_[1])
				"throatResist":
					g.her.setThroatResistance(max(0,min(100,_num0(_loc8_[1]))))
				"hair":
					_loc10_ = str(_loc8_[1])
				"iris":
					_loc16_ = Array(_loc8_[1].split(","))
					g.characterControl.findIris(str(_loc16_[0]))
					if _loc16_.size() == 5:
						_loc16_[1] = Maths.round(_clampNum(_loc16_[1], 0, 255))
						_loc16_[2] = Maths.round(_clampNum(_loc16_[2], 0, 255))
						_loc16_[3] = Maths.round(_clampNum(_loc16_[3], 0, 255))
						_loc16_[4] = _clampNum(_loc16_[4], 0, 1)
						if not is_nan(_loc16_[1]) and not is_nan(_loc16_[2]) and not is_nan(_loc16_[3]) and not is_nan(_loc16_[4]):
							g.characterControl.setIrisFill({ "r":_loc16_[1], "g":_loc16_[2], "b":_loc16_[3], "a":_loc16_[4] })
				"nose":
					g.characterControl.findNose(_loc8_[1])
				"ear":
					g.characterControl.findEar(_loc8_[1])
				"breasts":
					g.characterControl.setBreasts(max(1,min(149,AS3.toUint(_loc8_[1]))))
				"skin":
					g.characterControl.findSkin(_loc8_[1])
				"sclera":
					checkAndLoadRGB(_loc8_[1],g.characterControl.setSclera)
				"eyebrow":
					_loc13_ = str(_loc8_[1])
				"hairhsl":
					_loc17_ = Array(_loc8_[1].split(","))
					if _loc8_[1] == "0,1,1,1":
						g.characterControl.removeHairHSL()
					elif _loc17_.size() == 4:
						_loc17_[0] = Maths.round(_clampNum(_loc17_[0], -180, 180))
						_loc17_[1] = _clampNum(_loc17_[1], 0, 4)
						_loc17_[2] = _clampNum(_loc17_[2], 0, 4)
						_loc17_[3] = _clampNum(_loc17_[3], 0, 4)
						if not is_nan(_loc17_[0]) and not is_nan(_loc17_[1]) and not is_nan(_loc17_[2]) and not is_nan(_loc17_[3]):
							g.characterControl.applyHairHSL({ "h":_loc17_[0], "s":_loc17_[1], "l":_loc17_[2], "c":_loc17_[3] })
				"skinhsl":
					_loc18_ = Array(_loc8_[1].split(","))
					if _loc8_[1] == "0,1,1,1":
						g.characterControl.removeSkinHSL()
					elif _loc18_.size() == 4:
						_loc18_[0] = Maths.round(_clampNum(_loc18_[0], -180, 180))
						_loc18_[1] = _clampNum(_loc18_[1], 0, 4)
						_loc18_[2] = _clampNum(_loc18_[2], 0, 4)
						_loc18_[3] = _clampNum(_loc18_[3], 0, 4)
						if not is_nan(_loc18_[0]) and not is_nan(_loc18_[1]) and not is_nan(_loc18_[2]) and not is_nan(_loc18_[3]):
							g.characterControl.applySkinHSL({ "h":_loc18_[0], "s":_loc18_[1], "l":_loc18_[2], "c":_loc18_[3] })
				"hisskinhsl":
					_loc19_ = Array(_loc8_[1].split(","))
					if _loc8_[1] == "0,1,1,1":
						g.characterControl.removeHisSkinHSL()
					elif _loc19_.size() == 4:
						_loc19_[0] = Maths.round(_clampNum(_loc19_[0], -180, 180))
						_loc19_[1] = _clampNum(_loc19_[1], 0, 4)
						_loc19_[2] = _clampNum(_loc19_[2], 0, 4)
						_loc19_[3] = _clampNum(_loc19_[3], 0, 4)
						if not is_nan(_loc19_[0]) and not is_nan(_loc19_[1]) and not is_nan(_loc19_[2]) and not is_nan(_loc19_[3]):
							g.characterControl.applyHisSkinHSL({ "h":_loc19_[0], "s":_loc19_[1], "l":_loc19_[2], "c":_loc19_[3] })
				"bg":
					_loc12_ = str(_loc8_[1])
				"him":
					_loc20_ = Array(_loc8_[1].split(","))
					g.him.loadLegacyData(_loc20_)
				"dialogue":
					_loc21_ = str(_loc8_[1])
					g.dialogueControl.loadCustomDialogue(_loc21_,param2)
	g.him.loadDataPairs(_loc6_)
	g.her.loadDataPairs(_loc6_)
	for _loc8_ in _loc6_:
		match _loc8_[0]:
			"swfMod":
				_loc14_.append(":".join(PackedStringArray(_loc8_.slice(1))))
			"lipstick":
				_loc22_ = Array(_loc8_[1].split(","))
				if _loc22_.size() > 0:
					g.smearLipstick = bool(AS3.Number(_loc22_[0]))
				if _loc22_.size() == 5:
					_loc22_[1] = Maths.round(_clampNum(_loc22_[1], 0, 255))
					_loc22_[2] = Maths.round(_clampNum(_loc22_[2], 0, 255))
					_loc22_[3] = Maths.round(_clampNum(_loc22_[3], 0, 255))
					_loc22_[4] = _clampNum(_loc22_[4], 0, 1)
					if not is_nan(_loc22_[1]) and not is_nan(_loc22_[2]) and not is_nan(_loc22_[3]) and not is_nan(_loc22_[4]):
						g.characterControl.setLipstick({ "r":_loc22_[1], "g":_loc22_[2], "b":_loc22_[3], "a":_loc22_[4] })
			"eyeshadow":
				checkAndLoadRGB(_loc8_[1],g.characterControl.setEyeShadow)
			"blush":
				checkAndLoadRGB(_loc8_[1],g.characterControl.setBlush)
			"freckles":
				_loc23_ = Array(_loc8_[1].split(","))
				checkAndLoadRGB(",".join(PackedStringArray(_loc23_.slice(0,4))),g.characterControl.setFreckles)
				if _loc23_.size() > 4 and _loc23_[4]:
					g.characterControl.setFreckleAmount(_num0(_loc23_[_loc23_.size() - 1]))
			"mascara":
				_loc24_ = Array(_loc8_[1].split(","))
				checkAndLoadRGB(",".join(PackedStringArray(_loc24_.slice(0,4))),g.characterControl.setMascara)
				if _loc24_.size() > 4 and _loc24_[4]:
					_loc26_ = AS3.toUint(_loc24_[4])
					_loc26_ = min(100,_loc26_)
					g.mascaraAmount = _loc26_
			"nailpolish":
				checkAndLoadRGB(_loc8_[1],g.characterControl.setNailPolish)
			"collar":
				g.characterControl.collarControl.loadDataString(_loc8_[1])
			"cuffs":
				g.characterControl.cuffsControl.loadDataString(_loc8_[1])
			"ankleCuffs":
				g.characterControl.ankleCuffsControl.loadDataString(_loc8_[1])
			"gag":
				g.characterControl.gagControl.loadDataString(_loc8_[1])
			"panties":
				_loc25_ = Array(_loc8_[1].split(","))
				if _loc25_[0] == "shorts":
					_loc25_[0] = "bikeshorts"
					g.characterControl.bottomsControl.loadDataString(",".join(PackedStringArray(_loc25_)))
				else:
					g.characterControl.pantiesControl.loadDataString(_loc8_[1])
			"top":
				g.characterControl.braControl.loadDataString(_loc8_[1])
			"armwear":
				g.characterControl.armwearControl.loadDataString(_loc8_[1])
			"bottoms":
				g.characterControl.bottomsControl.loadDataString(_loc8_[1])
			"tops":
				g.characterControl.topControl.loadDataString(_loc8_[1])
			"legwear":
				g.characterControl.legwearControl.loadDataString(_loc8_[1])
			"legwearB":
				g.characterControl.legwearBControl.loadDataString(_loc8_[1])
			"footwear":
				g.characterControl.footwearControl.loadDataString(_loc8_[1])
			"eyewear":
				g.characterControl.eyewearControl.loadDataString(_loc8_[1])
			"headwear":
				_loc8_[1] = (_loc8_[1]).replace("zeldastiara","zeldascirclet")
				g.characterControl.headwearControl.loadDataString(_loc8_[1])
			"tonguePiercing":
				g.characterControl.tonguePiercingControl.loadDataString(_loc8_[1])
			"nipplePiercing":
				g.characterControl.nipplePiercingControl.loadDataString(_loc8_[1])
			"bellyPiercing":
				g.characterControl.bellyPiercingControl.loadDataString(_loc8_[1])
			"earring":
				g.characterControl.earringControl.loadDataString(_loc8_[1])
	g.her.tan.loadDataPairs(_loc6_)
	if g.resetIntroOnNewChar and not onlyLoadCostume:
		g.resetIntro()
	if _loc14_.size() > 0:
		g.customElementLoader.tryToLoadSwfMods(_loc14_,true,onlyLoadCostume)
	if _loc9_ != "":
		if g.modCatalog:   # port: an image hair, no hair mod from the catalog
			g.modCatalog.forget_named("hair")
			g.characterControl.hairModIndex = -1
		_loc27_ = g.customElementLoader.tryToLoadHairFile(_loc9_)
		if param3:
			_loc27_.contentLoaderInfo.addEventListener(FlashEvent.IO_ERROR,_modIOError)
	elif _loc10_ != "":
		g.customElementLoader.clearCustomHair()
		_loc28_ = Array(_loc10_.split(","))
		if g.characterControl.findHair(_loc28_[0],false):
			if g.modCatalog:
				g.modCatalog.forget_named("hair")
		elif g.modCatalog:
			# port: not one of the game's hairstyles (a Loader character's mod hair): the installed hair mod of that name
			g.modCatalog.find_named("hair", _loc28_[0], g.characterControl.wearHairMod)
		g.characterControl.setCurrentElements(_loc28_.slice(1))
	if _loc13_ != "":
		_loc29_ = Array(_loc13_.split(","))
		if _loc29_.size() == 8:
			_loc29_ = (["normal"] + _loc29_)
		if _loc29_.size() == 9:
			_loc30_ = _loc29_.pop_front()
			_loc29_[0] = Maths.round(_clampNum(_loc29_[0], 0, 255))
			_loc29_[1] = Maths.round(_clampNum(_loc29_[1], 0, 255))
			_loc29_[2] = Maths.round(_clampNum(_loc29_[2], 0, 255))
			_loc29_[3] = _clampNum(_loc29_[3], 0, 1)
			_loc29_[4] = Maths.round(_clampNum(_loc29_[4], 0, 255))
			_loc29_[5] = Maths.round(_clampNum(_loc29_[5], 0, 255))
			_loc29_[6] = Maths.round(_clampNum(_loc29_[6], 0, 255))
			_loc29_[7] = _clampNum(_loc29_[7], 0, 1)
			if not is_nan(_loc29_[0]) and not is_nan(_loc29_[1]) and not is_nan(_loc29_[2]) and not is_nan(_loc29_[3]):
				g.characterControl.setEyebrowFill({ "r":_loc29_[0], "g":_loc29_[1], "b":_loc29_[2], "a":_loc29_[3] })
			if not is_nan(_loc29_[4]) and not is_nan(_loc29_[5]) and not is_nan(_loc29_[6]) and not is_nan(_loc29_[7]):
				g.characterControl.setEyebrowLine({ "r":_loc29_[4], "g":_loc29_[5], "b":_loc29_[6], "a":_loc29_[7] })
			g.characterControl.findEyebrows(_loc30_)
	if _loc11_ != "":
		_loc31_ = g.customElementLoader.tryToLoadBGFile(_loc11_)
		if param3:
			_loc31_.contentLoaderInfo.addEventListener(FlashEvent.IO_ERROR,_modIOError)
	elif _loc12_ != "":
		g.customElementLoader.clearCustomBackground()
		_loc32_ = AS3.toUint(_loc12_)
		_loc32_ = min(g.bgNum,_loc32_)
		g.bg.gotoAndStop(_loc32_)
		g.bgID = _loc32_
	g.characterList.select(0,true)
	CharCode.load_fields(_loc6_, str(param1), onlyLoadCostume)   # HOOK port extension: extension fields
	if Hooks.has(&"CharacterCode.loadData"):   # HOOK (args: the code, costume only; after every field applied)
		Hooks.after(&"CharacterCode.loadData", g.characterControl, [str(param1), onlyLoadCostume])
	if param2:
		g.saveData.saveCharData()


## apply's reset of every clothing slot and of body scale, nose, eyebrows and ears (split out for the
## DialogueActions hook above; the original runs it inline).
static func _resetUnlistedForLoad():
	g.characterControl.gagControl.findName("none")
	g.characterControl.legwearControl.findName("None")
	g.characterControl.legwearBControl.findName("None")
	g.characterControl.bottomsControl.findName("None")
	g.characterControl.ankleCuffsControl.findName("None")
	g.characterControl.topControl.findName("None")
	g.characterControl.headwearControl.findName("None")
	g.characterControl.armwearControl.findName("none")
	g.characterControl.pantiesControl.findName("none")
	g.characterControl.braControl.findName("none")
	g.characterControl.footwearControl.findName("none")
	g.characterControl.tonguePiercingControl.findName("none")
	g.characterControl.nipplePiercingControl.findName("none")
	g.characterControl.bellyPiercingControl.findName("none")
	g.characterControl.earringControl.findName("none")
	g.her.tan.setTan(0)
	if not onlyLoadCostume:
		g.her.setDefaultBodyScale()
		g.characterControl.setNose(0)
		g.characterControl.setEyebrows(0)
		g.characterControl.setEar(0)


static func checkAndLoadRGB(param1, param2):
	var _loc3_ = Array(param1.split(","))
	if _loc3_.size() == 4:
		_loc3_[0] = Maths.round(_clampNum(_loc3_[0], 0, 255))
		_loc3_[1] = Maths.round(_clampNum(_loc3_[1], 0, 255))
		_loc3_[2] = Maths.round(_clampNum(_loc3_[2], 0, 255))
		_loc3_[3] = _clampNum(_loc3_[3], 0, 1)
		if not is_nan(_loc3_[0]) and not is_nan(_loc3_[1]) and not is_nan(_loc3_[2]) and not is_nan(_loc3_[3]):
			param2.call({ "r":_loc3_[0], "g":_loc3_[1], "b":_loc3_[2], "a":_loc3_[3] })


## Math.max(lo, Math.min(hi, Number(v))) keeping AS3's NaN for unparseable input (callers check is_nan).
static func _clampNum(v, lo: float, hi: float) -> float:
	var n := AS3.Number(v)
	if is_nan(n):
		return NAN
	return maxf(lo, minf(hi, n))


## Number(v) || 0
static func _num0(v) -> float:
	var n := AS3.Number(v)
	return 0.0 if is_nan(n) else n


## AS3 String(v) for save-string concatenation.
static func _s(v) -> String:
	return AS3.toString(v)
