extends SDTExtension
## Port of CamGurl Live Chat Overlay (SClover13): the scene as a live cam stream. A chat of made-up viewers talks
## about what happens (her mood, his pleasure, her vigour, passing out, cum, the position), viewers tip as he gets
## close, a goal with a random title fills up and starts again when he finishes; a viewer count, a fan club badge, a
## love gauge, his finishes and the tips so far; tabs for the chat and the viewer list; buttons for a private show, a
## cam-to-cam show, a "tip" pop-up, the sounds and the little animation. Overlays (the mod's 4 skins), its
## backgrounds and its depth-of-field blur are chosen in the settings.
## The mod's own file is needed: the plugin draws the mod's art and reads its default texts from it (its code is not
## run, so its art and texts are not copied into the game). Put the mod's .swf anywhere in Mods/ as before; while this
## plugin is on, it is not in the code mod lists (ModCatalog.port_code).
## Adapted: settings instead of the Loader's Modding menu (custom name, background, overlay, DOF); CamGurlSettings.txt
## is two settings ("Only my viewers" / "Only my messages"); the player's CamGurlUserList.txt and CamGurlMessageList.txt
## go in this plugin's data folder (Mods › Plugins › CamGurl Live › "Open the folder") and their messages are added
## to the defaults (the mod read them but used them only when clearing the defaults); the chat keeps its last lines
## (the mod kept all of it); the position messages follow the positions extension (animtools' position types); the
## buttons keep the scene from taking the click; texts are set only when they change; the chat's send bar posts what
## is typed under her name (the mod made it an input field but dropped the text), and the game's keys rest while it
## has the focus.

const MOD_NAME := "CamGurl"
## viewer name colours by priority (basic, super, mod, the mod's own)
const USER_COLORS := ["CC4477", "AD03DE", "FFD700", "90EE90"]
const TICK_MS := 1000.0 / 30.0
const MAX_LINES := 60
const TITLE_COLORS := ["FFBF00", "C70039", "581845", "AF1C83", "064080", "D539B3", "24A799"]
const OVERLAYS := ["Cam site", "Cam site, light", "Stream", "Framed stream"]
## The area the mod's overlay was drawn for (a 16:9 window around the game: its own widening of the white flash):
## fitted into the window, the same scale both ways
const DESIGN := Rect2(-260, 0, 1246, 600)

var Texts: GDScript
var texts = null              # chat_text.gd
var art: FlashSwfMod = null
var dopple = null             # the overlay (newdopple)
var greybg = null             # the background (newbg, in the game's background)
var layer: FlashSprite = null # over the game: the overlay, the show screen and the buttons, fitted to the window
var showdisp = null           # private / cam-to-cam show screen (newshow)
var buttons: Dictionary = {}  # name -> stage button
var sounds: Dictionary = {}   # tipSm / tipMd / tipLg -> FlashSound
var _missing_note := false
var _waiting := false         # the mod's file is there, but the stream is off: not read until it is switched on
var _card := false            # the card on the Mods page is there
var _bad_file := ""           # a file that is not a version of the mod this plugin knows: not read again
var _bad_time := 0            # its modified time then

# chat state (the mod's names)
var _chat_rich: RichTextLabel = null
var _user_rich: RichTextLabel = null
var _lines: Array = []
var _tab := "chat"
var _chat_ms := 0.0
var _fan_ms := 0.0
var _tip := 0
var _new_tip := 0
var _goal := 300
var _tip_top := 15
var _total_tips := 0
var _goal_title := ""
var _goal_color := "FFBF00"
var _finishes := 0
var _user_count := 100
var _last_message := ""
var _oneliners: Array = []
var _facial_ticks := 0
var _private := false
var _cam := false
var _pop_ticks := 0       # brokebitchpop shown
var _tipbox_ticks := 0    # the centred tip box shown
var p_stat := 0.0
var v_stat := 0.0
var _weights := {}
var _fever := 7000.0
var _shown: Dictionary = {}   # field -> text last set (set only on change)
var _blur := -1.0
var _blur_filter: FlashFilter = null   # the blur among the background's filters (only it is taken off again)
var _stage_press := Callable()   # a press anywhere else ends typing in the send bar


