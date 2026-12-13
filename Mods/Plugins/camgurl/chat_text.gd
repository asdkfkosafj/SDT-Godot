extends RefCounted
## The chat's texts: the mod's default message lists, word lists, viewers and goal titles, read from the mod's own
## file (its code is run on stand-in objects, so nothing of it is copied into the plugin), the player's own lists
## (CamGurlUserList.txt, CamGurlMessageList.txt in the plugin's data folder, the mod's format), and the filling in of
## the +WORD placeholders.

## Message types: the list file's names (CamGurlMessageList.txt, the mod's spellings) -> the mod's list in
## defineMessages
const TYPES := {
	"Goof1": "msgGenGoof1", "Goof2": "msgGenGoof2", "GeneralHappy": "msgGenHappy", "GeneralAngry": "msgGenAngry",
	"GeneralUpset": "msgGenUpset", "GeneralAgehao": "msgGenAhegao", "GeneralOther": "msgGenOther",
	"HeldAgehao": "msgHeldAhegao", "HeldAngry": "msgHeldAngry", "HeldGeneral": "msgHeldGeneral",
	"Handjobmode": "msgHJM", "General": "msgGeneral", "LowVigor": "msgLowVigor", "HighVigor": "msgHighVigor",
	"LowPleasure": "msgLowPleasure", "MedPleasure": "msgMedPleasure", "HighPleasure": "msgHighPleasure",
	"Passout": "msgPassout", "CumOnFace": "msgCumOnFace", "CumInMouth": "msgCumInMouth", "Oneliner": "oneliners",
	"PosOral": "msgPosOral", "PosTit": "msgPosTit", "PosVag": "msgPosVag", "PosAnal": "msgPosAnal",
	"PosOther": "msgPosOther", "PosAlt": "msgPosAlt",
}
## Placeholders: the mod's (in the order it fills them in, WordLib.prepareTypeArray) -> its word list
const WORDS := [["NOUN", "noun"], ["PLACE", "place_noun_prep"], ["HERNOUN", "her_noun"], ["HISNOUN", "his_noun"],
	["SEXNOUN", "sex_noun"], ["PETNAME", "petname"], ["ADJ", "adjective"], ["SIZEADJ", "size_adjective"],
	["SEXADJ", "sex_adjective"], ["VERB", "verb"], ["SEXVERB", "sex_verb"], ["ADVERB", "adverb"],
	["EXPLETIVE", "expletive"], ["BJACTION", "action_suck"], ["HERACTION", "action_her"],
	["HISACTION", "action_his"], ["MOODWORD", "mood_word"], ["ANIMAL", "animal"], ["EXCLAIM", "exclaim"]]
## What the mod built into its lines when it made them (her name, her mood, his finishes), filled in when shown
const HERNAME := "\u0001name"
const MOOD := "\u0001mood"
const FINISHES := "\u0001fin"
## Words a plural / singular check ignores before the placeholder (DefineWord.killwords)
const KILLWORDS := ["hot", "many", "big", "large", "sexy", "huge", "powerful", "manly", "mega", "really", "heavy",
	"masculine", "hefty", "massive", "small", "tiny", "very", "rock", "hard", "cocky", "excellent", "good", "great",
	"nice", "happy", "wonderful", "delicious", "tasty", "horny", "fucked", "up", "extreme", "wild", "totally", "fun",
	"erotic", "weird", "cute", "wicked", "lively", "round", "flat", "long", "skinny", "tall", "enormous", "fat",
	"fatty", "plump", "thick", "thicc", "cake", "thiccc", "thin", "bitchy", "sloppy", "young", "right", "in", "on",
	"around", "across", "over", "easy", "whole", "all"]
## the placeholder each word list's plural / singular check looks for (DefineWord)
const NOUN_MARKS := {"noun": "+NOUN", "sex_noun": "+SEXNOUN", "his_noun": "+HISNOUN", "her_noun": "+HERNOUN",
	"animal": "+ANIMAL"}

var lists: Dictionary = {}      # TYPES value -> Array of lines
var words: Dictionary = {}      # word list -> Array of {w, weight, helper}
var users: Array = []           # [name, priority 0..3]
var titles: Array = []          # goal titles


## Stands in for the mod's file while its code runs: its word class is made a Dictionary
class Host:
	extends RefCounted
	var mod

	func abc_construct(n: String, args: Array):
		if n.ends_with("DefineWord"):
			return {"w": str(args[0]), "weight": float(args[1]) if args.size() > 1 else 1.0,
				"helper": str(args[2]) if args.size() > 2 else ""}
		return mod.abc_construct(n, args)

	func abc_has_global(n: String) -> bool:
		return mod.abc_has_global(n)

	func abc_global(n: String):
		return mod.abc_global(n)

	func abc_call_global(n: String, args: Array):
		return mod.abc_call_global(n, args)

	func abc_call_object(o: Dictionary, n: String, args: Array):
		return mod.abc_call_object(o, n, args)


