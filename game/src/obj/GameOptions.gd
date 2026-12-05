class_name GameOptions
extends RefCounted
## The game's switches and amounts kept in g (the classic Options tab: reactions, fluids, dialogue, graphics, sound):
## each setter sets the value with its side effects and saves it, as the classic menu's handlers did
## (InGameMenu.cb*Clicked, now kept only for plugins). The new menu, DialogueActions (da.sdtoptions.*) and hotkeys
## use these. Options in the main save (saveOptionsData) and in the second options save (saveCharOptionsData: also
## global, despite its name) are noted per setter.


# ---------------------------------------------------------------- reactions (second options save, breathing main)

static func setBreathing(on: bool) -> void:
	g.breathing = on
	g.her.breathingToggled()
	g.saveData.saveOptionsData()


static func setCoughing(on: bool) -> void:
	g.coughing = on
	g.saveData.saveCharOptionsData()


static func setGagging(on: bool) -> void:
	g.gagging = on
	g.saveData.saveCharOptionsData()


static func setTongue(on: bool) -> void:
	g.tongue = on
	g.her.tongueToggled()
	g.saveData.saveCharOptionsData()


## Throat bulge 0..1.5 (1: the game's). save = false while a slider is dragged (saveThroatBulge on release).
static func setThroatBulge(amount: float, save := true) -> void:
	g.throatBulgeAmount = amount
	g.her.throatBulgeChanged()
	if save:
		saveThroatBulge()


static func saveThroatBulge() -> void:
	g.saveData.saveCharOptionsData()


## How much she resists at first, 0..100 (main save). save = false while a slider is dragged (saveIntroResistance on
## release, which also restarts her intro).
static func setIntroResistance(v: float, save := true) -> void:
	g.her.setIntroResistance(clampf(v, 0.0, 100.0))
	if save:
		saveIntroResistance()


static func saveIntroResistance() -> void:
	g.her.startIntro()
	g.him.resetSpit()
	g.saveData.saveOptionsData()


static func resetIntroResistance() -> void:
	setIntroResistance(g.defaultResistance)


## Her resistance starts again for each character (main save).
static func setResetIntroOnNewChar(on: bool) -> void:
	g.resetIntroOnNewChar = on
	g.saveData.saveOptionsData()


# ---------------------------------------------------------------- fluids and marks (second options save)

static func setSpit(on: bool) -> void:
	g.spit = on
	if not on:
		g.strandControl.clearSpitStrands()
	g.saveData.saveCharOptionsData()


static func setTears(on: bool) -> void:
	g.tears = on
	if not on:
		g.her.clearMascara()
		g.her.clearTearSpots()
	g.saveData.saveCharOptionsData()


## Running mascara (only with tears on: the classic menu greyed it out without them).
static func setMascara(on: bool) -> void:
	g.mascara = on
	g.saveData.saveCharOptionsData()


static func setSmudging(on: bool) -> void:
	g.smudging = on
	g.saveData.saveCharOptionsData()


static func setSweat(on: bool) -> void:
	g.sweat = on
	if not on:
		Sweat.clearDroplets()
	g.saveData.saveCharOptionsData()


static func setNostrilSpray(on: bool) -> void:
	g.nostrilSpray = on
	g.saveData.saveCharOptionsData()


static func setDialogue(on: bool) -> void:
	g.dialogue = on
	g.dialogueControl.dialogueToggled()
	g.saveData.saveCharOptionsData()


## The name dialogue lines use for her ("": the character's own).
static func setCustomName(t: String) -> void:
	g.customName = t
	g.saveData.saveCharOptionsData()


## Loading a backup replaces the stored characters instead of adding to them (not saved: it starts off).
static func setOverwriteCharList(on: bool) -> void:
	g.overwriteCharList = on


# ---------------------------------------------------------------- clean up (nothing saved)

static func clearAll() -> void:
	g.strandControl.clearSpitStrands()
	g.strandControl.clearCumStrands()
	g.her.clearMascara()
	g.him.clearLipstick()