func _init() -> void:
	title = "CamGurl Live"
	description = "The scene as a live cam stream: viewers chat and tip, a tip goal, the stream's overlay and " \
		+ "backgrounds (CamGurl Live Chat Overlay by SClover13; needs the mod's .swf in Mods)."


func _setup() -> void:
	setting("on", true, {"label": "Cam stream", "desc": "Shows the stream over the scene. Off: only the game; "
		+ "the chat and the tips wait."})
	setting("channel_name", "", {"label": "Channel name", "desc": "Empty: her name."})
	setting("overlay", 0, {"label": "Overlay", "names": OVERLAYS, "min": 0, "max": OVERLAYS.size() - 1})
	setting("background", 0, {"label": "Background", "names": _bg_names(), "min": 0, "max": 13})
	setting("dof", false, {"label": "Blur the background when zoomed in", "desc": "The mod's DOF mode (Rod's DOF)."})
	setting("sounds", true, {"label": "Tip sounds"})
	setting("only_my_users", false, {"label": "Only my viewers", "desc": "With a CamGurlUserList.txt in the "
		+ "plugin's folder: its viewers instead of the mod's (the mod's two own always come)."})
	setting("only_my_messages", false, {"label": "Only my messages", "desc": "With a CamGurlMessageList.txt in the "
		+ "plugin's folder: a type with two lines or more there replaces the mod's lines of that type."})


static func _bg_names() -> Array:
	var n := ["Grey sides"]
	for i in 12:
		n.append("Room %d" % (i + 1))
	n.append("None (the game's)")
	return n


func _enable() -> void:
	Texts = load_script("chat_text.gd")
	g.modCatalog.port_code(MOD_NAME)
	on_tick(_tick)
	hook_after(&"Her.cumOnFace", func(_c): _facial_ticks = 240 if get_setting("on") else 0)   # (8 s, the mod's timer)
	_try_load()


## The options only with the mod: without its file the plugin has nothing to show.
func settings_shown() -> bool:
	return art != null or _waiting


func _disable() -> void:
	_waiting = false
	_card = false   # (removed with the extension's controls)
	_remove_overlay()
	if g.modCatalog != null:
		g.modCatalog.unport_code(MOD_NAME)


func _setting_changed(key: String, _value) -> void:
	if dopple == null:
		if key == "on" and get_setting("on") and enabled:
			_try_load()
		return
	match key:
		"on":
			_show_stream()
		"overlay":
			_apply_skin()
		"background":
			_apply_bg()
		"dof":
			_blur = -1.0
			if not get_setting("dof"):
				_set_blur(0.0)
		"channel_name":
			_update_title()
		"only_my_users", "only_my_messages":
			_read_texts()


# ---------------------------------------------------------------- loading

## The mod's file, once the mod scan has found it (or a copy in this plugin's folder), but not one that was not a
## version this plugin knows (_bad_file) while it has not changed.
func _mod_file() -> String:
	for f in DirAccess.get_files_at(folder):
		if f.get_extension().to_lower() == "swf" and not _is_bad(folder.path_join(f)):
			return folder.path_join(f)
	var p: String = g.modCatalog.ported_file(MOD_NAME) if g.modCatalog != null else ""
	return "" if p == "" or _is_bad(p) else p


func _is_bad(path: String) -> bool:
	return path == _bad_file and FileAccess.get_modified_time(path) == _bad_time


func _try_load() -> void:
	var path := _mod_file()
	if path == "":
		if not _missing_note and g.modCatalog != null and g.modCatalog._scanned:
			_missing_note = true
			push_warning("CamGurl Live: the mod's .swf is not in Mods: nothing to show")
		return
	if not get_setting("on"):   # (the switch and the options are there; the file is read when it is switched on)
		_waiting = true
		_add_card()
		return
	_waiting = false
	var bytes := FileAccess.get_file_as_bytes(path)
	art = FlashSwfMod.load_mod(bytes, path) if not bytes.is_empty() else null
	texts = Texts.new()
	if art == null or not texts.read_mod(art):
		_bad_file = path   # (_tick asks again every second: not this file again, nor the warning, until it changes)
		_bad_time = FileAccess.get_modified_time(path)
		push_warning("CamGurl Live: %s is not a version of the mod this plugin knows" % path.get_file())
		art = null
		return
	_read_texts()
	for s in ["tipSm", "tipMd", "tipLg"]:
		sounds[s] = art.abc_construct(s, [])
	_build_overlay()
	_add_card()