## Reads the default texts from the mod. False if its code is not the one this plugin knows.
func read_mod(mod: FlashSwfMod) -> bool:
	if mod == null or mod.abc.is_empty():
		return false
	var a: FlashAbc = mod.abc[0]
	var m := a.find_method("SDTMods.ModPackage", "defineMessages")
	var w := a.find_method("msg.WordLib", "defineAllWords")
	var t := a.find_method("SDTMods.ModPackage", "getGoalTitle")
	if m.is_empty() or w.is_empty() or t.is_empty():
		return false
	var obj := {"hername": HERNAME, "hermood": MOOD, "finishcount": FINISHES, "customMessagesLoaded": false,
		"animtoolsloaded": true}
	a.run(m[1], obj)
	for k in TYPES.values():
		lists[k] = (obj.get(k, []) as Array).map(func(s): return str(s))
	var host := Host.new()
	host.mod = mod
	var old: Object = a.host
	a.host = host
	var wl := a.static_consts("msg.WordLib").duplicate()
	a.run(w[1], wl)
	a.host = old
	var gen = wl.get("genLib")
	if gen is Dictionary:
		for k in gen:
			words[str(k)] = (gen[k] as Array).filter(func(d): return d is Dictionary)
	var seen := {}
	for i in 200:   # (a random one of its list each time)
		seen[str(a.run(t[1], {}))] = true
	titles = seen.keys()
	# its viewers: one list of "name:priority" in its code (in the file's string table, between these two)
	var s := a.strings
	var from := -1
	for i in s.size():
		if s[i].ends_with("DefaultUserList.as"):
			from = i + 1
			break
	var to := s.find("CamGurlSettings")
	if from > 0 and to > from:
		for i in range(from, to):
			users.append(_user(s[i]))
	return not lists["msgGeneral"].is_empty() and not users.is_empty()


static func _user(line: String) -> Array:
	var n := line.get_slice(":", 0).strip_edges()
	var p := line.get_slice(":", 1).strip_edges() if line.contains(":") else "0"
	return [n, clampi(int(p), 0, 3) if p.is_valid_int() and int(p) <= 3 else 0]


## The player's lists in `dir` (the mod's files and format). Two or more lines of a type replace that type's
## defaults when only_mine is on; otherwise they are added to them. The mod's two own viewers always stay.
func read_player(dir: String, only_my_users: bool, only_my_messages: bool) -> void:
	var u := _lines(dir.path_join("CamGurlUserList.txt"))
	var mine: Array = []
	for line: String in u:
		var e := _user(line)
		if e[0] != "":
			mine.append(e)
	if only_my_users and not mine.is_empty():
		users = []
	users.append_array(mine)
	users.append(["TheRealKona", 3])
	users.append(["SClover13", 2])
	var own := {}
	for line: String in _lines(dir.path_join("CamGurlMessageList.txt")):
		var text := line.get_slice("::", 0).strip_edges()
		var key: String = TYPES.get(line.get_slice("::", 1).strip_edges(), "")
		if text != "" and key != "":
			if not own.has(key):
				own[key] = []
			own[key].append(text)
	for key in own:
		if only_my_messages and own[key].size() > 1:
			lists[key] = own[key]
		else:
			lists[key] = lists.get(key, []) + own[key]


static func _lines(path: String) -> Array:
	var out: Array = []
	if not FileAccess.file_exists(path):
		return out
	for line: String in FileAccess.get_file_as_string(path).replace("\r", "").split("\n"):
		line = line.get_slice(";", 0).strip_edges()   # (";" starts a comment, as in the mod)
		if line != "":
			out.append(line)
	return out


## A line ready to show: her name, mood and his finishes, then each +WORD a word that fits (checkVars).
func fill(line: String, her_name: String, mood: String, finishes: int, position_type: int) -> String:
	var s := line.replace(HERNAME, her_name).replace(MOOD, mood).replace(FINISHES, str(finishes))
	s = s.replace("+hername+", her_name).replace("+HERNAME", her_name)
	for wt in WORDS:
		var mark: String = "+" + wt[0]
		if s.contains(mark):
			s = s.replace(mark, _word(wt[1], s, position_type))
	return s


## A random word of list `key` that fits line `s` (WordLib / DefineWord: its weight as a chance, plural words not
## after "a" / "this", plural forms after "are" / "these").
func _word(key: String, s: String, pt: int) -> String:
	var ok: Array = []
	for d in words.get(key, []):
		if _can_use(d, key, s, pt):
			ok.append(_singular(d, key, s))
	return ok.pick_random() if not ok.is_empty() else ""


func _split(key: String, s: String) -> Array:
	var mark: String = NOUN_MARKS.get(key, "")
	if mark == "" or not s.contains(mark):
		return ["", ""]
	return [_cleanse(s.get_slice(" " + mark, 0)), _cleanse(s.get_slice(mark, 1))]


func _can_use(d: Dictionary, key: String, s: String, pt: int) -> bool:
	if randf() > float(d["weight"]):
		return false
	var h: String = d["helper"]
	if h == "plural":
		var parts := _split(key, s)
		var a: String = parts[0]
		var b: String = parts[1]
		if a != "" or b != "":
			return not (a.ends_with("a") or a.ends_with("an") or b.begins_with("s") or b.begins_with("is")
				or a.ends_with("this") or a.ends_with("that"))
	if pt >= 0 and (key == "sex_verb" or key == "action_suck"):
		if h == "gensex":
			return true
		if pt == 0 and key == "action_suck":
			return h == "bj"
		if pt == 0 and h in ["bj", "vsex", "asex", "titsex", "selfsex"]:
			return h == "bj"
	return true


func _singular(d: Dictionary, key: String, s: String) -> String:
	var w: String = d["w"]
	var h: String = d["helper"]
	if h == "plural":
		return w
	var parts := _split(key, s)
	var a: String = parts[0]
	var b: String = parts[1]
	if (a != "" or b != "") and not b.begins_with("s"):
		if a.ends_with("are") or b.begins_with("are") or a.ends_with("these") or a.ends_with("those"):
			return w + "s" if h == "" else h
	return w


static func _cleanse(s: String) -> String:
	s = s.to_lower()
	for wt in WORDS:
		s = s.replace("+" + wt[0].to_lower(), "")
	s = s.replace(" ", "").replace("\n", "").replace("\t", "")
	for k in KILLWORDS:
		s = s.replace(k, "")
	return s
