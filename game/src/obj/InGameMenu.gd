class_name InGameMenu
extends RefCounted
## The classic in-game menu's old names (obj.InGameMenu), kept for plugins of extension API 3 (g.inGameMenu). The
## menu is SDTMenu; the state belongs to the game objects (CharacterControl, CharacterCode, GameOptions, Her, Him,
## Dialogue, CharacterBackups), the character list and store to g.characterList / g.characterStore. Each name forwards
## to its owner, or does nothing where it refreshed a classic widget; a plugin that calls one gets a warning once.
## The shim goes when API 3 support ends (Extensions.MIN_API_VERSION 4).


static var _warned := {}


## Warns once per old name.
static func _old(n: StringName) -> void:
	if not _warned.has(n):
		_warned[n] = true
		push_warning("g.inGameMenu.%s is an old name of the classic menu, kept for plugins of extension API 3: call the game object it names instead" % n)


## The character list and store (g.characterList / g.characterStore; the classic menu's widgets were the
## CharacterMenu and CharacterStoring panels).
var characterMenu: CharacterList:
	get: return g.characterList
var charStoring: CharacterStore:
	get: return g.characterStore


## Does nothing (refreshed a classic widget).
func updateHimMenuContent():
	_old(&"updateHimMenuContent")


## Does nothing (refreshed a classic widget).
func updateCostumeMenuContent():
	_old(&"updateCostumeMenuContent")


## Old names kept for plugins (the code is CharacterCode's, the lists and the mod indexes CharacterControl's and
## g's); they go with the classic menu.
var onlyLoadCostume: bool:
	get: return CharacterCode.onlyLoadCostume
	set(value): CharacterCode.onlyLoadCostume = value


var onlyLoadingCostume: bool:
	get: return CharacterCode.onlyLoadCostume
	set(value): CharacterCode.onlyLoadCostume = value


var charNames: Array:
	get: return g.characterControl.charNames


var irisTypes: Array:
	get: return CharacterControl.irisTypeList


var skinTypes: Array:
	get: return CharacterControl.skinNameList


var hairModIndex: int:
	get: return g.characterControl.hairModIndex
	set(value): g.characterControl.hairModIndex = value


var bgModIndex: int:
	get: return g.bgModIndex
	set(value): g.bgModIndex = value


func getSaveDataString(includeFiles = true) -> String:
	_old(&"getSaveDataString")
	return CharacterCode.make(includeFiles)


func loadData(param1, param2 = true, param3 = false, param4 = null):
	_old(&"loadData")
	CharacterCode.apply(param1, param2, param3, param4)


## Does nothing (refreshed a classic widget).
func showError(param1):
	_old(&"showError")


func textFieldFocusIn(param1 = null):
	_old(&"textFieldFocusIn")
	g.inTextField = true


func textFieldFocusOut(param1 = null):
	_old(&"textFieldFocusOut")
	g.inTextField = false


## Does nothing (refreshed a classic widget).
func setBGCheckboxes():
	_old(&"setBGCheckboxes")


## The backgrounds' names: CharacterControl.BG_NAMES (kept for plugins).
const BG_NAMES := CharacterControl.BG_NAMES


## Kept for plugins: Dialogue.fileIndex (the dialogue file chosen in the menu's picker).
var dialogueFileIndex: int:
	get: return g.dialogueControl.fileIndex
	set(value): g.dialogueControl.fileIndex = value


## Kept for plugins: Dialogue.dialogueFiles.
static func _dialogueFiles(dir: String = "") -> Array:
	_old(&"_dialogueFiles")
	return Dialogue.dialogueFiles(dir)


## Kept for plugins: steps the dialogue picker (Dialogue.chooseFile) by d.
func _stepDialogue(d: int):
	_old(&"_stepDialogue")
	g.dialogueControl.chooseFile(g.dialogueControl.fileChoice() + d)


## Does nothing (refreshed a classic widget).
func updateBGPicker():
	_old(&"updateBGPicker")


func _stepBG(d: int):
	_old(&"_stepBG")
	g.characterControl.pickBackground(g.characterControl.backgroundIndex() + d)