## The card on the Mods page, and with it the options (adding a control makes the menu ask settings_shown() again).
func _add_card() -> void:
	if _card:
		return
	_card = true
	menu_control("mods", "CamGurl Live", MenuSchema.setting_control(self, "on"))
	menu_control("mods", "CamGurl Live", MenuSchema.actions("", "Your CamGurlUserList.txt and "
		+ "CamGurlMessageList.txt go in this folder (the mod's format, see its readme).",
		[["Open the folder", func(): OS.shell_open(ProjectSettings.globalize_path(data_dir()))]]))


func _read_texts() -> void:
	if art == null:
		return
	texts = Texts.new()
	texts.read_mod(art)
	texts.read_player(data_dir(), get_setting("only_my_users"), get_setting("only_my_messages"))
	_oneliners = texts.lists["oneliners"].duplicate()


func _build_overlay() -> void:
	greybg = art.create("newbg")
	g.bg.addChild(greybg)
	layer = FlashSprite.new()
	g.container.addChild(layer)
	showdisp = art.create("newshow")
	layer.addChild(showdisp)
	dopple = art.create("newdopple")
	dopple.mouseEnabled = false
	dopple.mouseChildren = true   # (only for the send bar: _wire_send)
	layer.addChild(dopple)
	showdisp.mouseEnabled = false
	showdisp.mouseChildren = false
	showdisp.visible = false
	showdisp.yourcam.visible = false
	for b in [["audio", "newswitch", _toggle_audio], ["users", "switchUserTab", func(): _show_tab("user")],
			["chat", "switchChatTab", func(): _show_tab("chat")], ["anime", "switchAnime", _toggle_anime],
			["private", "switchPrivate", func(): _toggle_show(false)], ["cam", "switchCam", func(): _toggle_show(true)],
			["tip", "tryToTip", func(): _pop_ticks = 120]]:
		var o = art.create(b[1])
		if o.getBounds(o).size.x <= 0.0:   # (the sound and animation buttons' hit shapes are empty: their pictures)
			o = _hit_area(dopple.AudioOn if b[0] == "audio" else dopple.anime)
		else:
			_solid(o)
		o.buttonMode = true
		o.useHandCursor = true
		var fn: Callable = guarded(b[2])
		o.addEventListener(FlashEvent.CLICK, _clicked.bind(o, fn))
		# the press and release end at the button: the game (DT, which they would bubble up to) does not move her
		o.addEventListener(FlashEvent.MOUSE_DOWN, func(e): e.stopPropagation())
		o.addEventListener(FlashEvent.MOUSE_UP, func(e): e.stopPropagation())
		layer.addChild(o)
		buttons[b[0]] = o
	_stage_press = func(_e): _end_typing()
	g.stageRef.addEventListener(FlashEvent.MOUSE_DOWN, _stage_press)
	_finishes = g.totalFinishes
	_total_tips = randi_range(0, 500)
	_user_count = randi_range(30, 1000)
	_chat_ms = 1000.0 + randf() * 4000.0
	_fan_ms = 25000.0 + randf() * 100000.0
	_lines = ["Chat Started"]
	_set_goal()
	_apply_bg()
	_apply_skin()


## A clickable, invisible box over `pic`.
func _hit_area(pic) -> FlashSprite:
	var r: Rect2 = pic.getBounds(dopple)
	var o := FlashSprite.new()
	o.graphics.beginFill(0, 0.004)
	o.graphics.drawRect(r.position.x, r.position.y, r.size.x, r.size.y)
	o.graphics.endFill()
	return o