static func clearCum() -> void:
	g.strandControl.clearCumStrands()
	g.her.openEye()


# ---------------------------------------------------------------- scene, controls, graphics, sound (main save)

## Zoom 0..1 (g.sceneZoom). save = false while a slider is dragged.
static func setZoom(z: float, save := true) -> void:
	g.sceneLayer.zoomTo(z)
	if save:
		g.saveData.saveOptionsData()


static func resetZoom() -> void:
	setZoom(g.defaultZoom)


## Auto mode on / off (not saved: it starts off).
static func setAutoMode(on: bool) -> void:
	if on != g.autoModeOn:
		g.toggleAutoMode()


## How auto mode moves: an index in AutomaticControl.autoModeNameList.
static func setAutoStyle(i: int) -> void:
	g.setAuto(clampi(i, 0, AutomaticControl.autoModeNameList.size() - 1))
	g.saveData.saveOptionsData()


## Mouse control style 1 (AnimationControl.DEFAULT) or 2 (FACE_FUCK); second options save.
static func setControlStyle(style: int) -> void:
	if style == 1:
		g.animationControl.heldStyle = ""   # port: the player chose style 1 (a held face fuck style is dropped)
		g.animationControl.setAnimation(AnimationControl.DEFAULT)
	else:
		g.animationControl.setAnimation(AnimationControl.FACE_FUCK)
	g.saveData.saveCharOptionsData()


static func setMirrored(on: bool) -> void:
	if on != g.mirrored:
		g.sceneLayer.toggleMirrored()
	g.saveData.saveOptionsData()


static func setInvertControls(on: bool) -> void:
	g.invertControls = on
	g.saveData.saveOptionsData()


static func setStrandShaders(on: bool) -> void:
	g.strandShaders = on
	applyStrandShaders()
	g.saveData.saveOptionsData()


## Puts the strand layers' filters (or none, and faded strands) as g.strandShaders says; again after the filters
## change (cum colour).
static func applyStrandShaders() -> void:
	if g.strandShaders:
		g.strandBackLayer.filters = g.spitShaders
		g.strandFrontLayer.filters = g.spitShaders
		g.cumLayer.filters = g.cumShaders
		g.strandBackLayer.alpha = 1
		g.strandFrontLayer.alpha = 1
	else:
		g.strandBackLayer.filters = []
		g.strandFrontLayer.filters = []
		g.cumLayer.filters = []
		g.strandBackLayer.alpha = 0.25
		g.strandFrontLayer.alpha = 0.25


static func setShowMouse(on: bool) -> void:
	g.showMouse = on
	g.saveData.saveOptionsData()


static func setDoubleSizeScreenshot(on: bool) -> void:
	g.doubleSizeScreenshot = on
	g.screenShotScale = 2 if on else 1
	g.saveData.saveOptionsData()


## Flash's vector quality 0..2 (the port draws the same at every quality; kept for the save and the dialogue editor).
static func setQuality(q: int, save := true) -> void:
	g.qualitySetting = q
	if q == 0:
		Flash.stage.quality = "low"
	elif q == 1:
		Flash.stage.quality = "medium"
	elif q == 2:
		Flash.stage.quality = "high"
	if save:
		g.saveData.saveOptionsData()


## The menu opens when the mouse stays at its screen edge during play and closes when it leaves (SDTMenu).
static func setHoverOptions(on: bool) -> void:
	g.hoverOptions = on
	g.saveData.saveOptionsData()


## Volume 0..1 (unmutes). save = false while a slider is dragged.
static func setVolume(v: float, save := true) -> void:
	g.soundControl.changeVolume(v)
	if save:
		g.saveData.saveOptionsData()


static func setIntroSound(on: bool) -> void:
	g.introSound = on
	g.saveData.saveOptionsData()


## The original's hidden bukkake mode (not saved).
static func setBukkakeMode(on: bool) -> void:
	g.bukkakeMode = on