## Does nothing (refreshed a classic widget).
func setStyleCheckboxes():
	_old(&"setStyleCheckboxes")


func toggleMenu(param1 = false, param2 = 1):
	_old(&"toggleMenu")
	if SDTMenu.active():
		SDTMenu.instance.toggle_tab(param2)


func openMenu(param1 = false):
	_old(&"openMenu")
	if SDTMenu.active():
		SDTMenu.instance.open_menu()


func closeMenu():
	_old(&"closeMenu")
	if SDTMenu.active():
		SDTMenu.instance.close_menu()


## Does nothing (a classic widget).
func updateTabs():
	_old(&"updateTabs")


## Does nothing (a classic widget).
func selectCostumeClicked(param1 = null):
	_old(&"selectCostumeClicked")


func closeCharacterMenu():
	_old(&"closeCharacterMenu")
	onlyLoadCostume = false


## Does nothing (a classic widget).
func openCharacterMenu():
	_old(&"openCharacterMenu")


func updateCharMenu(param1, param2 = false, param3 = false):
	_old(&"updateCharMenu")
	characterMenu.select(param1,param2,param3)


func moodNormalClicked(param1 = null):
	_old(&"moodNormalClicked")
	g.her.setMood(Her.NORMAL_MOOD)
	g.saveData.saveCharData()


func moodHappyClicked(param1 = null):
	_old(&"moodHappyClicked")
	g.her.setMood(Her.HAPPY_MOOD)
	g.saveData.saveCharData()


func moodAngryClicked(param1 = null):
	_old(&"moodAngryClicked")
	g.her.setMood(Her.ANGRY_MOOD)
	g.saveData.saveCharData()


func moodAhegaoClicked(param1 = null):
	_old(&"moodAhegaoClicked")
	g.her.setMood(Her.AHEGAO_MOOD)
	g.saveData.saveCharData()


## Does nothing (refreshed a classic widget).
func updateMoods():
	_old(&"updateMoods")


func style1Clicked(param1 = null):
	_old(&"style1Clicked")
	GameOptions.setControlStyle(1)


func style2Clicked(param1 = null):
	_old(&"style2Clicked")
	GameOptions.setControlStyle(2)


func leftArmLeftClicked(param1 = null):
	_old(&"leftArmLeftClicked")
	g.her.chooseLeftArmPosition(Her.stepArmPosition(g.her.currentLeftArmPosition, -1, true))


func leftArmRightClicked(param1 = null):
	_old(&"leftArmRightClicked")
	g.her.chooseLeftArmPosition(Her.stepArmPosition(g.her.currentLeftArmPosition, +1, true))


func rightArmLeftClicked(param1 = null):
	_old(&"rightArmLeftClicked")
	g.her.chooseRightArmPosition(Her.stepArmPosition(g.her.currentRightArmPosition, -1, false))


func rightArmRightClicked(param1 = null):
	_old(&"rightArmRightClicked")
	g.her.chooseRightArmPosition(Her.stepArmPosition(g.her.currentRightArmPosition, +1, false))


## Does nothing (refreshed a classic widget).
func updateArmsList():
	_old(&"updateArmsList")


func hisBodyLeftClicked(param1 = null):
	_old(&"hisBodyLeftClicked")
	g.him.chooseBody(g.him.currentBodyID - 1)


func hisBodyRightClicked(param1 = null):
	_old(&"hisBodyRightClicked")
	g.him.chooseBody(g.him.currentBodyID + 1)


## Does nothing (refreshed a classic widget).
func updateHisBodyList():
	_old(&"updateHisBodyList")


func hisArmLeftClicked(param1 = null):
	_old(&"hisArmLeftClicked")
	g.him.chooseArm(g.him.currentArmPosition - 1)


func hisArmRightClicked(param1 = null):
	_old(&"hisArmRightClicked")
	g.him.chooseArm(g.him.currentArmPosition + 1)


## Does nothing (refreshed a classic widget).
func updateHisArmList():
	_old(&"updateHisArmList")


func hisLeftArmLeftClicked(param1 = null):
	_old(&"hisLeftArmLeftClicked")
	g.him.chooseLeftArm(g.him.currentLeftArmPosition - 1)