## A click anywhere in `o`'s box counts (its picture has gaps: letters, outlines, where a click would reach the scene).
static func _solid(o) -> void:
	var r: Rect2 = o.getBounds(o)
	var h := FlashSprite.new()
	h.graphics.beginFill(0, 0.004)
	h.graphics.drawRect(r.position.x, r.position.y, r.size.x, r.size.y)
	h.graphics.endFill()
	o.addChild(h)


## Fits the layer into the window (Flash.presentation_rect: what the window shows of the stage): the whole design
## area in view, centred.
func _fit_layer() -> void:
	var r: Rect2 = Flash.presentation_rect
	var k: float = minf(r.size.x / DESIGN.size.x, r.size.y / DESIGN.size.y)
	var t := Transform2D(Vector2(k, 0), Vector2(0, k), r.get_center() - DESIGN.get_center() * k)
	var want: Transform2D = g.container.flash_global_transform().affine_inverse() * Flash.stage.flash_global_transform() * t
	if not layer.transform.is_equal_approx(want):
		layer.transform = want


func _clicked(_e, o, fn: Callable) -> void:
	if o.mouseEnabled:
		fn.call()


func _remove_overlay() -> void:
	_end_typing()
	if _stage_press.is_valid() and g.stageRef != null:
		g.stageRef.removeEventListener(FlashEvent.MOUSE_DOWN, _stage_press)
	_stage_press = Callable()
	for o in [greybg, layer]:
		if o != null and is_instance_valid(o) and o.parent != null:
			o.parent.removeChild(o)
	buttons.clear()
	layer = null
	dopple = null
	greybg = null
	showdisp = null
	_chat_rich = null
	_user_rich = null
	_shown.clear()
	_set_blur(0.0)
	_blur = -1.0   # (_dof puts it on again when the overlay comes back)
	art = null


# ---------------------------------------------------------------- overlay

## The stream on or off (the "on" setting). Off it is only hidden: the chat, tips and goal go on from there.
func _show_stream() -> void:
	var on: bool = get_setting("on")
	if not on:
		_end_typing()
		_set_blur(0.0)
		_facial_ticks = 0
	_blur = -1.0   # (_dof puts the blur on again)
	layer.visible = on
	_apply_bg()


func _apply_bg() -> void:
	var b: int = get_setting("background")
	greybg.visible = b < 13 and get_setting("on")
	greybg.gotoAndStop(clampi(b + 1, 1, greybg.totalFrames))


## The overlay's skin (checkSkin): each frame has its own fields, so the texts are set again.
func _apply_skin() -> void:
	var s: int = clampi(get_setting("overlay"), 0, dopple.totalFrames - 1)
	dopple.gotoAndStop(s + 1)
	_shown.clear()
	_chat_rich = _rich(_f("chatBox"))
	_user_rich = _rich(_f("userBox"))
	_vis("goalBox", false)
	_vis("statBox", false)
	_vis("AudioOff", not get_setting("sounds"))
	_vis("AudioOn", get_setting("sounds"))
	_vis("tipbox", s < 1 or s > 2)
	_vis("brokebitchpop", false)
	if _f("tipbox") != null:
		_set_text(dopple.tipbox.lasttipper, "Tips Please!")
	_enable_buttons()
	_wire_send()
	_show_tab("chat")
	_set_text(_f("chatui").usercount if _f("chatui") != null else null, "USERS (%d)" % _user_count)
	_update_goal()
	_update_title()
	_show_chat()


## The chat's send bar and button (each skin has its own): the bar an input field, Enter or the button posts.
## Only they take the mouse in the overlay; their presses end there (she does not move).
func _wire_send() -> void:
	_mouse_only(dopple, ["chatui"])
	var ui = _f("chatui")
	if ui == null:
		return
	_mouse_only(ui, ["sendbarinput", "sendbtn"])
	var field = ui.get("sendbarinput")
	if field != null and not field.has_meta("cg_send"):
		field.set_meta("cg_send", true)
		field.type = "input"
		field.selectable = true
		var le = field.get("_control")
		if le is LineEdit:
			le.keep_editing_on_text_submit = true   # (typing goes on after Enter)
			le.text_submitted.connect(func(_t): _send())
			le.focus_entered.connect(func(): g.inTextField = true)   # direct: the game's keys rest (DT.keyPressed); no method
			le.focus_exited.connect(func(): g.inTextField = false)   # direct: the game's keys back (no method)
			le.gui_input.connect(func(ev):
				if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
					le.release_focus())
		_stop_presses(field)
	var btn = ui.get("sendbtn")
	if btn != null and not btn.has_meta("cg_send"):
		btn.set_meta("cg_send", true)
		btn.buttonMode = true
		btn.useHandCursor = true
		_solid(btn)
		btn.addEventListener(FlashEvent.CLICK, func(_e): guarded(_send).call())
		_stop_presses(btn)


