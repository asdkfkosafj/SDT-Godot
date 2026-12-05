extends SDTExtension
## X-ray: while he is in her mouth, a cutaway of her mouth and throat shows his penis inside her. Nothing is drawn in
## advance (a Loader mod did this with drawn frames of one penis, and set his look to match them): the cutaway
## follows her lips and the live outline of her neck, and the penis inside is his own, from his offscreen render (any
## size, type or colour, lipstick and wetness included), bent along her throat.
##
## His penis is drawn whole into that render while the x-ray shows: the game's mask, which cuts off its far end when
## he is deep (so it never pokes out behind her head), becomes a cut where his penis's render is drawn on screen
## (FlashGroupProxy.set_cut), so the scene looks the same. The cut is on his penis's own group, so nothing else of him
## is cut (a knee a position lifts next to his penis).
##
## Stomach (its own switch): a cutaway of her stomach, in her torso (stomach_part.gd), drawn over her near arm, and
## while the mouth cutaway shows too, of the food pipe down to it from where her throat is closed below her mouth. What
## she swallows goes down to it (Her.gulp: what it took from her mouth), and so does his cum when he comes while she is
## held deep (Her.fillMouth while held: the game puts none in her mouth then, it goes down her throat); it fills up to
## Capacity and empties by Digest.
##
## Mouth: her mouth has its shape at rest, closed, and he pushes its walls out only where he touches them; below it
## her throat is closed by a ring, which opens round him and as she swallows. Cum in her mouth (Her.cumInMouth) lies in
## it as a pool down to that ring, its level sloshing as her head moves; when he comes in her mouth (Her.fillMouth), it
## comes out of his tip and falls into the pool; what she swallows goes down through the ring. While he holds the ring
## open (his tip past its middle), the pool runs down her throat round him: it leaves her mouth for the game too
## (Her.takeFromMouth) and goes down to her stomach. Keep mouth: the cutaway stays after he pulls out while there is
## cum in her mouth.

const MASK_SHOWS_ALL := {"x": -100.0, "scale": 4.0}   # the mask's rect then covers any penis length
const FADE_BASE := 8.0       # the length the cutaway fades in over behind her lips at Fade 0
const FADE_PER_STEP := 3.0   # and how much each step of Fade adds to it
# (a saved value no longer here, the old "When in use", reads as the first: the default)
const STOMACH_SHOW := ["When mouth is visible", "Always", "While he is in her mouth"]
const PER_FINISH := 35.0   # about what one finish in her mouth puts there (the game's units: one per spurt tick)
## How both parts (canvas groups) draw their image onto her, at their opacity: opacity x its colour + (1 - opacity^2)
## x what is under it (as it looked when the opacity was each layer's, before they were drawn as one image).
const CUTAWAY_SHADER := """shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;
uniform float opacity = 1.0;
void fragment() {
	vec4 c = textureLod(screen_texture, SCREEN_UV, 0.0);   // the group's image, premultiplied
	COLOR = vec4(c.rgb * opacity, c.a * opacity * opacity);
}
"""

var on := false
var stomach_on := false
var _view: FlashDisplayObject
var _view_script: GDScript
var _stomach_script: GDScript
var _stomach: FlashDisplayObject
var _in_mouth_before := 0   # cum in her mouth before a swallow
var _drained := 0.0         # taken from her mouth to run down her throat, not gone yet (the game counts whole units)
var _game_mask := {"x": -100.0, "scale": 1.0}   # what the game asked of the mask this tick
var _cut_grp: FlashGroupProxy = null   # the group that has the cut
var _lifted := false   # the mask was lifted this tick (the cut must hide the far end on screen)


func _init() -> void:
	title = "X-ray"
	description = "A cutaway of her mouth and throat that shows him inside her."