func hisLeftArmRightClicked(param1 = null):
	_old(&"hisLeftArmRightClicked")
	g.him.chooseLeftArm(g.him.currentLeftArmPosition + 1)


## Does nothing (refreshed a classic widget).
func updateHisLeftArmList():
	_old(&"updateHisLeftArmList")


func ballsLeftClicked(param1 = null):
	_old(&"ballsLeftClicked")
	g.him.chooseBalls(g.him.currentBalls - 1)


func ballsRightClicked(param1 = null):
	_old(&"ballsRightClicked")
	g.him.chooseBalls(g.him.currentBalls + 1)


## Does nothing (refreshed a classic widget).
func updateBallsList():
	_old(&"updateBallsList")


func ballSizeSliderReleased(param1 = null):
	_old(&"ballSizeSliderReleased")
	g.saveData.saveCharData()


## Does nothing (refreshed a classic widget).
func updateBallSizeSlider():
	_old(&"updateBallSizeSlider")


func mbDefaultBallSizeClicked(param1 = null):
	_old(&"mbDefaultBallSizeClicked")
	g.him.setBallScale(Him.DEFAULT_BALL_SIZE)
	g.saveData.saveCharData()


func resistanceSliderReleased(param1 = null):
	_old(&"resistanceSliderReleased")
	GameOptions.saveIntroResistance()


## Kept for plugins: the classic slider is gone. With param1 her resistance is rounded to a whole number, as the
## slider's steps did.
func updateResistanceSlider(param1 = false):
	_old(&"updateResistanceSlider")
	if param1:
		g.her.setIntroResistance(Maths.round(g.introResistance))


func cbResetResistanceClicked(param1 = null):
	_old(&"cbResetResistanceClicked")
	GameOptions.setResetIntroOnNewChar(not g.resetIntroOnNewChar)


## Does nothing (refreshed a classic widget).
func setCBResetResistance():
	_old(&"setCBResetResistance")


func mbDefaultResistanceClicked(param1 = null):
	_old(&"mbDefaultResistanceClicked")
	GameOptions.resetIntroResistance()


func throatResistanceSliderReleased(param1 = null):
	_old(&"throatResistanceSliderReleased")
	g.saveData.saveCharData()


## Does nothing (refreshed a classic widget).
func updateThroatResistanceSlider():
	_old(&"updateThroatResistanceSlider")


func mbDefaultThroatResistanceClicked(param1 = null):
	_old(&"mbDefaultThroatResistanceClicked")
	g.her.setThroatResistance(g.defaultThroatResistance)
	g.saveData.saveCharData()


func zoomSliderReleased(param1 = null):
	_old(&"zoomSliderReleased")
	g.saveData.saveOptionsData()


## Does nothing (refreshed a classic widget).
func updateZoomSlider():
	_old(&"updateZoomSlider")


func mbDefaultZoomClicked(param1 = null):
	_old(&"mbDefaultZoomClicked")
	GameOptions.resetZoom()


func penisLengthSliderReleased(param1 = null):
	_old(&"penisLengthSliderReleased")
	g.saveData.saveCharData()


## Does nothing (refreshed a classic widget).
func updatePenisLengthSlider():
	_old(&"updatePenisLengthSlider")


func mbDefaultPenisLengthClicked(param1 = null):
	_old(&"mbDefaultPenisLengthClicked")
	g.him.loadPenisScales(Him.DEFAULT_PENIS_SIZE,g.him.penisWidthScale)
	g.saveData.saveCharData()


func penisWidthSliderReleased(param1 = null):
	_old(&"penisWidthSliderReleased")
	g.saveData.saveCharData()


## Does nothing (refreshed a classic widget).
func updatePenisWidthSlider():
	_old(&"updatePenisWidthSlider")


func mbDefaultPenisWidthClicked(param1 = null):
	_old(&"mbDefaultPenisWidthClicked")
	g.him.loadPenisScales(g.him.penisLengthScale,g.him.penisLengthScale)
	g.saveData.saveCharData()


func autoLeftClicked(param1 = null):
	_old(&"autoLeftClicked")
	GameOptions.setAutoStyle(g.autoMode - 1)