## Mouse on for `o`'s children named in `keep`, off for its others (and `o` itself).
static func _mouse_only(o, keep: Array) -> void:
	o.mouseEnabled = false
	o.mouseChildren = true
	for i in o.numChildren:
		var c = o.getChildAt(i)
		if c.flash_name in keep:
			continue
		if c.get("mouseEnabled") != null:
			c.mouseEnabled = false
		if c.get("mouseChildren") != null:
			c.mouseChildren = false


static func _stop_presses(o) -> void:
	o.addEventListener(FlashEvent.MOUSE_DOWN, func(e): e.stopPropagation())
	o.addEventListener(FlashEvent.MOUSE_UP, func(e): e.stopPropagation())


func _send_field():
	var ui = _f("chatui")
	return ui.get("sendbarinput") if ui != null else null


func _send_edit() -> LineEdit:
	var field = _send_field()
	var le = field.get("_control") if field != null else null
	return le if le is LineEdit else null


## What was typed in the send bar, as her line in the chat.
func _send() -> void:
	var field = _send_field()
	if field == null:
		return
	var t: String = field.text.strip_edges()
	field.text = ""
	if t == "":
		return
	_lines.append("[b][color=#FFD700]%s[/color][/b]: %s" % [_esc(_her_name()), _esc(t)])
	while _lines.size() > MAX_LINES:
		_lines.pop_front()
	if _tab != "chat":
		_show_tab("chat")
	_show_chat()


func _end_typing() -> void:
	var le := _send_edit() if dopple != null else null
	if le != null and le.has_focus():
		le.release_focus()


## The overlay's part `n` in its current skin, or null (the skins do not all have every part).
func _f(n: String):
	return dopple.get(n) if dopple != null else null


func _vis(n: String, on: bool) -> void:
	var o = _f(n)
	if o != null:
		o.visible = on


## The tab, animation and tip buttons work while the overlay shows them (not in the "Stream" skin or a show).
func _enable_buttons() -> void:
	var on: bool = not _private and int(get_setting("overlay")) != 2
	for k in ["users", "chat", "anime", "tip"]:
		buttons[k].mouseEnabled = on
	for k in ["audio", "private", "cam"]:
		buttons[k].mouseEnabled = true


## A field of the overlay drawn as rich text (Flash's htmlText with several colours), in its place, its font.
func _rich(field) -> RichTextLabel:
	if field == null:
		return null
	var ctl = field.get("_control")
	if ctl is Control:
		ctl.visible = false
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.scroll_active = true
	r.scroll_following = true
	r.get_v_scroll_bar().modulate.a = 0.0
	var box: Rect2 = field.get("_box")
	r.position = box.position + Vector2(2, 2)
	r.size = box.size - Vector2(4, 4)
	var f = field.get("_font")
	var base := FontVariation.new()
	base.base_font = f if f is Font else ThemeDB.fallback_font
	base.fallbacks = [ThemeDB.fallback_font]
	var bold := base.duplicate() as FontVariation
	bold.variation_embolden = 0.8
	var size := int(round(float(field.get("_font_size"))))
	r.add_theme_font_override("normal_font", base)
	r.add_theme_font_override("bold_font", bold)
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size)
	r.add_theme_color_override("default_color", Color.hex((int(field.textColor) << 8) | 0xFF))
	field.add_child(r)
	return r