func _setup() -> void:
	setting("on", false, {"label": "X-ray", "desc": "While he is in her mouth, a cutaway of her mouth and throat "
		+ "shows him inside her."})
	setting("opacity", 0.8, {"label": "Opacity", "min": 0.1, "max": 1.0, "step": 0.01, "desc": "How strongly the "
		+ "cutaway shows over her."})
	setting("start", 20, {"label": "Start", "min": 0, "max": 100, "desc": "How far behind her lips the cutaway "
		+ "begins: nothing of it shows before that point."})
	setting("mouth_keep", true, {"label": "Keep mouth", "desc": "While cum is in her mouth, the cutaway stays after "
		+ "he pulls out, until she swallows it or it drools out."})
	setting("fade", 3, {"label": "Fade", "min": 0, "max": 100, "desc": "How far behind her lips the cutaway fades in: "
		+ "more brings it in more gradually from where it begins (Start)."})
	setting("stomach", true, {"label": "Stomach", "desc": "A cutaway of her stomach and of the pipe down to it from "
		+ "her throat."})
	setting("stomach_show", STOMACH_SHOW[0], {"label": "Show stomach", "options": STOMACH_SHOW, "desc": "When the "
		+ "stomach shows: while the x-ray of her mouth shows, always, or only while he is in her mouth."})
	setting("stomach_size", 150, {"label": "Stomach size", "min": 50, "max": 200, "desc": "How big the stomach is "
		+ "(percent)."})
	setting("stomach_capacity", 5, {"label": "Capacity", "min": 1, "max": 10, "desc": "About how many finishes it "
		+ "takes to fill her stomach."})
	setting("stomach_digest", 0, {"label": "Digest", "min": 0, "max": 100, "desc": "How fast her stomach empties: "
		+ "percent of a full stomach per minute (0: never)."})


func _enable() -> void:
	_view_script = load_script("xray_view.gd")
	_stomach_script = load_script("stomach_part.gd")
	on = get_setting("on")
	stomach_on = get_setting("stomach")
	menu_control("effects", "X-ray", MenuSchema.toggle("X-ray", "While he is in her mouth, a cutaway of her mouth "
		+ "and throat shows him inside her.", func(): return on, func(v): set_setting("on", v)))
	menu_control("effects", "X-ray", MenuSchema.setting_control(self, "opacity", {"wide": true}))
	menu_control("effects", "X-ray", MenuSchema.setting_control(self, "start", {"wide": true, "level": "detail"}))
	menu_control("effects", "X-ray", MenuSchema.setting_control(self, "fade", {"wide": true, "level": "detail"}))
	menu_control("effects", "X-ray", MenuSchema.setting_control(self, "mouth_keep", {"level": "detail"}))
	for k in ["stomach", "stomach_show"]:
		menu_control("effects", "X-ray", MenuSchema.setting_control(self, k, {} if k == "stomach" else {"level": "detail"}))
	for k in ["stomach_size", "stomach_capacity", "stomach_digest"]:
		menu_control("effects", "X-ray", MenuSchema.setting_control(self, k, {"wide": true, "level": "detail"}))
	on_key(0, func(): set_setting("on", not on), "X-ray on / off")
	on_key(0, func(): set_setting("stomach", not stomach_on), "X-ray stomach on / off", "stomach")
	modify(&"Him.penisMask", {"phase": Hooks.FINAL, "op": "fn", "fn": _mask})
	# her throat ring is where the view draws it (the condoms plugin's sack gets stuck behind it)
	modify(&"Her.throatRing", {"op": "fn", "fn": func(v, _her): return _view.ring_depth(v) if _view != null else v})
	hook_before(&"Her.gulp", func(_c): _in_mouth_before = g.her.cumInMouth)
	hook_after(&"Her.gulp", func(_c): _swallowed(_in_mouth_before - g.her.cumInMouth))
	hook_after(&"Her.fillMouth", func(c): _cum_in(c.args[0] if not c.args.is_empty() else false))
	on_late_tick(_tick)
	perf_tag(_perf_tag)


## For the log: which parts show ("x-ray", "x-ray+stomach", "stomach").
func _perf_tag() -> String:
	if _view == null:
		return ""
	var mouth: bool = _view.shown > 0.0
	var belly: bool = _stomach != null and _stomach.shown > 0.0
	return ("x-ray+stomach" if belly else "x-ray") if mouth else ("stomach" if belly else "")


func _disable() -> void:
	_clear_cut()
	_penis_group(false)
	for o in [_view, _stomach]:
		if o == null:
			continue
		if o._flash_parent != null:
			o._flash_parent.removeChild(o)
		Flash.dispose_later(o)   # (with its painters; the stomach's skeleton goes as it is freed)
	_view = null
	_stomach = null


func _setting_changed(key: String, value) -> void:
	if key == "on":
		on = value
	elif key == "stomach":
		stomach_on = value