func autoRightClicked(param1 = null):
	_old(&"autoRightClicked")
	GameOptions.setAutoStyle(g.autoMode + 1)


## Does nothing (refreshed a classic widget).
func updateAutoList():
	_old(&"updateAutoList")


func cbAutoClicked(param1 = null):
	_old(&"cbAutoClicked")
	g.toggleAutoMode()


## Does nothing (refreshed a classic widget).
func setCBAuto():
	_old(&"setCBAuto")


func hairLeftClicked(param1 = null):
	_old(&"hairLeftClicked")
	_stepHair(-1)


func hairRightClicked(param1 = null):
	_old(&"hairRightClicked")
	_stepHair(1)


## Kept for plugins: steps the hair picker (CharacterControl.chooseHair) by d.
func _stepHair(d: int) -> void:
	_old(&"_stepHair")
	g.characterControl.chooseHair(g.characterControl.hairIndex() + d)


## Kept for plugins: CharacterControl.wearHairMod.
func _wearHairMod(e: Dictionary) -> void:
	_old(&"_wearHairMod")
	g.characterControl.wearHairMod(e)


func irisLeftClicked(param1 = null):
	_old(&"irisLeftClicked")
	g.characterControl.chooseIris(g.characterControl.currentIris - 1)


func irisRightClicked(param1 = null):
	_old(&"irisRightClicked")
	g.characterControl.chooseIris(g.characterControl.currentIris + 1)


func skinLeftClicked(param1 = null):
	_old(&"skinLeftClicked")
	g.characterControl.chooseSkin(g.characterControl.currentSkin - 1)


func skinRightClicked(param1 = null):
	_old(&"skinRightClicked")
	g.characterControl.chooseSkin(g.characterControl.currentSkin + 1)


func noseLeftClicked(param1 = null):
	_old(&"noseLeftClicked")
	g.characterControl.chooseNose(g.characterControl.currentNose - 1)


func noseRightClicked(param1 = null):
	_old(&"noseRightClicked")
	g.characterControl.chooseNose(g.characterControl.currentNose + 1)


func eyebrowsLeftClicked(param1 = null):
	_old(&"eyebrowsLeftClicked")
	g.characterControl.chooseEyebrows(g.characterControl.currentEyebrows - 1)


func eyebrowsRightClicked(param1 = null):
	_old(&"eyebrowsRightClicked")
	g.characterControl.chooseEyebrows(g.characterControl.currentEyebrows + 1)


func earLeftClicked(param1 = null):
	_old(&"earLeftClicked")
	g.characterControl.chooseEar(g.characterControl.currentEar - 1)


func earRightClicked(param1 = null):
	_old(&"earRightClicked")
	g.characterControl.chooseEar(g.characterControl.currentEar + 1)


## Does nothing (refreshed a classic widget).
func updateHairList():
	_old(&"updateHairList")


## Does nothing (refreshed a classic widget).
func updateIrisList():
	_old(&"updateIrisList")


## Does nothing (refreshed a classic widget).
func updateSkinList():
	_old(&"updateSkinList")


## Does nothing (refreshed a classic widget).
func updateNoseList():
	_old(&"updateNoseList")


## Does nothing (refreshed a classic widget).
func updateEyebrowsList():
	_old(&"updateEyebrowsList")


## Does nothing (refreshed a classic widget).
func updateEarList():
	_old(&"updateEarList")


func bodySliderReleased(param1 = null):
	_old(&"bodySliderReleased")
	g.saveData.saveCharData()


## Does nothing (refreshed a classic widget).
func updateBodySlider():
	_old(&"updateBodySlider")


func mbDefaultBodyScaleClicked(param1 = null):
	_old(&"mbDefaultBodyScaleClicked")
	g.her.setDefaultBodyScale()
	g.saveData.saveCharData()


func breastSliderReleased(param1 = null):
	_old(&"breastSliderReleased")
	g.characterControl.saveBreasts()


func defaultBreastSizeClicked(param1 = null):
	_old(&"defaultBreastSizeClicked")
	g.characterControl.chooseBreasts(g.characterControl.defaultBreastSize())