func _set_text(field, t: String) -> void:
	if field != null and _shown.get(field) != t:
		_shown[field] = t
		field.htmlText = t


func _update_title() -> void:
	_set_text(_f("titleBox"), "%s's Channel" % _html(_her_name()))


func _update_goal() -> void:
	var t := "<font color=\"#%s\">%s</font>" % [_goal_color, _goal_title]
	_set_text(_f("goalBox"), t)
	_set_text(_f("goalBoxMini"), t)
	_set_text(_f("tipBox"), str(_tip))
	_set_text(_f("tipGoal"), str(_goal))


func _her_name() -> String:
	var n: String = get_setting("channel_name")
	return n if n.strip_edges() != "" else g.characterControl.currentName


func _show_chat() -> void:
	if _chat_rich != null:
		_chat_rich.text = "\n".join(PackedStringArray(_lines))


func _show_tab(t: String) -> void:
	_tab = t
	if _f("chatui") != null:
		dopple.chatui.tabs1.visible = t == "chat"
	_vis("userBox", t == "user")
	_vis("chatBox", t == "chat")
	if t == "user" and _user_rich != null:   # (shuffled each time, she among them)
		var names: Array = texts.users.map(func(u): return _user_tag(u))
		names.append("[b][color=#FFD700]%s[/color][/b]" % _esc(_her_name()))
		names.shuffle()
		var out: Array = []
		for i in names.size():
			out.append("%d. %s" % [i + 1, names[i]])
		_user_rich.text = "\n".join(PackedStringArray(out))


func _toggle_audio() -> void:
	set_setting("sounds", not get_setting("sounds"))
	_vis("AudioOff", not get_setting("sounds"))
	_vis("AudioOn", get_setting("sounds"))


func _toggle_anime() -> void:
	var a = _f("anime")
	if a == null:
		return
	if a.currentFrame == 1:
		a.gotoAndStop(a.totalFrames)
	else:
		a.prevFrame()


## The private show (cam: cam-to-cam, a random viewer's cam): the overlay gives way to the show screen, the chat stops.
func _toggle_show(cam: bool) -> void:
	if cam:
		_cam = true
		showdisp.yourcam.gotoAndStop(randi_range(1, showdisp.yourcam.totalFrames))
	_private = dopple.visible
	dopple.visible = not _private
	showdisp.visible = _private
	if not _private:
		_cam = false
	showdisp.yourcam.visible = _private and _cam
	_end_typing()
	_enable_buttons()


# ---------------------------------------------------------------- the stream

func _tick() -> void:
	if dopple == null:
		if not _waiting and Flash.tick_count % 30 == 0:
			_try_load()
		return
	if not get_setting("on"):
		return
	_fit_layer()
	_update_stats()
	_chat_ms -= TICK_MS
	if _chat_ms <= 0.0:
		_chat()
	_fan_ms -= TICK_MS
	if _fan_ms <= 0.0:
		_fan_flash()
	if _facial_ticks > 0:
		_facial_ticks -= 1
	if _pop_ticks > 0:
		_pop_ticks -= 1
	_vis("brokebitchpop", _pop_ticks > 0)
	if _tipbox_ticks > 0:
		_tipbox_ticks -= 1
		if _tipbox_ticks == 0:
			_vis("tipbox", false)
	_dof()


## updateStat: his pleasure and her vigour in percent, the weights of the message kinds, the chat's pace, the
## counters; a new goal when he has finished again.
func _update_stats() -> void:
	var him = g.him
	var p: float = int(him.pleasure / (him.ejacPleasure / 0.97) * 10000) / 100.0
	if p >= 97:
		p += him.maxPleasureTimer / 20.0
	p_stat = minf(100.0, p)
	v_stat = minf(100.0, roundf(g.her.vigour / 1050.0 * 100.0))
	var w := {"gen": 0.6, "p": snappedf(p_stat / 100.0, 0.1), "v": snappedf(v_stat / 100.0, 0.1),
		"po": 1.0 if g.her.passedOut else 0.0, "cum": 1.0 if g.her.cumInMouth > 0 or _facial_ticks > 0 else 0.0,
		"pos": 0.4 if _position_type() >= 0 else 0.0}
	var total := 0.0
	for k in w:
		total += w[k]
	_weights = w
	_fever = 10000.0 if total <= 0.5 else 7000.0 if total < 1.0 else 4000.0 if total > 2.0 else 5000.0
	if _finishes < g.totalFinishes:
		_set_goal()
	_update_title()
	_set_text(_f("cumcounter"), str(_finishes))
	_set_text(_f("totaltip"), str(_total_tips))
	if _f("lovegauge") != null:
		dopple.lovegauge.lovemask.x = p_stat * 2.0


