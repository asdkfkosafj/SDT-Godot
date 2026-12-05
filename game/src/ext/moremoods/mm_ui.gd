extends RefCounted
## moremoods' menu controls (Her > Face, Behaviour > Biting): the eye roll, upper eyelid and biting modes, which the
## Loader mod had as buttons and sliders in the game's menu. The mood list is the menu's own (Her > Mood, filled from
## Moods.selectable()).

var mm


func _init(p_mm) -> void:
	mm = p_mm


func set_eyeroll(mode: int) -> void:
	var face = mm.face
	face.eyeroll_mode = mode
	if not face.eyeroll_enabled():
		g.her.lookAt(g.her.lookPoint)   # re-aim at once at what she looks at (through the gaze value point)
	var her = g.her
	her.eye.ball.irisContainer.x = -50.65   # direct: the iris back at its place in the art
	her.eye.ball.highlights.x = 20.95   # direct: the highlights back at their place in the art


func set_eyelid(mode: int) -> void:
	mm.face.eyelid_mode = mode
	g.her.updateEyes()


func set_bite(mode: int) -> void:
	mm.behaviour.bite_mode = mode


const EYEROLL := ["Off", "Roll", "Roll + cross-eyed"]
const EYELID := ["Normal", "Auto", "Limit", "Both"]
const BITE := ["Off", "By mood", "By slider"]


## Port addition: the new menu's controls (SDTMenu) for the eye roll, upper eyelid and biting modes.
func add_menu_controls() -> void:
	var face = mm.face
	var beh = mm.behaviour
	mm.menu_control("her", "Face", MenuSchema.choice("Eye roll",
		"Her eyes roll back as she nears passing out. Roll + cross-eyed: she also goes cross-eyed when she passes out.",
		EYEROLL, func(): return EYEROLL[clampi(face.eyeroll_mode, 0, 2)], func(v: String): set_eyeroll(EYEROLL.find(v)),
		{"keywords": "eyeroll eyes moremoods", "wide": true, "scope": mm.scope_if("enablevanillasavingeyeroll")}))
	mm.menu_control("her", "Face", MenuSchema.choice("Upper eyelids",
		"Normal: the mood decides. Auto: they lower with where she looks. Limit: they stay at least as closed as the slider below. Both: auto and limit.",
		EYELID, func(): return EYELID[clampi(face.eyelid_mode, 0, 3)], func(v: String): set_eyelid(EYELID.find(v)),
		{"keywords": "eyelid lids moremoods", "wide": true, "scope": mm.scope_if("enablevanillasavingeyelid")}))
	mm.menu_control("her", "Face", {"level": "detail", "type": "slider", "label": "Eyelid limit",
		"tip": "How closed her upper eyelids stay at least (Upper eyelids: Limit or Both).",
		"get": func(): return face.eyelid_slider,
		"set": func(v: float): face.eyelid_slider = v; g.her.updateEyes(),
		"reset": func(): face.eyelid_slider = mm.get_setting("startingeyelidslider"); g.her.updateEyes(),
		"visible": func(): return face.eyelid_mode >= 2, "keywords": "eyelid lids moremoods",
		"scope": mm.scope_if("enablevanillasavingeyelid")})
	mm.menu_control("behaviour", "Mouth", MenuSchema.choice("Biting",
		"By mood: she bites when angry, upset, disgusted, aggressive or teasing, more as she runs out of breath. By slider: in any mood, as much as the slider below.",
		BITE, func(): return BITE[clampi(beh.bite_mode, 0, 2)], func(v: String): set_bite(BITE.find(v)),
		{"keywords": "bite moremoods", "wide": true, "scope": mm.scope_if("enablevanillasavingbitemode")}))
	mm.menu_control("behaviour", "Mouth", {"level": "detail", "type": "slider", "label": "Bite chance",
		"tip": "Low: she bites when close to passing out; higher: also when out of breath; highest: also when he is deep.",
		"get": func(): return beh.bite_slider,
		"set": func(v: float): beh.bite_slider = v,
		"reset": func(): beh.bite_slider = mm.get_setting("startingbiteslider"),
		"visible": func(): return beh.bite_mode == 2, "keywords": "bite moremoods",
		"scope": mm.scope_if("enablevanillasavingbitemode")})
