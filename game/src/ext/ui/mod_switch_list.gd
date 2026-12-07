class_name ModSwitchList
extends RefCounted
## Port extension: a new-menu control listing the mods of one mod catalog list (ModCatalog.add_picker), each with an
## on / off switch, so several can be on at once (ExtraMod's face mods, ExtraModHim's body mods).
## on_toggle(on: bool, entry) applies or removes the mod; the list then saves her, as the game does after every change
## in its menus (the mods she wears are part of her character, restored at the next start).
##
## A list with more than COMPACT_AT mods and a page shows only the mods that are on, then "Choose… (n)": the page
## (ModPickList) has all of them in their folders, with a search.

const COMPACT_AT := 8


## A "custom" control spec's build(): the list, refreshed while the menu is open. page(): a ModPickList config, for
## the button under the rows (the list with search and folders) and the rows' right-click menu (Move to); page() makes
## one for an on / off list.
static func build(list_key: String, on_toggle: Callable, empty_text := "None found in Mods/Clothing.",
		page := Callable()) -> Control:
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 3)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	outer.add_child(box)
	var b: Button = null
	if page.is_valid():
		b = Button.new()
		b.text = "Open list ›"
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_SHRINK_END
		b.pressed.connect(func(): ModPickList.open(page.call()))
		outer.add_child(b)
	outer.set_meta("refresh", _refresh.bind(box, b, list_key, on_toggle, empty_text))
	_refresh(box, b, list_key, on_toggle, empty_text)
	return outer


## The ModPickList config of an on / off list (for build's page, bound: ModSwitchList.page.bind(...)). back: the
## section the list page goes back to when it was not opened from a section (from the menu's search).
static func page(title: String, list_key: String, on_toggle: Callable, back := "her") -> Dictionary:
	return {"title": title, "parent": MenuSchema._list_parent(back),
		"entries": func(): return g.modCatalog.picker_entries.get(list_key, []) if g.modCatalog else [],
		"toggle": on_toggle}


static func _refresh(box: VBoxContainer, button: Button, list_key: String, on_toggle: Callable, empty_text: String) -> void:
	var cat = g.modCatalog
	var list: Array = cat.picker_entries.get(list_key, []) if cat != null else []
	var compact := button != null and list.size() > COMPACT_AT
	var shown: Array = list
	var sig := "%d|%d" % [list.size(), cat.moves_serial if cat != null else 0]
	if compact:   # the mods on: their rows come and go
		shown = []
		for i in list.size():
			if cat.is_applied(list[i]):
				shown.append(list[i])
				sig += "|%d" % i
	if box.get_meta("sig", "") != sig:
		box.set_meta("sig", sig)
		for ch in box.get_children():
			ch.queue_free()
			box.remove_child(ch)
		if button != null:
			button.text = "Choose… (%d)" % list.size() if compact else "Open list ›"
			button.tooltip_text = ("All %d in their folders, with a search. Right-click a mod or a folder to move it to another list."
				% list.size()) if compact else "All of them with a search and their folders. Right-click a mod or a folder to move it to another list."
		if shown.is_empty():
			var l := Label.new()
			l.text = "None on." if compact else empty_text
			l.add_theme_color_override("font_color", MenuTheme.MUTED)
			box.add_child(l)
		for e in shown:   # a row like the menu's own switches: the mod's name, then its switch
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
			row.set_meta("entry", e)
			box.add_child(row)
	var conv: bool = cat != null and cat.has_converting()
	for row in box.get_children():
		if not row.has_meta("entry"):
			continue
		var e: Dictionary = row.get_meta("entry")
		var b: CheckButton = row.get_meta("switch")
		b.set_pressed_no_signal(cat.is_applied(e))
		if conv or box.get_meta("conv", false):   # a mod put on that waits for its conversion
			var l: Label = row.get_meta("label")
			var want: String = e["title"] + ("  · converting…" if conv and cat.is_converting(e) else "")
			if l.text != want:
				l.text = want
	box.set_meta("conv", conv)
