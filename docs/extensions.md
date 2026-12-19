# Extensions and plugins

The game code in `game/src` is a 1:1 port of the original ActionScript. Features that are not in the original
(reimplemented Loader mods, fixes, new options) are **extensions**, kept out of the ported classes:

- **Built-in extensions**: `game/src/ext/<name>/`, shipped with the game, each switched on or off in the options.
- **Plugins**: `Mods/Plugins/<name>/`, installed by the player; loaded automatically at startup, each can be
  switched off. The repo ships the plugins made for the port there (ports of Loader mods, the x-ray view, condoms:
  see the README's Plugins section); the rest of `Mods/` is the player's own and not tracked.

Both use the same API (`SDTExtension`). One switch, **Vanilla mode** (`--vanilla` on the command line), turns every
extension off and gives the original game.

Status: hooks, the extension base class, tick callbacks, events, settings, character code fields, controls in the
menu (with generated settings pages and the list of extensions), hotkeys, dialogue
triggers / variables and plugin loading exist.

Built in (one folder each in `game/src/ext`, its script's header says what it is): mostly reimplementations of the
Loader mod of that name, written from its documentation and behaviour, for example DialogueActions
(`dialogueactions`), moremoods (`moremoods`), MoreTriggers (`moretriggers`), ExtraMod (`extramod`), ExtraModHim
(`extramodhim`), animtools (`positions`, `bodycontact`), hairrgb (`hairrgb`), morecumspurts (`morecumspurts`).
Defaults are the original game's behaviour and look; the dialogue extensions add what dialogues use (triggers,
styles, line types).

## Writing an extension

```gdscript
extends SDTExtension

func _init() -> void:
	id = "example"            # unique, used for settings and file names
	title = "Example"
	default_enabled = false   # on or off until the player chooses

func _setup() -> void:        # declare settings; saved values are loaded afterwards
	setting("strength", 0.5, {"label": "Strength", "min": 0.0, "max": 1.0})

func _enable() -> void:       # register everything here
	on_tick(_tick)            # every game tick, before the game's own logic
	hook_after(&"Her.passOut", _passed_out)

func _disable() -> void:      # hooks and tick callbacks are removed automatically;
	pass                      # undo only what you changed in the game yourself

func _tick() -> void:
	pass

func _passed_out(call: Hooks.Call) -> void:
	print("she passed out, strength ", get_setting("strength"))
```

| Call | What it does |
|---|---|
| `on_tick(fn)` / `on_late_tick(fn)` | `fn()` every game tick (30 per second), before the game's tick / after the game's logic. Extensions run in load order. |
| `perf_tag(fn)` | For the log: `fn() -> String` gives a short tag ("x-ray") while something the extension draws shows, else "". PERF lines give the share of frames with each tag, HITCH lines the tags of that frame. Called once a frame: keep it cheap. |
| `hook_before(name, fn, priority, target)` / `hook_after(...)` | `fn(call)` around a game method, see Hooks below. |
| `setting(key, default, info)` | Declares a setting. Type from the default (bool, int, float, String, Color); `info`: `label`, `desc`, `min`, `max`, `step`, `options`, `names` (an int setting shown by name: the names of 0, 1, ...), `group` (a heading on the extension's settings page), `level` (`"detail"`: under the card's "Fine-tune" fold), `optout` (on a bool: `"new"` = the feature starts on for new characters, `"code"` = the character code keeps its state; shown in the one table of Mods › New characters and codes, not on the settings page) with `part` (which feature, when there are several). |
| `get_setting(key)` / `set_setting(key, value)` | Read / change (saved immediately, then `_setting_changed(key, value)` is called). |
| `data_dir()` | A folder for the extension's own files, next to the save files. |
| `on_event(name, fn)` | `fn(...)` when something happens; events are listed in `Extensions.EVENTS` (`mods_loaded`, `mood_changed`). |
| `mood()` | Her current mood, including extended moods (see Moods). |
| `charcode_field(key, get, set, reset, after_mods, saved_if)` | A field in the character code, see below. `saved_if`: a bool setting (`"optout": "code"`) that switches the field on and off at once. |
| `scope_if(key)` | A menu row's `scope` for a value saved with the character only while the bool setting `key` is on: the person mark follows the setting. |
| `on_dialogueactions(setup)` | Dialogue triggers and variables, see [Dialogue triggers](#dialogue-triggers). |
| `menu_control(section, group, spec)` | A control in the new in-game menu: `section` is `"her"`, `"clothes"`, `"him"`, `"scene"`, `"positions"` (shown while the positions extension is on; the game runs while it is open), `"behaviour"`, `"effects"`, `"dialogue"`, `"mods"`, `"characters"` (Codes and backups, opened from Her) or `"settings"` (or `"dev_tools"`, `"dev_info"`, `"dev_panel"`: the developer panel, shown only in Developer mode); `group` an existing group of it (e.g. `"Face"`, `"Makeup"`, `"Throat"`, `"Breath and passing out"`) or a new one (a new group goes to the page's end; use one only for three rows or more). `spec` is a control spec (`MenuWidgets`: `type` toggle / choice / slider / actions / ..., `label`, `tip`, `get` / `set`, optional `visible()` / `enabled()`, `wide`, `after` = the label of the row to follow instead of the group's end, `level` = `"detail"` to put it under the card's "Fine-tune" fold, `scope` = `"character"` when each character keeps the value: a small person mark, `swatch` = a color spec (or several) shown at the end of the label line, for a thing's colour on the same row); `MenuSchema.choice(...)` and friends build them. One thing done in two places (as in `"Deep throat and hilt"`) can share a row: `MenuSchema.pair(label, heads, cells)` puts two specs side by side under column names, with `MenuSchema.heads(heads)` (and `heads(heads, "detail")` for the Fine-tune fold) as the line that names the columns. Tagged with the extension's name in the menu; removed when the extension is disabled. Settings declared with `setting()` get a page of their own automatically. |
| `on_key(keycode, fn, label, id = "")` | `fn()` when a key is pressed during play (Flash key codes; not while typing). It is a rebindable action in Settings › Hotkeys: `keycode` is the default (`\| Hotkeys.SHIFT / CTRL / ALT` for a combination, 0 for none), `label` names it there, `id` (default: the label) keeps the player's key when the label changes. Keys several actions share are marked there; all of them run. |
| `drive_auto(fn)` / `stop_driving()` | Drives the auto mode, see [Running the scene](#running-the-scene). |

A list of mods with an on / off switch each (as ExtraMod's): `g.modCatalog.add_picker(key, mod_types)` in
`_enable` makes the catalog list (`remove_picker(key)` in `_disable`), then a `"custom"` spec whose `build` returns `ModSwitchList.build(key, on_toggle, empty_text,
ModSwitchList.page.bind(title, key, on_toggle, section))`; `on_toggle(on, entry)` puts the mod on or takes it off.
With more than 8 mods the row shows only those on, and "Choose…" opens the list page (folders, search, Move to).

A plugin that ports a Loader code mod and still needs the mod's file (its art; API version 5):
`g.modCatalog.port_code(mod_name)` in `_enable` (`mod_name`: the mod's own name, its package's `modName`) takes the
mod out of the code mod lists (off, if it was on), so its code does not run beside the plugin; `ported_file(mod_name)`
is the file once the mod scan has found it ("" until then: try again in a tick callback), for
`FlashSwfMod.load_mod(bytes, path)`; `unport_code(mod_name)` in `_disable` puts it back in the lists. The CamGurl
Live plugin (`Mods/Plugins/camgurl`) uses them, and reads the mod's default texts by running its code on stand-in
objects (`FlashAbc.run`). It also shows its options only once it has the mod: an extension overrides
`settings_shown() -> bool` to hide its settings page (and its Settings button and search results) while they could
do nothing, and calls `SDTMenu.controls_changed()` when the answer changes (also API version 5); its `menu_control`
rows it simply adds then.

Objects drawn as an offscreen group (Flash blend mode "layer", filters; him, for one) can be drawn again elsewhere:
`FlashGroupProxy.of(obj)` is the object's group (or null), `render_texture()` its render (premultiplied alpha) and
`render_rect()` the area of the object's local space it covers. A group that changes nothing on screen draws its
object directly, without a render; reading either one keeps the render live, every frame, until 30 ticks after the
last read. The first read from a group drawn directly gets an empty rect (and a texture not drawn yet): the render
resumes before the frame is drawn and the next read gets it, so read them every tick you use them. `set_cut(to_a, a, to_b, b)`
leaves out of the on-screen drawing what lies inside rect `a` and outside rect `b` (each in the space `to_a` / `to_b`
maps the object's local space to) while it stays in the render; `clear_cut()` undoes it. The x-ray plugin
(`Mods/Plugins/xray`) uses them to show his whole penis inside her (API version 2).

### Running the scene

An extension that plays the scene itself (a scripted scene, a language model) uses these (API version 3):

- `drive_auto(fn)`: while auto mode is on, `fn() -> Vector2` gives the point she aims at each tick (x: depth, 0 her
  lips at his tip .. 1.2 all the way; y: tilt), in place of the game's choice of modes: the mode timer, single
  actions and the mode changes on his climax and her lines stop; her release handling, the off tilt and the hand job
  mapping stay. It fades in from where she was over 20 ticks, also after `startAuto`. False if another extension
  drives already. `stop_driving()`, a driver whose object went, one that returns no `Vector2`, or the extension
  switched off hand back to the game's modes, which fade from where the driver left her. Inside `fn`:
  `g.automaticControl.mode(name)` is one of the game's modes as a Callable (`AutomaticControl.MODE_NAMES`; resolve
  it once, not every tick), `aim_to(x)` a move of your own that follows the modes' rules (away from his penis while
  it is out). After using `outsideLickBalls` (which holds the mouse down), call `g.her.movementRelease()`.
  An extension that also changes the auto mode or his arm puts them back with the value points `SaveData.autoMode` /
  `SaveData.himArmPos`, so the player's own choice is what is saved.
- The value point `Him.pleasureMax`: held below `ejacPleasure` he cannot cum (edging).
- The before-hook `DT.mousePressed` can stop a click in the scene; its release then does nothing there either.
  `SDTMenu.add_mouse_blocker(fn, owner)`: while `fn() -> bool` is true (the mouse is over the extension's own panel)
  the scene does not follow the mouse or take clicks, as with the menu; it goes with the extension's controls.
- `g.dialogueControl.runAction(name)` runs one of the game's word actions (`SWALLOW`, `COUGH`, `BLINK`, ...) now,
  outside a line; false when there is no such action. `wordAction(name)` gives `[action, extra pause]`.
- `g.dialogueControl.startSpeakingPhrase(line, state)` plays a `DialogueLine`; its before-hook (args `[line, state]`,
  `state` the line type it was chosen for, `""` when played directly) can stop any line, e.g. to keep her own
  dialogue silent; it then returns false and the line counts as not spoken.
- The built-in gaggeddialog's `muffle(line, strong)`, called before playing `line`: it is garbled while she is gagged
  or has him in her mouth, whatever the player's modes, and goes on with him in her mouth.

Settings and on/off choices are stored in `extensions.cfg` next to the save files. Test runs with `--save-dir` use
their own copy.

Tick time is measured per extension: it appears in `--profile` output and in the log's `HITCH` lines as
`ext:<id>.tick`.

## Plugins

A plugin is a folder in `Mods/Plugins/` with a `plugin.cfg` and a main script:

```ini
[plugin]
id="myplugin"                 ; unique; also the name of its settings section
name="My plugin"
author="me"
version="1"                   ; the plugin's own version
api_version=4                 ; the extension API it was written for (see below); missing = 1
main="plugin.gd"              ; extends SDTExtension
depends=["otherplugin"]       ; optional: loaded after these
enabled_by_default=true       ; optional
```

`api_version` is checked against the game's `Extensions.API_VERSION` and `Extensions.MIN_API_VERSION`. A plugin
that needs a newer API than the game has, or that was written for an API the game no longer supports, is not
loaded, and the Extensions list says why. The game raises `API_VERSION` when it adds to the API (hooks, value
points, `SDTExtension` calls): a plugin that uses an addition sets that number, so an older game refuses it instead
of failing during play. It raises `MIN_API_VERSION` when it changes or removes something plugins may rely on.
API 4 (the menu reorganisation) is also the oldest API the game loads (`MIN_API_VERSION` 4): the classic menu is
gone with all its names. Its hook points are named after the code that runs them now: `CharacterControl.shuffle`,
`CharacterCode.loadData`, `CharacterCode.savedArms`, `SDTMenu.closeMenu` (`InGameMenu.updateTabs` has no
successor). There is no `g.inGameMenu`: call the game object that owns the state (`CharacterControl`,
`CharacterCode`, `GameOptions`, `Her`, `Him`, `Dialogue`, `CharacterBackups`); the character list and store are
`g.characterList` and `g.characterStore`. Menu rows name the groups of the reorganised menu.

- Scripts are compiled from the folder at startup. They must not use `class_name`, and they load their other
  scripts with `load_script("other.gd")` and files with `file_path("art.png")` instead of `res://` paths.
- A plugin with errors is skipped; the rest of the game and the other plugins still load.
- If the game crashes or hangs while a plugin loads, that plugin is switched off at the next start.
- Errors during play are contained. The game notes which extension's code it is running (ticks, hooks, value
  points, events, keys, character code fields, settings, its menu widgets; `guarded(fn)` wraps any other callback
  the game's UI calls directly). A plugin whose code raises an error is switched off for the rest of the session,
  and the Extensions list shows the error with its file and line. The player's on/off choice is kept, so the plugin
  is tried again at the next start, or at once when they switch it on again. Its own `push_error()` lines and
  warnings do not count. Debug builds also find plugin code through the script backtrace (its own nodes and signals).
- Release builds report far fewer script errors: there are no null checks, so a call on `null` crashes the game,
  and an index out of range goes by silently. On Windows the native library notes which plugin was running when the
  game crashed (`SDTCrashNote`, file `extensions/crashed_plugin.txt` next to the save), and the next start switches
  that plugin off and says why. Test plugins in a debug build (the editor binary) to see their errors.
- Plugins can do anything a program can, as Loader mods could: only install plugins you trust.

`tests/plugins/example` is a small working plugin.

## Character code fields

The character code ("key:value;key:value...", used by saved characters and the Generate / Load box) can carry
extension fields, in the same form Loader mods used, so codes shared from the Loader keep working:

```gdscript
charcode_field("tongueLength",
	func(): return str(length),                    # value to write (null leaves the field out; no ";")
	func(value: String, load: CharCode.Load): length = float(value),
	func(load: CharCode.Load): length = 1.0)       # default, when a full code lacks the field
```

- The reset (default) runs only for a **full** character code. Costume-only loads, a mod's built-in character
  data and partial codes (35 or fewer ";"-separated parts, the Loader mods' rule) leave the current value alone.
  `load.kind` tells which one it is (`CharCode.Kind.FULL / PARTIAL / COSTUME / MOD_CHARDATA`).
- `after_mods = true` applies the field once the code's .swf mods have loaded (for values that refer to mod items).
- Fields nobody knows, from a disabled extension or a Loader mod the port does not have, are kept with the
  character and written back out, so saving never loses them.
- `CharacterCode.make()` gives the current character's code, `CharacterCode.apply(code)` loads one (and saves the
  character; `apply(code, false)` does not). After a code is applied the hook point `CharacterCode.loadData` runs (args: the
  code, costume only).

## Dialogue triggers

Triggers (`[NAME_arg1_arg2]` in dialogue lines) and variables (`*name*`, `"set"`, `"check"`) come from the built-in
DialogueActions. Extensions add their own inside `on_dialogueactions`:

```gdscript
func _enable() -> void:
	on_dialogueactions(func(da):
		da.register_trigger("WAVE", 1, func(args): print("wave ", args[0]))   # [WAVE_3]; -1 = any number of args
		da.vars.register("example.power", func(): return 5, func(v): print("set to ", v))
		da.vars.add_listener("myVar", func(old, new): print(old, " -> ", new)))
```

`setup(da)` runs when DialogueActions is on, and again whenever it is switched back on; everything it registered
is removed when the extension is disabled. Arguments are split at `_`, so variable names used as arguments cannot
contain `_`. Something registered later (e.g. from inside a trigger) goes in `da.run_addon(id, func(d): ...)` so
it is removed with the extension too.

`da.register_trigger(name, arg_count, fn, description)` takes an optional description of what the trigger does;
`da.triggers()` lists every registered trigger as `{name, args, description, owner}` (`owner` `""`: DialogueActions'
own), e.g. for a tool that offers them.

## Moods

The vanilla game has four moods (`Her.currentMood`). Extensions that add moods (moremoods adds 22) take over
`Her.setMood` with a before-hook, show the mood themselves, set a vanilla mood underneath and call
`Moods.set_extended(name)`; they declare their moods with `Moods.register(name, id)`.

Everyone else reads `mood()` (or `Moods.current()`): the extended mood while one is active, else the vanilla one.
The `mood_changed` event reports every change with the mood name.

## Her sounds

`SoundControl.SOUNDS` lists the game's sounds by kind (`"gag"`, `"normalBreath"`, ...), and `g.soundControl` has a list
of `FlashSound`s per kind (`grab` and `rub`: one sound). The built-in `voices` extension (a replacement of the Loader mod
audioreplacer, `Mods/Voices`, see the README) puts other sounds in those lists while the game runs, and a voice can have
fewer or more sounds of a kind than the game. So:

- Read the list when you play from it, and do not keep it. Never assume its length: `SoundControl.nth(list, i)` gives
  the sound at the game's place `i`, counted round when the list is shorter.
- `FlashSound.gain` makes every play of a sound louder or quieter, on top of the volume it is played with.
- A breath takes back `g.soundControl.breathScale` times the air it takes with the game's sounds (how long this voice's
  breaths last compared with the game's). After `SoundControl.newRandomBreath`, multiply what you add or take per breath
  by it.

## Arm positions

`Her.armPositions` starts with the game's five (Back, On Legs, On His Legs, Hand Job, Loose); extensions add more
with `Her.addArmPosition(name, left, right, id, spec)`, and `Her.removeArmPositions(id)` takes them out again (an arm
in one goes behind her back). `left` / `right` are `Callable(her)`s that set the arm up when she takes the position
(`her.leftArmIK.newTarget(point, space, true)`, `setEndRotationTarget`, layers, `her.leftHandClosed = true` for a
fist); an empty `Callable()` keeps the position out of that arm's list. `spec`: `"tap"` (false: that hand doesn't tap
him while she's held), `"slip"` (ticks the arm takes to drop when she passes out, default 15), `"pass_out"`
(`Callable(her, left)` run instead of the drop). The menu's Left arm / Right arm lists, the "arms:" character code
field and dialogue triggers use the names. `Her.armPositionsFor(left)`, `Her.armPositionAllowed(i, left)` and
`Her.stepArmPosition(from, dir, left)` list and step through the positions one arm can take. The armoverhaul plugin
(`Mods/Plugins/armoverhaul`) adds 11; the positions extension adds animtools' 7 and Custom while it is on.

## Body positions

The built-in `positions` extension (a reimplementation of animtools) reads body positions from animtools .txt files
in `Mods/Positions/` (subfolders are categories; the set the game comes with is in `Mods/Positions/animtools`) and
brings old files to the current format (animtools V40). A position runs as an animation of its own next to the
game's two: `AnimationControl.addAnimation(name, anim)` / `removeAnimation(name)` (removing the current one goes back
to the default; an added animation counts as style 1 for the menu, dialogue and save). A `MainAnimation` may also set
her torso IK's leg angle offset and end rotation (`torsoS2OffsetAng`, `torsoEndRotation`; NAN in the game's two).
A position also sets the camera (value points `SceneLayer.cameraAim` / `SceneLayer.rotation`), props (animtools'
furniture, a layer above the background given to the scene layer like the game's outside layers), gravity (strands and
hair fall to the screen's bottom: `StrandControl.gravityDirection`, `Rope.gravityOffset`), his right arm's
path (`HimMaleBody.armPoint` / `shoulderPoint` / `handRotation`), her left leg and breast behind him (moved into
layers at the bottom of the scene; the hook point `g.changeLayer` keeps the game from moving the leg back), her
arms, and him: turned round (his tween mirrored; his over layer and arm mirror with him, `IKController.parentRotation`
turns his feet against his unmirrored turn), his penis's angle offset or a steady penis (`Him.penisAngle`), his
spurts along his penis (`Him.spurtAngle`), behind her or in front (`g.penisInFront`, `g.updatePenisLayer()`), his body
hidden (the files with himhidden = 0). Non-oral positions close her mouth to him (`Her.mouthContact` false: no mouth
full, intro or deep throat; they keep their values; `Her.introRunning()` is false meanwhile, so no intro lines) and
keep her teeth from clenching.
While a position is shown her breath is louder with her mouth half open (`SoundControl.breathOpenness`), and
each position it loads starts or stops her masturbating (DialogueActions' `[MASTURBATE_ON]` / `[MASTURBATE_OFF]`, by
the file's DAhermasterbate). animtools' voices are not ported (its voice triggers are taken and do nothing).
While it is on, the extension adds animtools' 7 arm positions (Cupping Breast ... On Her Ass) and Custom to her
arm lists; `positions.arms.holds(left)` tells whether a position holds that arm in its pose now (code that moves her
arms by itself, like armoverhaul's dynamic arms, leaves it alone). A position is a temporary state: the options
save and the character code keep the player's zoom and arms (`SaveData.sceneZoom`, `CharacterCode.savedArms`), and
everything comes back when it ends. The menu's Positions page (its button only while the extension is on) shows the
positions by folder with their thumbnails (HimD / HerD folders = who leads, a filter; a Find field; a right-click makes
one a favourite, shown in a Favourites folder first, `positions.set_favourite(name, on)`, kept in port.cfg), the game's
default, Random (from all positions or the favourites: "Random picks from") and Rescan, and the last position name a
character code or dialogue asked for that is not there (`positions.missing`); hotkeys: F11 random, F10 reload the file, Page Down / Page Up the next / previous position in the folder.
`positions.request(name)` loads one with the transition (a dark fade that applies it at the darkest point, the
"Transition" setting; partial positions at once), as the page, the hotkeys and the dialogue triggers do;
`load_position(name)` at once. The Loader import also copies the Loader's positions (Settings/animtools_positions and
character folders' animtoolscharposition.txt) into `Mods/Positions/Imported`. Edit / New on the page open the position editor
(`positions.editor`): animtools' keys in folding cards, the open cards' points as handles on the scene (hold Ctrl and
drag; she keeps still meanwhile through `DT.mousePos`; the camera dot drags the whole scene, his shoulder dots move with
his body's height, an end hand angle turns her Custom hand along her stroke), undo, revert, and saving into `Mods/Positions/My positions`
with a 700x600 thumbnail of the scene (the shipped files are never written: saving one makes a copy).

The built-in `bodycontact` extension (animtools' body contact) runs while a non-oral position does (or an oral one with
pleasure from contact): his tip on her body (her breast, backside, back, chest, head, thigh, calf) is contact, which
gives him pleasure, her vigour (`Her.vigourGain`: the position's own instead of the game's), entry, exit and hilt
sounds, the mask over his penis inside her (`Him.penisMask`), his spurts kept inside her (`Him.cumCaught`), and her
resistance past the entry point (`Her.drag`), which wears down while he is in her and comes back while he is out.
Its "Sexual experience" setting picks animtools' preset for vaginal and anal positions (Average) or the file's own
values. Distances count in the scene at the position's own zoom. `bodycontact.contact`, `.depth` and
`.resistance_scaled()` tell where it is. It adds animtools' dialogue line types (bodyentered, bodyexited,
vigorousbodyexited, vigorousbodyexitedrelax, inbody, bodycontacthilt, bodycontactresistive, bodycontactloose,
bodycontactmovementvigour, bodycontactspaceheldpush, bodycontactspaceheldpushinhilt, cuminher; each also with a type
suffix such as `_anal`, which goes first) for the lines a dialogue has; holding the "Hold her" key while she resists
is animtools' space push. In non-oral positions auto mode goes by the contact (hook points `AutomaticControl.hiltMove`,
`tipHold`, `outsideLickBalls`, `oneDeep`, `adjustAim`; `AnimationControl.estimateTipPos` is where he met her).

Dialogues and codes (positions): `[ANIMTOOLS_<position>]` loads a position (folders as `_slash5C_`),
`[ANIMTOOLSRANDOM]` a random one; the variables `atv_active`, `atv_position(2)`, `atv_position_name`,
`atv_dominant(2)`, `atv_dominant_held(2)`, `atv_inbody`, `atv_inbodycontactloose`, `atv_curresist(2)`; the character
code fields `animtoolsPosition` and `animtoolsSexExperience`. After any code loads (hook point `CharacterCode.loadData`)
her arms go back to the position's.

## Hooks

GDScript cannot replace a method at runtime (the Loader's `lProxy` did this for Loader mods), so each game method
that an extension needs gets a hook point: two guarded blocks named after the original `Class.method`, marked
`# HOOK`. `grep -rn "# HOOK" game/src` lists them all. Hook points are added when an extension needs them.

`game/src/ext/hook_points.gd` lists every hook point and value point name; it is generated from the game's code by
`sh tools/gen_hook_points.sh` (rerun it after adding or removing a point; `tools/check_all.sh` reports when it is out
of date, and value points missing from the table below). `hook_before`, `hook_after` and `modify` warn once when a
name is not in that list, a typo or a point that no longer exists: the handler would never run. A plugin that runs
hook points or value points of its own declares their names first with `declare_hook_point(name)` /
`declare_value_point(name)`, so other plugins can use them without a warning.

```gdscript
func lookAt(target: Vector2) -> void:
	if Hooks.has(&"Her.lookAt"):                       # HOOK
		var h := Hooks.before(&"Her.lookAt", self, [target])
		if h.cancelled:
			return
		target = h.args[0]
	...original code, unchanged...
	if Hooks.has(&"Her.lookAt"):                       # HOOK
		Hooks.after(&"Her.lookAt", self, [target])
```

Handlers get a `Hooks.Call` with `name`, `obj` (the object whose method runs), `args`, `result` and `cancel(value)`
(and, once cancelled, `cancelled_by`: the owner of the handler that cancelled it, e.g. for logs):

- **Before-handlers** run in `priority` order (lower first, then registration order). They may change `call.args`,
  or call `call.cancel(value)`: the original method is skipped and returns `value`, and the remaining handlers
  (before and after) are skipped too.
- **After-handlers** see the method's return value in `call.result` and may replace it.
- While a hook's handlers run, the hook is inactive, so a handler can call the hooked method itself to run the
  original code.
- A handler registered with a `target` runs only for that object. A hook name covers every instance of the class.
- An unused hook point costs one dictionary lookup, so hooks are fine even in methods that run every tick.

## Value points

Hooks let an extension replace a method, so two extensions that both change, say, where she looks end up fighting:
the one that cancels the method wins and the other's code never runs. For her continuous behaviour (gaze, eyelids,
mouth...) the game code has **value points** instead: the place where it decides a *target* (where she wants to
look), before its own easing moves her towards it. Extensions add **modifiers** to the target; they all apply, in a
fixed order, and the easing keeps the motion smooth when one starts or ends.

```gdscript
# game code (one guarded line, marked # HOOK like hook points)
if Hooks.has_value(&"Her.lookTarget"):   # HOOK
	point = Hooks.value(&"Her.lookTarget", self, point)

# an extension
modify(&"Her.lookTarget", {"phase": Hooks.OVERRIDE, "op": "set", "value": g.her.eyesDown, "ms": 2000})
```

Modifiers apply phase by phase, each phase working on the result of the one before:

| Phase | For |
|---|---|
| `GENERATE` | replacing how the value is made (`op: "fn"`), e.g. a mood's own way of looking around |
| `MOOD` | ambient states: moods, settings |
| `OVERRIDE` | timed commands: dialogue triggers (manual control: a high `order`) |
| `CLAMP` | limits |
| `FINAL` | states that win over everything, e.g. passed out |

Within a phase: `fn` modifiers run in order, then the last `set` or `hold` replaces the value, then every `bias` is
added, then the clamps apply together (their ranges intersect). So the result never depends on the order inside a
phase, and the order between extensions is (phase, `order`, extension id, add order): never their load order.

A modifier is a Dictionary:

- `op`: `"set"` (`value`), `"bias"` (`value`, added), `"clamp"` (`min` / `max`, numbers only), `"hold"` (keeps the
  value it saw when it started applying), `"fn"` (`fn: Callable(value, obj) -> value`, for anything else)
- `phase` (default `MOOD`), `order` (default 0, a later one wins among `set`s)
- `when: Callable(obj) -> bool`: applies only while true (a `hold` captures again each time it starts applying)
- `ms`: lifetime in milliseconds of game time (counted down by each tick's length, so a paused game doesn't use it
  up and it lasts as long at any tick rate; default: until removed)

`modify()` returns an id for `Hooks.remove_modifier(id)` (`Hooks.has_modifier(id)`: still there, e.g. a timed one);
`unmodify(name)` removes the extension's own modifiers from one point (`unmodify()`: from all), e.g. when the setting
that added them is switched off; an extension's modifiers go by themselves when it is switched off. Values are numbers
or `Vector2` points (`Neck.band`: a Dictionary or `null`, changed with `op: "fn"`). Two extensions `set`ting different values in the same phase at the same time log a warning once.

The value points in the game, with the field that keeps the result for code that reads it:

| Point | Value | Result in |
|---|---|---|
| `Her.lookTarget` | the point she looks at (scene coordinates) | `her.lookPoint` |
| `Her.gazeAngle` | the angle her iris turns towards, before easing | `her.eyeMotion["target"]` |
| `Her.eyelidShock` | how shocked her eyes are (wider, smaller iris; the game's `shock()` sets 10-85, counting down) | `her.eyelidShock` |
| `Her.eyelidTarget` | the frame her eyelids ease towards while her eyes are open (not blinking, wincing, closed or passed out), after her movement, shock, cum and passing out terms; 2 open, 150 closed | `her.eyelidMotion["target"]` |
| `Her.irisScale` | how big her irises are (the game: 0.9 less a share of her eyelid frame and shock), every tick | `her.eye.ball.irisContainer.iris.scaleX` / `scaleY` |
| `Her.eyebrowFrame` | her eyebrows' frame (her eyelid frame, plus a waggle's offsets), every tick | `her.rightEyebrow` frames |
| `Her.angryEyebrows` | whether her eyebrows take the angry shape (the angry mood), every tick | the eyebrow tweens |
| `Her.upperEyelid` | the upper eyelid's frame (2 open, 150 closed, up to 200 squeezed shut) | `her.upperLid` |
| `Her.lowerEyelid` | the lower eyelid's frame (asked after the upper) | `her.lowerLid` |
| `Her.jawAngle` | her jaw's angle this tick, after the game's easing (`Her.closedJawAngle` -12: closed, higher: open); lips, cheeks and `g.herMouthOpeness` follow it | `her.head.jaw.rotation_degrees` |
| `Her.swallowSpeed` | how fast a swallow plays (1; the four phases' lengths are divided by it, at least a tick apart), asked when it starts | `her.swallowSequence` |
| `Her.swallowWince` | whether she squints around the swallow (true) | |
| `Her.swallowAmount` | how much one swallow takes from her mouth (5-9 at random; never more than there is) | `her.cumInMouth` |
| `Her.targetPhoneme` | the mouth shape a spoken word aims for (its phoneme: `{name, upperLip, lowerLip, jaw}`; return a new one); the word's "L" tongue flick plays only with the word's own shape | `her.targetPhoneme` |
| `Her.speakingMouth` | her mouth's target as she starts or stops speaking (the same Dictionary; `her.speaking` is still the old state) | `her.targetPhoneme` |
| `Her.mouthContact` | whether his tip can reach her mouth at all (true), each movement check; false: it counts as outside her lips (no mouth full, intro, deep throat, gag or nose squash), as in non-oral body positions | |
| `Her.clenchTime` | how long she keeps her teeth clenched, ticks (the game: 60..179 at random) | `her.clenchedTeethTime` |
| `Her.clenchTaps` | whether she taps him as she clenches her teeth (true) | |
| `Her.teethClosing` | whether her clenched teeth close further this tick (true; false holds them where they are) | `her.clenchTeethRatio` |
| `Her.shockFade` | how much her eyes' shock (`her.eyelidMotion["shock"]`, set by `Her.shock`) eases this tick (1), while it is above 0 | `her.eyelidMotion["shock"]` |
| `HerPenisControl.throughClothes` | whether her penis sticks out through her clothes (false: under them it lies against her body); after changing its modifiers call `g.her._penisControl.clothingChanged()` | `her._penisControl.wearingNone` |
| `HerPenisControl.restAngle` | the angle her penis swings back to while it moves freely (0; positive: down) | `her._penisControl.penisContainer.rotation_degrees` |
| `HerPenisControl.minAngle` | the furthest her penis rises while it moves freely (-24) | |
| `Her.breathMax` | how much breath she has (50), once per tick; a change keeps how much of it is used. After changing its modifiers, `g.resolveBreath()` applies them at once | `g.breathLevelMax` |
| `Her.outOfBreathPoint` | past this she is out of breath (half of `Her.breathMax`), right after it | `g.outOfBreathPoint` |
| `Her.passOutMax` | how long she lasts with no air before passing out (40), right after it; a change keeps how close she is | `her.passOutMax` |
| `Her.mouthOpenness` | how open her mouth counts as (0..1, from her jaw) for her breath's volume, the breath mist and drool, every tick | `g.herMouthOpeness` |
| `Her.blushEffects` | with Dynamic blushing on: the sum of what makes her blush this tick, before her blush factor and the cap (the spankanywhere plugin adds its spank blush here) | `her.blush.alpha` |
| `Her.blushAlpha` | how much her blush shows, every tick while it has modifiers (her blush colour's alpha; Dynamic blushing sets its own in the `GENERATE` phase) | `her.blush.alpha` |
| `Her.highlightsAlpha` | how much the highlights in her eyes show, every tick while it has modifiers (the art's own alpha) | `her.eye.ball.highlights.alpha` |
| `Her.mouthShape` | the shape her mouth shows: a face frame (`"Normal"`, `"Angry"`, `"Ahegao"`, ...; her mood's, set with `her.setMouthShape()`, which extended moods use too), every tick while it has modifiers; angry lips only while it shows `"Angry"` | `her.mouthShape` |
| `Her.lowerEyelidSquint` | how far her (moremoods) mood's squint tilts the mascara under her eyes (the mood's level, 10-25) | |
| `Tears.lowerMascaraTop` | the first row of the mascara band drawn under her eyes as she winces (0; higher: a thinner band) | |
| `Her.biteRarity` | how rarely she bites (moremoods' "How rarely she bites"; higher: rarer) | |
| `CharacterControl.skinSaturation` | how much of her skin's colour saturation shows (1), when her skin filter is made: after changing its modifiers call `g.characterControl.updateSkinHSL()` | her skin filters |
| `Her.wakeShock` | how shocked her eyes are as she wakes (85, then counting down) | `her.eyelidMotion["shock"]` |
| `Her.wakeGaze` | the angle her eyes start from as she wakes (20; higher: rolled from further below) | `her.eyeMotion["ang"]` |
| `Her.blinks` | whether a due blink happens (true; false: the next try after a normal wait); not asked for a quick second blink | |
| `Her.quickBlink` | the chance that a quick second blink follows this one (0.2) | `her.blinkTime` |
| `Her.winceTime` | how long her eyes squint in a wince, ticks (5; 0: no squint, the wince's tears still come) | `her.winceTimer` |
| `Her.coughDue` | whether a cough that is due while he holds her happens (true; false: she waits as long as after a cough) | `her.nextCoughTime` |
| `Her.coughForce` / `Her.openCoughForce` | how hard a cough / an open-mouthed cough is as it starts (0.5..2 / 0.25..1.25 at random; it eases off by itself) | `her.coughFactor` |
| `BreastController.kick` | how much a push (a cough, a spank, a dialogue trigger) speeds a breast up | |
| `BreastController.firmness` | how firmly a breast springs back (0.2 + (60 - her breast size) x 0.01, at least 0.2; 0.1 more with a top on), when her breast size or top changes | `BreastController._breastFirmness` |
| `BreastController.push` | the force her movement gives a breast this tick | |
| `BreastController.damping` | how much of its speed a breast keeps this tick (0.7; up to 0.1 more at random) | |
| `SoundControl.herSoundVolume` | the volume of her cough, open cough, gag or pass-out sound as it starts; `soundControl.herSound` says which (`&"cough"`, `&"openCough"`, `&"gag"`, `&"passOut"`) | |
| `IKController.tapPower` | how hard a tap of her hand is (its multiplier x `maxTapPower`; the grab sound's volume stays the multiplier) | `ik.tapPower` |
| `IKController.tapSpeed` | how fast that tap starts (-6 x its power) | `ik.tapSpeed` |
| `Him.penisTiltTarget` | the angle his penis eases towards (bukkake mode's mouse aim and her push already in), before easing | `him.penisTiltTarget` |
| `AnimationControl.estimateTipPos` | her position where his tip meets her (the game: estimated from the animation), for auto mode and her mouth's limits; body contact: where he met her body | `her.currentPenisTipPos` |
| `Him.spurtAngle` | the way the current spurt shoots (rad, scene space; the game: the spurt's random angle, -3.3..-2.5), each link of it; body positions: along his penis, with part of the random spread | `him.randomSpurtAngle` keeps the game's |
| `Him.penisAngle` | his penis's angle this tick, after easing and the game's -10..25 limits (`him.penisTilt`: the eased angle before them) | `him.penis.rotation_degrees` |
| `Him.penisMask` | the mask that hides his penis inside her mouth, every tick: `{x, scale}` (the game's x: -100 + his depth x 200 in her mouth, -100 hides it all; scale 1) | `him.penisMask` |
| `Him.mouthSmoothing` | how much her mouth holds his penis's tilt while he is in it (0..1, the game's rises by 0.4 a tick) | `him.mouthConstraintSmoothing` |
| `Him.cumCaught` | whether this link of a spurt stays in (a condom: `false` in the game), once per link (every `linkFreq` ticks while he spurts): a caught link makes no strand and does not fill her mouth; the cum sound (the in-mouth one) and her reactions stay, and the hook point `Him.catchCum` (after, args `[mass]`: what the strand link would weigh, 0.3-0.7; one load is 15-25 of mass) reports it | |
| `Him.tipExtra` | what sits on his tip past its point: `[]`, or circles `{x, y, r}` in penis-local units, optional `grip: true` where her throat ring grips it (a condom's neck), or one `art: true` entry `{x, y, r: 0, art, top, bot}` with the outline of what lies on his glans (`top`, `bot`: its two sides up to the tip point, PackedVector2Array, penis-local), which the x-ray pulls a gripped neck round (`Him.tipExtra()`; the x-ray view draws them with him and opens her throat round them); the condoms plugin's full tip in her mouth | |
| `Him.ballScale` | his balls' scale (his ball size), when it is set: after changing its modifiers call `g.him.updateBalls()` | `him.balls.scaleX` / `scaleY` |
| `Him.ballsOffset` | how far his balls sit from their place in the art (`him.ballsHome`; `Vector2.ZERO`), when his ball size is set: `g.him.updateBalls()` as above | `him.balls.x` / `y` |
| `DT.mousePos` | the screen point the mouse steers her (and him) by this tick, before the game maps it to her position (`dt.currentMousePos`: the mouse, held while Shift is down); a fixed value holds her still while the mouse does something else (the condoms plugin aims his arm with it). Not in auto mode | `dt.currentMousePos` |
| `HimMaleBody.leftHand` | where his loose left hand goes this tick (his male body, in his coordinates; the game's spring towards `leftArmDefaultPoint` (65, 720) already in): a changed value puts his hand there and stops the spring's motion, so his hand swings back from there once the value is left alone (the condoms plugin takes the condom off with it) | `body.leftArmTarget` |
| `Her.pullOff` | how hard she pulls back off him and its power, every tick after the game's update: `{pull, power}` (`her.pullOff`, `her.pullOffPower["current"]`; return a new one) | `her.pullOff` |
| `Her.pullOffPower` | how hard she pulls back off him while he holds her deep: `{start, increase, max}` (0.001, 0.00005, 0.008; return a changed copy), every tick held and when he lets go | `her.pullOffPower["current"]` |
| `Her.passOutGain` | how much closer to passing out she gets per tick with no air left (0.05) | `her.passOutFactor` |
| `Her.passOutRecovery` | how much of that she gets back per tick while she breathes (0.5); 0 keeps her out | `her.passOutFactor` |
| `Her.resistance` | what holds him back as he pushes in, per tick (`checkPosition`'s throat resistance zones) | (subtracted from her speed) |
| `Her.limpResistance` | the same while she is passed out (0: the game holds nothing then) | (subtracted from her speed) |
| `Her.pushBack` | how far her head is pushed back off him this tick (0), before the `minPos`/`maxPos` clamp | `her.pos` |
| `Her.vigourGain` | how much her vigour grows this tick (the game: her movement, a fifth of it with his penis out), before its decay and limits | `her.vigour` |
| `Her.drag` | how much her head is slowed this tick (0; subtracted from her speed before friction, positive: away from him), e.g. her arms resisting | `her.speed` |
| `Her.holdOut` | the share of her head's motion away from him held back this tick (0..1; 0): her speed after `Her.drag`, her resistance and her pull-off, and `Her.pushBack`; whatever moves her out (the condoms plugin's sack stuck behind her throat ring) | `her.speed` |
| `Her.tremble` | how much her head trembles on him this tick (0; along him, in her position's units, `her.pos`): an offset that turns round every tick and does not add up, not held back by `Her.holdOut` (the condoms plugin: her trembling as the stuck sack gets close to popping out) | `her.pos` |
| `Her.throatRing` | how deep in her her throat ring is, as `her.penisInMouthDist` (`Her.throatRing()`; the game has none: `Her.THROAT_RING`, 120); the x-ray view sets where it draws it while it shows; the condoms plugin's sack gets stuck behind it | |
| `Her.passOutExtra` | how much closer to passing out she gets this tick on top of the game's own (0), with or without air, while she is awake | `her.passOutFactor` |
| `Scene.backgroundBrightness` | how bright the background is (1; its colour multipliers), every tick while it has modifiers | `g.bg.colorTransform` |
| `Neck.depth` | how deep the throat bulge sits (his depth / 400) | `neck.lastDepth` |
| `Neck.throatBulge` | how much her throat bulges (her throat bulge setting) | |
| `Neck.swallowScale` | how a swallow pushes her neck out, while she swallows (`Vector2(0.8, 0.5)`: out, down) | |
| `Neck.bulgeCap` | the most the bulge pushes the neck out, px (35); throatcumbulge's "Neck follows his size" scales it with his width | |
| `Neck.bumps` | swallow lumps held in her throat, asked once per render: `[]`, or `{at, size}` each (`at`: where along the front of her neck, as `Neck.depth`; `size`: as `neck.swallowSize`, 10 for a swallow): the swallow's own lump (`Neck.lump`, pushed by `Neck.swallowScale`), before `Neck.band`; the condoms plugin's cum in her throat | `neck.renderedPoints` |
| `SceneLayer.cameraAim` | where the camera puts the scene's origin on the screen (`Vector2`; the game: from the zoom, mirrored), whenever the camera updates (zoom, mirror); body positions aim at their own camera and zoom point | `sceneLayer.camera` |
| `SceneLayer.rotation` | the scene's rotation in degrees (0), set on the scene layer and its outside layers (back, front, strands, cum, props) whenever the camera updates | `sceneLayer.rotation_degrees` |
| `StrandControl.gravityDirection` | the way spit, drool and cum strands fall (`Vector2`, scene space; the game: `(0, 1)`), each strand tick; the strands die past the screen's bottom edge that way; body positions with turned gravity make it the screen's bottom | |
| `Rope.gravityOffset` | the angle a hanging hair strand falls at, off straight down in scene space (degrees; the game: the hair's own `gOffset`), each rope tick; the rope is the object (also the dynamic hair extension's ropes); body positions with turned hair gravity turn it with the scene | `rope.gravityDirection` |
| `SaveData.autoMode` | the auto mode the options save keeps (`g.autoMode`, 0..3); an extension driving keeps the player's | |
| `SaveData.himArmPos` | his arm position the options save keeps (`him.currentArmPosition`); an extension driving keeps the player's | |
| `Him.pleasureMax` | the most pleasure he can have (`ejacPleasure` + 6); held below `ejacPleasure` he cannot cum (no pulse, whiteout or pre-cum wait), also when something sets his pleasure directly | `him.pleasure` |
| `SaveData.sceneZoom` | the zoom the options save keeps (`g.sceneZoom`); a temporary zoom (a body position's) keeps the player's | |
| `IKController.parentRotation` | the rotation (rad) an IK's end joint turns against (its chain's parent's: his legs' him), every IK update; the IK is the object (body positions: his turn before a mirror, so his feet stay right when he is turned round) | |
| `g.penisInFront` | whether he draws in front of her (the game: while his penis is out of her mouth), when his penis goes in or out and on `g.updatePenisLayer()`; body positions keep him behind her or in front | `him.parent` |
| `IKController.endLimit` | how far an IK's end joint (her foot, her hands, his hands) may turn either way (1.22 rad; `INF`: no limit), every IK update; the IK is the object (body positions lift it for her leg and hands by file version) | `ik.s3Ang` |
| `HimMaleBody.armPoint` | where his right hand goes this tick (his male body, in his arm container's coordinates; the game's: by her head), before his arm's IK | `arm.x` / `arm.y` |
| `HimMaleBody.shoulderPoint` | the point his right arm's IK aims his shoulder at this tick (his coordinates) | `body.shoulderPoint` |
| `HimMaleBody.handRotation` | his right hand's angle on his arm (degrees; the game's: along her head), while his hands are on | `arm.hand.rotation_degrees` |
| `CharacterCode.savedArms` | her arms the character code saves (`[left, right]` names; the game's: her current ones); a temporary pose (a body position's) keeps the player's | |
| `SoundControl.breathOpenness` | how much her open mouth makes each new breath sound loud (the game: her mouth's openness, at least 0.4); body positions raise it with a half open mouth | `soundControl.currentBreathVolume` |
| `Neck.band` | a band that holds the front of her neck in, asked once per render: `null`, or `{top, bottom, inside, soft}` (edges as depth along the front, px her neck may push out between them, depth over which that blends into the free bulge past each edge); a second holder returns `Neck.narrower(value, its own)` | `neck.renderedPoints` |

`Hooks.explain(name)` returns the last evaluation step by step (recording starts with the first call),
`Hooks.value_points()` lists the points with modifiers. A value point without modifiers costs one dictionary lookup.

Rule: for behaviour that has value points, change the targets through modifiers; do not cancel the method. One-off
actions (a blink, a cough) keep their before-hooks, which may cancel (veto) them. Code that writes a target field
directly (an older plugin) still works, as part of the game's base value: modifiers apply on top of it.

## Painting onto her skin

A plugin can lay a texture over her skin that every shape under a display object composites onto its own pixels
with hardlight, clipped to each shape and moving with it, under her clothes (spankanywhere's marks):
`obj.paint = texture` (null: none) and `obj.paint_transform` (stage coordinates -> the texture's UV; update it each
tick if the texture follows the screen). The nearest object's paint applies, only to shapes drawn with normal blend
and no colour matrix filter. Draw the texture into a `SubViewport` and pass it to `Flash.draw_early(vp)` so masked
and grouped parts show this tick's paint, not last tick's.

## Testing

`tools/regress.sh` runs the game scenarios in Vanilla mode (their reference dumps must not change because of an
extension), plus `game/debug/ext_checks.gd`, which tests the hook system, the extension lifecycle, tick order and
settings.

`tools/check_plugin_writes.sh` (also run by `tools/check_all.sh`, on `Mods/Plugins` and the built-in extensions in
`game/src/ext`) lists the lines that write the game's state directly (`her.x = ...`, `g.her.x *= ...`). Change it through a value point (add one to the game code if it
is missing) or the game's own methods; a write that is meant, such as an event's one-off push, gets the comment
`# direct: <why>` on its line.