## The position's type (animtools': 0 oral, 1 tits, 2 vaginal, 3 anal, 4 other, 5 alternative), -1 without the
## positions extension.
func _position_type() -> int:
	var pe := Extensions.get_extension("positions")
	if pe == null or not pe.enabled:
		return -1
	var cur = pe.get("current")
	return 0 if cur == null else int(cur.values.get("positiontype", 0))


func _set_goal() -> void:
	_finishes = g.totalFinishes
	_goal_title = texts.titles.pick_random() if not texts.titles.is_empty() else ""
	_goal_color = TITLE_COLORS.pick_random()
	_goal = randi_range(300, 500)
	_tip = 0
	_new_tip = 0
	_tip_top = 15
	_update_goal()


func _fan_flash() -> void:
	if _f("fanclub") != null:
		dopple.fanclub.gotoAndPlay(1)
	var lo := maxi(35, _user_count - randi_range(1, 50))
	_user_count = randi_range(lo, _user_count + randi_range(1, 50))
	_set_text(_f("chatui").usercount if _f("chatui") != null else null, "USERS (%d)" % (_user_count if texts.users.size() >= 29 else texts.users.size() + 1))
	_fan_ms = 25000.0 + randf() * 100000.0


## chat: a tip when his pleasure passed the next mark, else a line from a viewer.
func _chat() -> void:
	if _private:
		_chat_ms = 2000.0 + randf() * _fever
		return
	if p_stat > _tip_top:
		_new_tip = randi_range(1, mini(310, 10 + _goal - _tip))
		_tip_top = mini(99, int(p_stat) + randi_range(10, 30))
		_tip += _new_tip
		_total_tips += _new_tip
		var who: Array = texts.users.pick_random()
		_lines.append("[b][color=#118C4F]☆☆☆%s has tipped %d☆☆☆[/color][/b]" % [_esc(who[0]), _new_tip])
		if _f("tipbox") != null:
			_set_text(dopple.tipbox.lasttipper, "%s has tipped %d" % [_html(who[0]), _new_tip])
		_update_goal()
		if int(get_setting("overlay")) in [1, 2]:
			_vis("tipbox", true)
			_tipbox_ticks = 105
		if get_setting("sounds"):
			var s = sounds["tipLg" if _new_tip > 201 else "tipSm" if _new_tip < 100 else "tipMd"]
			if s != null:
				s.play()
	else:
		var line := ""
		if randi_range(1, 100) <= 3 and not _oneliners.is_empty():
			line = _oneliners.pick_random()
			_oneliners.erase(line)
		else:
			line = _message()
		var mood := mood()
		line = texts.fill(line, _her_name(), mood.to_lower(), _finishes, _position_type())
		_lines.append("%s: %s" % [_user_tag(texts.users.pick_random()), _esc(line)])
	while _lines.size() > MAX_LINES:
		_lines.pop_front()
	_show_chat()
	_chat_ms = 500.0 + randf() * _fever


func _user_tag(u: Array) -> String:
	return "[b][color=#%s]%s[/color][/b]" % [USER_COLORS[clampi(u[1], 0, 3)], _esc(u[0])]


static func _esc(s: String) -> String:
	return s.replace("[", "[lb]")


## A name as text in a field's htmlText.
static func _html(s: String) -> String:
	return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