## The game's mask stays where the game wants it, except while the x-ray shows (_tick sets the cut instead).
func _mask(m: Dictionary, _him) -> Dictionary:
	_game_mask = m
	_lifted = _showing()
	return MASK_SHOWS_ALL if _lifted else m


## A swallow of `units` goes down to her stomach.
func _swallowed(units: int) -> void:
	if units > 0 and stomach_on and _stomach != null:
		# from the back of the pool in her mouth, while the cutaway shows it
		_stomach.add_lump(float(units), _view.swallow_from() if _view != null and _view.shown > 0.0 else -1.0)


## He comes while she is held deep: it goes down her throat from his tip (not into her mouth). Else (a spurt tick into
## her mouth, not cum landing on it: `force`) it comes out of his tip into her mouth, while the cutaway shows him.
func _cum_in(force: bool) -> void:
	if g.her.held:
		if stomach_on and _stomach != null:
			_stomach.add_stream(_view._inside if _view.shown > 0.0 else -1.0, 1.0)
	elif not force and g.her.mouthFull and _showing():
		_view.add_shot()


## While he holds her throat open past the ring, what is in her mouth runs down round him (the view's drain): out of
## her mouth for the game too (whole units), and down the pipe from his tip into her stomach.
func _drain_down(her: Her) -> void:
	var dq: float = _view.drain() if _showing() else 0.0
	if dq > 0.0 and _drained < dq:
		_drained += her.takeFromMouth(ceili(dq - _drained))
	var q := minf(dq, _drained) if dq > 0.0 else _drained   # (when it stops, the rest goes down too)
	_drained -= q
	if q > 0.0 and stomach_on and _stomach != null:
		_stomach.add_stream(_view._inside if _view.shown > 0.0 else -1.0, q)


## For other plugins: the cutaway shows his penis now, from his render, with what is drawn on it in her mouth (the
## condoms plugin's sack there: hidden by her head, it need not be drawn while this is false).
func shows_penis() -> bool:
	return enabled and _view != null and _view.shown > 0.0 and _view._with_penis


## For other plugins: a condom's neck as the cutaway pulls it tight between his glans and where her ring holds its
## sack this tick ([penis-local x per sample, y of one side, y of the other]; [] while none shows): the condoms plugin
## draws its neck so (the cutaway bends what is drawn along him round her throat; it is straight in the picture).
func neck_shape() -> Array:
	return _view.neck_shape() if enabled and _view != null and _view.shown > 0.0 else []


## The cutaway shows with him in it (not her mouth alone, after he pulled out).
func _showing() -> bool:
	return _view != null and _view.shown > 0.0 and not _view.mouth_only


func _tick() -> void:
	var her: Her = g.her
	var him: Him = g.him
	if her == null or him == null:
		return
	if _view == null:
		if not on and not stomach_on:
			return
		_view = _view_script.new()
		_stomach = _stomach_script.new()
		var sh := Shader.new()
		sh.code = CUTAWAY_SHADER
		for o in [_view, _stomach]:
			var mat := ShaderMaterial.new()
			mat.shader = sh
			o.material = mat
		_view.attach_lower(_stomach)
		_place_view()
	_place_stomach()
	var in_mouth := her.mouthFull and not g.penisOut
	_view.opacity = get_setting("opacity")
	_view.start_len = float(get_setting("start"))
	_view.fade_len = FADE_BASE + FADE_PER_STEP * float(get_setting("fade"))
	var mouth_alone: bool = on and get_setting("mouth_keep") and her.cumInMouth > 0
	_view.update_shape(on and in_mouth, mouth_alone)
	_drain_down(her)
	_stomach.opacity = get_setting("opacity")
	_stomach.size = get_setting("stomach_size") / 100.0
	_stomach.fill_col = Color.hex((g.cumRGB << 8) | 0xFF)
	_stomach.capacity = PER_FINISH * float(get_setting("stomach_capacity"))
	_stomach.digest = _stomach.capacity * float(get_setting("stomach_digest")) / 100.0 / (60.0 * 30.0)
	var show: String = get_setting("stomach_show")
	var mouth_shows: bool = on and (in_mouth or mouth_alone)
	# the food pipe, from the stomach up to where her throat closes below her mouth, shows while both do
	_view.update_stomach(_stomach, stomach_on and (show == STOMACH_SHOW[1]
		or (show == STOMACH_SHOW[0] and mouth_shows) or (show == STOMACH_SHOW[2] and in_mouth)), mouth_shows)
	var cut := _showing() or _lifted
	if not cut:
		_clear_cut()   # (before his penis's group goes)
	_penis_group(cut)
	if cut:
		_set_cut()


