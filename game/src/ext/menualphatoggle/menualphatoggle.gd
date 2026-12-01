extends SDTExtension
## Built-in reimplementation of the Loader mod menualphatoggle (sby, V2): a see-through menu, to watch her while
## changing things: Settings > Menu (the panel's background at 25%, the mod's value; its option boxes and text stay
## solid, readable over the game). Off by default; unlike the mod's button it is remembered.

const BACKGROUND_ALPHA := 0.25


func _init() -> void:
	id = "menualphatoggle"
	title = "menualphatoggle"
	description = "menualphatoggle (sby): a see-through menu (Settings > Menu)."
	default_enabled = true


func _setup() -> void:
	setting("see_through", false, {"label": "See-through menu", "desc": "The menu lets you see the game behind it."})


func _enable() -> void:
	menu_control("settings", "Menu", MenuSchema.setting_control(self, "see_through"))
	_apply(get_setting("see_through"))


func _disable() -> void:
	_apply(false)


func _setting_changed(_key: String, _value) -> void:
	_apply(get_setting("see_through"))


func _apply(on: bool) -> void:
	var m = SDTMenu.instance
	if m != null:
		m.set_see_through(on, BACKGROUND_ALPHA)
