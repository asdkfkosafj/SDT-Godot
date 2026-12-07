class_name CharacterStore
extends RefCounted
## Stores her current look as a new character, or gives a stored one her current look, with her dialogue and a
## picture. The model part of the original obj.CharacterStoring (its panel was the classic menu's; the new menu's
## Characters panel uses it through MenuCharacters). A character code names the files of the mods she wears, so every
## mod must have one first: paths lists them, a mod without a known file is looked for in the default mod folders
## (g.defaultModFolders) and can be given one (ModPath.try_path). g.characterStore.


## A mod she wears and its file (the original's ModFilePathEntry row).
class ModPath:
	var modType: String             # Hair, BG or Swf
	var modPackage: LoadedModPackage
	var label: String               # the mod's title, or "<type> Filepath"
	var enteredPath := ""           # the file as known or last entered
	var checkDefaultFolders := false
	var defaultFolder: int = 0      # the default folder being tried

	var pathOkay: bool:
		get: return modPackage != null and modPackage.hasFilePath()

	func _init(kind: String, pkg: LoadedModPackage) -> void:
		modType = kind
		modPackage = pkg
		label = pkg.titleString if pkg.titleString else kind + " Filepath"
		if pkg.hasFilePath():
			enteredPath = pkg.path
		else:
			enteredPath = pkg.fileName
			checkDefaultFolders = true
			recheck()

	func dataString() -> String:
		return modPackage.dataString()

	func kill() -> void:
		modPackage = null

	## Looks for the file at `path` (not in the default folders).
	func try_path(path: String) -> void:
		enteredPath = path
		checkDefaultFolders = false
		recheck()

	func recheckWithFolders() -> void:
		checkDefaultFolders = true
		recheck()

	func recheck() -> void:
		if modPackage == null or modPackage.hasFilePath():
			return
		if modPackage.loading:
			# port: still loading; checking now would take over that load (the list is rebuilt when it ends)
			LoadedModPackage.listWaiting = true
			return
		if checkDefaultFolders and g.defaultModFolders.size() > 0:
			modPackage.tryToLoadFilePath(g.defaultModFolders[defaultFolder] + enteredPath, _not_found, _found)
		else:
			modPackage.tryToLoadFilePath(enteredPath, _not_found, _found)

	func _not_found(_e = null) -> void:
		if modPackage == null:
			return
		if checkDefaultFolders:
			defaultFolder += 1
			if defaultFolder >= g.defaultModFolders.size():
				checkDefaultFolders = false
			recheck()
		if g.characterStore != null:
			g.characterStore.checkPathStatus()

	func _found(_e = null) -> void:
		if modPackage != null and g.characterStore != null:
			g.characterStore.checkPathStatus()


var paths: Array = []                  # ModPath, one per mod she wears (populateMods)
var allPathsFound := false
var charName := ""                     # the name the character is stored under
var charData := ""                     # her code without the mods' files (setupChar)
var charShotData: FlashBitmapData      # her picture
var editingChar := false               # giving charBeingEdited her current look, not storing a new one
var charBeingEdited: CustomCharacter


## The mods she wears now, each with its file.
func populateMods() -> void:
	for p in paths:
		p.kill()
	paths = []
	var cel = g.customElementLoader
	if cel.proxyHairPackage:
		paths.append(ModPath.new("Hair", cel.proxyHairPackage))
	if cel.proxyBGPackage:
		paths.append(ModPath.new("BG", cel.proxyBGPackage))
	for pkg in cel.getLoadedModPackages():
		if not pkg.loaderCode:   # (Loader code mods are not hers: not stored with her)
			paths.append(ModPath.new("Swf", pkg))
	checkPathStatus()


## A folder mods without a known file are looked for in (removeEmpty: empty entries go first).
func addDefaultFolder(f: String, removeEmpty: bool = false) -> void:
	if removeEmpty:
		while g.defaultModFolders.has(""):
			g.defaultModFolders.erase("")
	g.defaultModFolders.append(f)


## Storing a new character (false) or giving stored character c her current look (true).
func setEditing(editing: bool, c: CustomCharacter = null) -> void:
	editingChar = editing
	if editing:
		charName = c.charName
		charShotData = c.charShot
		charData = c.charData
		charBeingEdited = c


## Her code as it is now (without the mods' files: they are added from paths) and a new picture of her.
func setupChar(data: String) -> void:
	charData = data
	charShotData = g.generateCharacterShot()
	if not editingChar:
		charName = "Custom Name"
	checkPathStatus()


func checkPathStatus() -> void:
	allPathsFound = paths.all(func(p): return p.pathOkay)


func haveModType(t: String) -> bool:
	return paths.any(func(p): return p.modType == t and p.pathOkay)


## Stores the character (or updates the one being edited), once every mod has its file.
func store() -> void:
	if not allPathsFound:
		return
	if editingChar:
		var hasHair := haveModType("Hair")
		var hasBG := haveModType("BG")
		var parts: Array = Array(charData.split(";")).filter(func(part):
			var k := str(part).split(":")[0]
			return not ((hasHair and k == "customHair") or (hasBG and k == "customBG") or k == "swfMod"))
		charData = ";".join(parts)
		for p in paths:
			charData += ";" + p.dataString()
		charBeingEdited.charName = charName
		charBeingEdited.charData = charData
		charBeingEdited.giveCharShot(charShotData)
		charBeingEdited.dialogue = g.dialogueControl.exportDialogue()
		g.characterList.updateChar(charBeingEdited)
	else:
		for p in paths:
			charData += ";" + p.dataString()
		var c := CustomCharacter.new(charName, charData)
		c.giveCharShot(charShotData)
		c.dialogue = g.dialogueControl.exportDialogue()
		g.characterList.storeChar(c)
