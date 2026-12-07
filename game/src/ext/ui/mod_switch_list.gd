class_name ModSwitchList
extends RefCounted
## Port extension: a new-menu control listing the mods of one mod catalog list (ModCatalog.add_picker), each with an
## on / off switch, so several can be on at once (ExtraMod's face mods, ExtraModHim's body mods).
## on_toggle(on: bool, entry) applies or removes the mod; the list then saves her, as the game does after every change
## in its menus (the mods she wears are part of her character, restored at the next start).


## A "custom" control spec's build(): the list, refreshed while the menu is open. page(): a ModPickList config, for
## the "Open list" button under the rows (the list with search and folders) and the rows' right-click menu (Move to).
static func build(list_key: String, on_toggle: Callable, empty_text := "None found in Mods/Clothing.",
		page := Callable()) -> Control:
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 3)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	outer.add_child(box)
	if page.is_valid():
		var b := Button.new()
		b.text = "Open list ›"
		b.tooltip_text = "All of them with a search and their folders. Right-click a mod or a folder to move it to another list."
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_SHRINK_END
		b.pressed.connect(func(): ModPickList.open(page.call()))
		outer.add_child(b)
	outer.set_meta("refresh", _refresh.bind(box, list_key, on_toggle, empty_text))
	_refresh(box, list_key, on_toggle, empty_text)
	return outer


static func _refresh(box: VBoxContainer, list_key: String, on_toggle: Callable, empty_text: String) -> void:
	var cat = g.modCatalog
	var list: Array = cat.picker_entries.get(list_key, []) if cat != null else []
	var sig := "%d|%d" % [list.size(), cat.moves_serial if cat != null else 0]
	if box.get_meta("sig", "") != sig:
		box.set_meta("sig", sig)
		for ch in box.get_children():
			ch.queue_free()
			box.remove_child(ch)
		if list.is_empty():
			var l := Label.new()
			l.text = empty_text
			l.add_theme_color_override("font_color", MenuTheme.MUTED)
			box.add_child(l)
		for e in list:   # a row like the menu's own switches: the mod's name, then its switch
			var row := HBoxContainer.new()
			var l := Label.new()
			l.text = e["title"]
			l.clip_text = true
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var b := CheckButton.new()
			b.focus_mode = Control.FOCUS_NONE
			b.toggled.connect(func(on: bool): on_toggle.call(on, e); g.saveData.saveCharData())
			row.mouse_filter = Control.MOUSE_FILTER_PASS
			row.gui_input.connect(func(ev: InputEvent):   # right-click: the mod's menu (Move to)
				if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
					var on: bool = g.modCatalog.is_applied(e)
					ModPickList.entry_menu(e, func(): on_toggle.call(not g.modCatalog.is_applied(e), e); g.saveData.saveCharData(),
						on, true, null)
					row.accept_event())
			l.mouse_filter = Control.MOUSE_FILTER_PASS
			row.add_child(l)
			row.add_child(b)
			row.set_meta("switch", b)
			row.set_meta("label", l)
			box.add_child(row)
	var conv: bool = cat != null and cat.has_converting()
	for i in list.size():
		var row := box.get_child(i)
		var b: CheckButton = row.get_meta("switch")
		b.set_pressed_no_signal(cat.is_applied(list[i]))
		if conv or box.get_meta("conv", false):   # a mod put on that waits for its conversion
			var l: Label = row.get_meta("label")
			var want: String = list[i]["title"] + ("  · converting…" if conv and cat.is_converting(list[i]) else "")
			if l.text != want:
				l.text = want
	box.set_meta("conv", conv)