## Does nothing (refreshed a classic widget).
func updateBreastSlider():
	_old(&"updateBreastSlider")


func mascaraSliderReleased(param1 = null):
	_old(&"mascaraSliderReleased")
	g.saveData.saveCharData()


func defaultMascaraClicked(param1 = null):
	_old(&"defaultMascaraClicked")
	g.characterControl.setMascaraAmount(CharacterControl.DEFAULT_MASCARA)


## Does nothing (refreshed a classic widget).
func updateMascaraSlider():
	_old(&"updateMascaraSlider")


func frecklesSliderReleased(param1 = null):
	_old(&"frecklesSliderReleased")
	g.saveData.saveCharData()


func defaultFrecklesClicked(param1 = null):
	_old(&"defaultFrecklesClicked")
	g.characterControl.resetFreckles()


## Does nothing (refreshed a classic widget).
func updateFrecklesSlider():
	_old(&"updateFrecklesSlider")


func lipstickSmearingClicked(param1 = null):
	_old(&"lipstickSmearingClicked")
	g.characterControl.setLipstickSmearing(not g.smearLipstick)


## Does nothing (refreshed a classic widget).
func updateLipstickSmearing():
	_old(&"updateLipstickSmearing")


func mbClearDialogueNameClicked(param1 = null):
	_old(&"mbClearDialogueNameClicked")
	GameOptions.setCustomName("")


func shuffleClicked(param1 = null):
	_old(&"shuffleClicked")
	shuffle()


## Kept for plugins: CharacterControl.SHUFFLE_PARTS / SHUFFLE_ALPHA.
const SHUFFLE_PARTS := CharacterControl.SHUFFLE_PARTS


const SHUFFLE_ALPHA := CharacterControl.SHUFFLE_ALPHA


## Kept for plugins: CharacterControl.shuffle (its hooks keep the name InGameMenu.shuffle).
func shuffle():
	_old(&"shuffle")
	g.characterControl.shuffle()


## Does nothing (refreshed a classic widget).
func setDialogueLibraryName(param1):
	_old(&"setDialogueLibraryName")


func resetDefaultDialogueClicked(param1 = null):
	_old(&"resetDefaultDialogueClicked")
	g.dialogueControl.useDefault()


func saveDialogueClicked(param1 = null):
	_old(&"saveDialogueClicked")
	g.dialogueControl.saveFile()


func loadDialogueClicked(param1 = null):
	_old(&"loadDialogueClicked")
	g.dialogueControl.browseFile()


func editDialogueClicked(param1 = null):
	_old(&"editDialogueClicked")
	closeMenu()
	g.dialogueEditor.open()
	g.dialogueEditor.showDialogue(g.dialogueControl.getCurrentDialogue(),g.dialogueControl.getCurrentFinishes())


func storeCharClicked(param1 = null):
	_old(&"storeCharClicked")
	if g.gameRunning:
		charStoring.setEditing(false)
		openCharStoring()


func openCharStoring(param1 = true):
	_old(&"openCharStoring")
	if param1:
		g.characterStore.setupChar(getSaveDataString(false))
	g.characterStore.populateMods()


## Does nothing (a classic widget).
func closeCharStoring():
	_old(&"closeCharStoring")


func editCharListClicked(param1 = null):
	_old(&"editCharListClicked")


## Kept for plugins: CharacterBackups.saveFile.
func saveBackupClicked(param1 = null):
	_old(&"saveBackupClicked")
	CharacterBackups.saveFile()


## Kept for plugins: CharacterBackups.browseFile.
func loadBackupClicked(param1 = null):
	_old(&"loadBackupClicked")
	CharacterBackups.browseFile()


## Kept for plugins: CharacterBackups.importFile.
func importStoredCharsFile(path: String) -> bool:
	_old(&"importStoredCharsFile")
	return CharacterBackups.importFile(path)


## Kept for plugins: CharacterBackups.fromSol.
func _storedCharsFromSol(bytes: PackedByteArray, path: String):
	_old(&"_storedCharsFromSol")
	return CharacterBackups.fromSol(bytes, path)


