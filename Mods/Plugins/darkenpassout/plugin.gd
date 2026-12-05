extends SDTExtension
## Port of sby's darkenpassoutV1 Loader mod: dark rings close in and the screen darkens as she starts to pass out.
## Behaviour > Darkening has the switch and the settings.

var on := true
var _blackover: FlashSprite
var _flash: ScreenEffects
var _target := 0.0


func _init() -> void:
	title = "Darken pass out"
	description = "Dark rings and darkening as she starts to pass out."


func _setup() -> void:
	setting("defaultmode", true, {"label": "On for new characters", "optout": "new", "desc": "Darkening starts on for a character "
		+ "without it in her code."})
	setting("fadetarget", 0.12, {"label": "Darkening while fading", "min": 0.0, "max": 1.0, "step": 0.01, "desc":
		"How dark the whole screen gets just before she passes out (it grows as she runs out of air)."})
	setting("fadepassouttarget", 0.15, {"label": "Darkening while passed out", "min": 0.0, "max": 1.0, "step": 0.01,
		"desc": "How dark the whole screen is while she is passed out."})
	setting("darkringalpha", 1.0, {"label": "Ring opacity", "min": 0.0, "max": 1.0, "step": 0.01, "desc": "How dark "
		+ "the rings that close in from the edges are."})
	setting("darkringpulsealpha", 0.3, {"label": "Ring pulse opacity", "min": 0.0, "max": 1.0, "step": 0.01, "desc":
		"How strongly the rings pulse, growing as she runs out of air."})
	setting("pulseonpassedout", true, {"label": "Pulse when she passes out", "desc": "The rings pulse once when she "
		+ "passes out."})
	setting("pulseonpassoutcough", false, {"label": "Pulse on coughs while fading", "desc": "The rings pulse when she "
		+ "coughs while running out of air."})
	setting("enablevanillasaving", false, {"label": "Save on/off in the character code", "optout": "code"})


func _enable() -> void:
	on = get_setting("defaultmode")
	var c: FlashSprite = g.container
	_blackover = FlashSprite.new()
	_blackover.graphics.beginFill(0x000000, 1.0)
	_blackover.graphics.drawRect(0, 0, 700, 600)   # the game field; _match_screen stretches it over the window
	_blackover.graphics.endFill()
	_blackover.alpha = 0
	_blackover.mouseEnabled = false
	_blackover.mouseChildren = false
	c.addChildAt(_blackover, c.getChildIndex(g.screenEffects))
	_flash = ScreenEffects.new()
	_flash.blendMode = "subtract"
	_flash.mouseEnabled = false
	_flash.mouseChildren = false
	c.addChildAt(_flash, c.getChildIndex(g.screenEffects))
	_flash.whiteout.alpha = get_setting("darkringalpha")
	_match_screen()
	menu_control("behaviour", "Breath and passing out", MenuSchema.toggle("Darken pass out", "Dark rings close in and the whole "
		+ "screen darkens as she runs out of air.",
		func(): return on, _set_on, {"scope": scope_if("enablevanillasaving")}))
	for k in ["fadetarget", "fadepassouttarget", "darkringalpha", "darkringpulsealpha"]:
		menu_control("behaviour", "Breath and passing out", MenuSchema.setting_control(self, k, {"wide": true, "level": "detail"}))
	for k in ["pulseonpassedout", "pulseonpassoutcough"]:
		menu_control("behaviour", "Breath and passing out", MenuSchema.setting_control(self, k, {"level": "detail"}))
	on_late_tick(_tick)
	hook_after(&"Her.passOut", func(_c): _passed_out())
	charcode_field("darkenpassout", func(): return "1" if on else "0",
		func(v, _l): on = v == "1"; _match_screen(),
		func(_l): on = get_setting("defaultmode"), false, "enablevanillasaving")


func _disable() -> void:
	for o in [_blackover, _flash]:
		if o != null and o._flash_parent != null:
			o._flash_parent.removeChild(o)
	_blackover = null
	_flash = null


func _setting_changed(key: String, value) -> void:
	if key == "darkringalpha" and _flash != null:
		_flash.whiteout.alpha = value


func _tick() -> void:
	_match_screen()
	var her = g.her
	if on:
		var perc: float = her.passOutFactor / her.passOutMax * 100.0
		perc = perc * 2.0 if perc < 25.0 else perc * 2.0 / 3.0 + 100.0 / 3.0
		_flash.showWhiteout(perc)
		_flash.whiteFlash.alpha = her.passOutFactor / her.passOutMax * get_setting("darkringpulsealpha")
		if her.passedOut:
			_target = get_setting("fadepassouttarget")
		else:
			_target = her.passOutFactor / her.passOutMax * get_setting("fadetarget")
			if get_setting("pulseonpassoutcough") and her.passOutFactor > 0 and her.coughFactor > 0.5:
				_flash.showPulse()
				_flash.stopPulse()
	else:
		_target = 0.0
		_flash.whiteFlash.alpha = 0
		_flash.showWhiteout(1)
	_blackover.alpha = _blackover.alpha + (_target - _blackover.alpha) / 5.0


func _set_on(v: bool) -> void:
	on = v
	_match_screen()
	g.saveData.saveCharData()


func _passed_out() -> void:
	if on and get_setting("pulseonpassedout"):
		_flash.showPulse()
		_flash.stopPulse()


## The rings and the darkening are drawn for the 700x600 game field; like the game's own screen effects they are
## stretched over the whole window, which may be wider or taller than the field.
func _match_screen() -> void:
	if _flash == null or _flash._flash_parent == null:
		return
	var want := Presentation.field_fit(_flash._flash_parent)
	if not _flash.transform.is_equal_approx(want):
		_flash.transform = want
		_blackover.transform = want