var _grouped: FlashDisplayObject = null   # his penis clip while it has the blend this gives it
var _blend_before := "normal"


## While the cutaway shows his penis (and while the game's mask over it is lifted), his penis clip is a group of its
## own (Flash's "layer" blend: on screen it looks the same), so the view takes his penis from a render of it alone,
## not from his whole render (where what is behind his penis, such as a leg a position lifts next to it, would show at
## its sides), and the cut for the game's mask goes on it alone.
func _penis_group(on: bool) -> void:
	var pen: FlashDisplayObject = g.him.penis if on and g.him != null else null
	if pen == _grouped:
		return
	if _grouped != null and is_instance_valid(_grouped) and _grouped.blendMode == "layer":
		_grouped.blendMode = _blend_before   # direct: our own render setting on his penis clip, given back
	_grouped = null
	if pen != null and pen.blendMode == "normal":
		_blend_before = pen.blendMode
		pen.blendMode = "layer"   # direct: a render group for the view (looks the same on screen)
		_grouped = pen


## Where the cutaway goes in the display list: just above her torso, so it shows down into her chest (over her
## collar; under her ear, earrings, eyewear, the hair in front and her arms). Another host only changes this.
func _place_view() -> void:
	var her: Her = g.her
	her.addChildAt(_view, her.getChildIndex(her.torso) + 1)


## The stomach goes just above her near (right) arm, so the arm does not hide it: in the front layer, under the hair
## that hangs in front of her. Checked every tick (the layer's order may change). Its local space is hers (as the
## arm's), so its sizes match the throat part's.
func _place_stomach() -> void:
	var fore: FlashDisplayObject = g.her.rightForeArmContainer
	var layer = fore._flash_parent
	if layer == null:
		return
	var at: int = layer.getChildIndex(fore)
	var arm: FlashDisplayObject = g.her.rightArmContainer
	if arm._flash_parent == layer:
		at = maxi(at, layer.getChildIndex(arm))
	var placed := false
	if _stomach._flash_parent == layer:
		var i: int = layer.getChildIndex(_stomach)
		placed = i == at + 1
		if i < at:
			at -= 1
	if not placed:
		layer.addChildAt(_stomach, at + 1)
	_stomach.transform = layer.flash_global_transform().affine_inverse() * g.her.flash_global_transform()
	if not placed:   # no gliding in from where it was
		_stomach.reset_physics_interpolation()


## Hides on screen what the game's mask would have hidden of his penis: outside the mask's rect where the game put
## it. On his penis's own group; until that exists (its first frame), on his whole render, inside a band around his
## penis.
func _set_cut() -> void:
	var him: Him = g.him
	var pen: FlashDisplayObject = him.penis
	var mask: FlashDisplayObject = him.penisMask
	var mask_xf := Transform2D(0.0, Vector2(_game_mask.get("scale", 1.0), mask.scaleY), 0.0,
		Vector2(_game_mask["x"], mask.y))
	var pen_in_him: Transform2D = him.flash_global_transform().affine_inverse() * pen.flash_global_transform()
	var grp: FlashGroupProxy = FlashGroupProxy.of(pen) if _grouped == pen else null
	if grp != null and grp._obj == pen:
		_cut_on(grp)
		grp.set_cut(Transform2D.IDENTITY, Rect2(-1e6, -1e6, 2e6, 2e6), mask_xf.affine_inverse() * pen_in_him,
			FlashRectClip.rect_of(mask))
		return
	grp = FlashGroupProxy.of(him)
	if grp == null:
		return
	_cut_on(grp)
	grp.set_cut(pen_in_him.affine_inverse(), Rect2(-5000, -150, 5000, 300), mask_xf.affine_inverse(),
		FlashRectClip.rect_of(mask))


## The cut moves to `grp` (cleared where it was).
func _cut_on(grp: FlashGroupProxy) -> void:
	if _cut_grp != grp:
		_clear_cut()
		_cut_grp = grp


func _clear_cut() -> void:
	if _cut_grp != null and is_instance_valid(_cut_grp):
		_cut_grp.clear_cut()
	_cut_grp = null