## Kept for plugins: CharacterBackups.addCharacters.
func instanceStoredCharFile(param1):
	_old(&"instanceStoredCharFile")
	CharacterBackups.addCharacters(param1)


func cbOverwriteCharListClicked(param1 = null):
	_old(&"cbOverwriteCharListClicked")
	GameOptions.setOverwriteCharList(not g.overwriteCharList)


## Does nothing (refreshed a classic widget).
func updateOverwriteCharList():
	_old(&"updateOverwriteCharList")


func editChar(param1):
	_old(&"editChar")
	charStoring.setEditing(true,param1)
	openCharStoring()


## Kept for plugins: CharacterCode.generateText (the code goes to the Mods page's Code box).
func generateClicked(param1 = null):
	_old(&"generateClicked")
	CharacterCode.generateText()


func generateSaveData():
	_old(&"generateSaveData")
	CharacterCode.generateText()


## Kept for plugins: CharacterCode.applyText.
func loadClicked(param1 = null):
	_old(&"loadClicked")
	CharacterCode.applyText()


func modIOError(param1 = null):
	_old(&"modIOError")
	openCharStoring()


func clearTintsClicked(param1 = null):
	_old(&"clearTintsClicked")
	g.characterControl.removeHairHSL()
	g.characterControl.removeSkinHSL()
	g.characterControl.removeHisSkinHSL()
	g.saveData.saveCharData()


## Does nothing (a classic widget).
func closeRGBPicker():
	_old(&"closeRGBPicker")


## Does nothing (a classic widget).
func closeHSLPicker():
	_old(&"closeHSLPicker")


func cbStrandShadersClicked(param1 = null):
	_old(&"cbStrandShadersClicked")
	GameOptions.setStrandShaders(not g.strandShaders)


func updateStrandShaders():
	_old(&"updateStrandShaders")
	GameOptions.applyStrandShaders()


## Does nothing (refreshed a classic widget).
func setcbStrandShaders():
	_old(&"setcbStrandShaders")


func cbShowMouseClicked(param1 = null):
	_old(&"cbShowMouseClicked")
	GameOptions.setShowMouse(not g.showMouse)


## Does nothing (refreshed a classic widget).
func setcbShowMouse():
	_old(&"setcbShowMouse")


func cbLowQualityClicked(param1 = null):
	_old(&"cbLowQualityClicked")
	GameOptions.setQuality(0)


func cbMedQualityClicked(param1 = null):
	_old(&"cbMedQualityClicked")
	GameOptions.setQuality(1)


func cbHighQualityClicked(param1 = null):
	_old(&"cbHighQualityClicked")
	GameOptions.setQuality(2)


func setQualityTo(param1):
	_old(&"setQualityTo")
	GameOptions.setQuality(param1, false)


## Does nothing (refreshed a classic widget).
func setQualityCBs():
	_old(&"setQualityCBs")


func cbHoverOptionsClicked(param1 = null):
	_old(&"cbHoverOptionsClicked")
	GameOptions.setHoverOptions(not g.hoverOptions)


## Does nothing (refreshed a classic widget).
func setcbHoverOptions():
	_old(&"setcbHoverOptions")


func cbMirroredClicked(param1 = null):
	_old(&"cbMirroredClicked")
	GameOptions.setMirrored(not g.mirrored)


## Does nothing (refreshed a classic widget).
func setcbMirrored():
	_old(&"setcbMirrored")


func updateVolumeSlider(param1):
	_old(&"updateVolumeSlider")


func clearSpitClicked(param1 = null):
	_old(&"clearSpitClicked")
	g.strandControl.clearSpitStrands()


func clearCumClicked(param1 = null):
	_old(&"clearCumClicked")
	GameOptions.clearCum()


func clearMascaraClicked(param1 = null):
	_old(&"clearMascaraClicked")
	g.her.clearMascara()


func clearLipstickClicked(param1 = null):
	_old(&"clearLipstickClicked")
	g.him.clearLipstick()


func clearAllClicked(param1 = null):
	_old(&"clearAllClicked")
	GameOptions.clearAll()


func cbSpitClicked(param1 = null):
	_old(&"cbSpitClicked")
	GameOptions.setSpit(not g.spit)