## A line of the kind the weights pick (general, pleasure, vigour, passed out, cum, position).
func _message() -> String:
	var r: float = randf() * float(_weights.values().reduce(func(a, b): return a + b, 0.0))
	var kind := "gen"
	for k in _weights:
		r -= _weights[k]
		if r < 0.0:
			kind = k
			break
	var L: Dictionary = texts.lists
	match kind:
		"p":
			return _pick(L["msgHighPleasure"] if p_stat >= 71 else L["msgMedPleasure"] if p_stat >= 30
				else L["msgLowPleasure"])
		"v":
			return _pick(L["msgLowVigor"] if v_stat <= 50 else L["msgHighVigor"])
		"po":
			return _pick(L["msgPassout"])
		"cum":
			return _pick(L["msgCumOnFace"] if _facial_ticks > 0 else L["msgCumInMouth"])
		"pos":
			var t := _position_type()
			return _pick(L[["msgPosOral", "msgPosTit", "msgPosVag", "msgPosAnal", "msgPosOther", "msgPosAlt"][clampi(t, 0, 5)]])
	return _general()


## getGenMessage: jokes once he has finished more than 10 times, her mood, held down, a hand job, or general.
func _general() -> String:
	var L: Dictionary = texts.lists
	if _finishes > 10 and randi_range(1, 100) < 15:
		return _pick(L["msgGenGoof2"] if _finishes > 49 else L["msgGenGoof1"])
	var m := mood()
	var grp := _mood_group(m)
	if randi_range(1, 100) < 19 and grp != "Normal":
		match grp:
			"Happy":
				return _pick(L["msgGenHappy"])
			"Angry":
				return _pick(L["msgGenAngry"])
			"Upset":
				return _pick(L["msgGenUpset"])
		return _pick(L["msgGenAhegao"] if m.to_lower() == "ahegao" else L["msgGenOther"])
	if randi_range(1, 100) < 15 and g.her.held:
		if randi_range(1, 100) < 80 and grp == "Ahegao":
			return _pick(L["msgHeldAhegao"])
		if randi_range(1, 100) < 80 and grp == "Angry":
			return _pick(L["msgHeldAngry"])
		return _pick(L["msgHeldGeneral"])
	var hj: bool = g.her.currentLeftArmPosition == 3 or g.her.currentRightArmPosition == 3
	if randi_range(1, 100) < 18 and hj:
		return _pick(L["msgHJM"])
	return _pick(L["msgGeneral"])


static func _mood_group(m: String) -> String:
	if m in ["Angry", "Disgusted", "Aggressive"]:
		return "Angry"
	if m in ["Happy", "Elated", "Excited"]:
		return "Happy"
	if m in ["Worried", "Frightened", "Upset", "Spent", "Depressed", "Nervous"]:
		return "Upset"
	if m in ["Ahegao", "Horny", "Overwhelmed", "Drugged", "Broken", "Tease"]:
		return "Ahegao"
	return "Normal"


## getComment: a random line, not the last one shown.
func _pick(list: Array) -> String:
	if list.is_empty():
		return "what?"
	var s: String = list.pick_random()
	for i in list.size() * 2:
		if s != _last_message:
			break
		s = list.pick_random()
	_last_message = s
	return s


## The mod's DOF mode: the background blurs more the closer the camera zooms in (from zoom 0.6).
func _dof() -> void:
	if not get_setting("dof"):
		return
	var z: float = g.sceneLayer.targetZoom
	var a := 0.0 if z < 0.6 else 1.0 + 10.0 * ((z - 0.6) / (1.4 - 0.6))
	# (also when something else set the background's filters and took the blur off)
	if absf(a - _blur) < 0.05 and (a <= 0.0 or g.bg.filters.has(_blur_filter)):
		return
	_blur = a
	_set_blur(a)


## The mod's background blur at `a` (0: none), kept apart from the background's other filters.
func _set_blur(a: float) -> void:
	if g.bg == null or (a <= 0.0 and _blur_filter == null):
		return
	var fs: Array = g.bg.filters.filter(func(f): return f != _blur_filter)
	_blur_filter = FlashFilter.blur(a, a, 2) if a > 0.0 else null
	if _blur_filter != null:
		fs.append(_blur_filter)
	g.bg.filters = fs   # direct: the mod's background blur (depth of field); the game has none of its own there