## Does nothing (refreshed a classic widget).
func updateCBSpit():
	_old(&"updateCBSpit")


func cbTearsClicked(param1 = null):
	_old(&"cbTearsClicked")
	GameOptions.setTears(not g.tears)


## Does nothing (refreshed a classic widget).
func updateCBTears():
	_old(&"updateCBTears")


func cbMascaraClicked(param1 = null):
	_old(&"cbMascaraClicked")
	GameOptions.setMascara(not g.mascara)


## Does nothing (refreshed a classic widget).
func updateCBMascara():
	_old(&"updateCBMascara")


func cbSmudgingClicked(param1 = null):
	_old(&"cbSmudgingClicked")
	GameOptions.setSmudging(not g.smudging)


## Does nothing (refreshed a classic widget).
func updateCBSmudging():
	_old(&"updateCBSmudging")


func cbNostrilSprayClicked(param1 = null):
	_old(&"cbNostrilSprayClicked")
	GameOptions.setNostrilSpray(not g.nostrilSpray)


## Does nothing (refreshed a classic widget).
func updateCBNostrilSpray():
	_old(&"updateCBNostrilSpray")


func cbSweatClicked(param1 = null):
	_old(&"cbSweatClicked")
	GameOptions.setSweat(not g.sweat)


## Does nothing (refreshed a classic widget).
func updateCBSweat():
	_old(&"updateCBSweat")


func cbIntroSoundClicked(param1 = null):
	_old(&"cbIntroSoundClicked")
	GameOptions.setIntroSound(not g.introSound)


## Does nothing (refreshed a classic widget).
func updateCBIntroSound():
	_old(&"updateCBIntroSound")


func cbBreathingClicked(param1 = null):
	_old(&"cbBreathingClicked")
	GameOptions.setBreathing(not g.breathing)


## Does nothing (refreshed a classic widget).
func updateCBBreathing():
	_old(&"updateCBBreathing")


func cbGaggingClicked(param1 = null):
	_old(&"cbGaggingClicked")
	GameOptions.setGagging(not g.gagging)


## Does nothing (refreshed a classic widget).
func updateCBGagging():
	_old(&"updateCBGagging")


func cbCoughingClicked(param1 = null):
	_old(&"cbCoughingClicked")
	GameOptions.setCoughing(not g.coughing)


## Does nothing (refreshed a classic widget).
func updateCBCoughing():
	_old(&"updateCBCoughing")


func cbTongueClicked(param1 = null):
	_old(&"cbTongueClicked")
	GameOptions.setTongue(not g.tongue)


## Does nothing (refreshed a classic widget).
func updateCBTongue():
	_old(&"updateCBTongue")


func updateThroatBulgeSlider():
	_old(&"updateThroatBulgeSlider")


func mbDefaultThroatBulgeClicked(param1 = null):
	_old(&"mbDefaultThroatBulgeClicked")
	GameOptions.setThroatBulge(1)


func cbDialogueClicked(param1 = null):
	_old(&"cbDialogueClicked")
	GameOptions.setDialogue(not g.dialogue)


## Does nothing (refreshed a classic widget).
func updateCBDialogue():
	_old(&"updateCBDialogue")


func cbInvertControlsClicked(param1 = null):
	_old(&"cbInvertControlsClicked")
	GameOptions.setInvertControls(not g.invertControls)


## Does nothing (refreshed a classic widget).
func updateCBInvertControls():
	_old(&"updateCBInvertControls")


func cbDoubleSizeScreenshotClicked(param1 = null):
	_old(&"cbDoubleSizeScreenshotClicked")
	GameOptions.setDoubleSizeScreenshot(not g.doubleSizeScreenshot)


## Does nothing (refreshed a classic widget).
func updateCBDoubleSizeScreenshot():
	_old(&"updateCBDoubleSizeScreenshot")


func cbBukkakeModeClicked(param1 = null):
	_old(&"cbBukkakeModeClicked")
	GameOptions.setBukkakeMode(not g.bukkakeMode)


## Does nothing (refreshed a classic widget).
func setcbBukkakeMode():
	_old(&"setcbBukkakeMode")
