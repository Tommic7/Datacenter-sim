class_name Shell extends Control
## Everything around the view: money and time, the clock, the dock, the card of whatever is selected, and sheets.
## It has three shapes: wide (computer, tablet), tall (phone upright) and low (phone on its side).

const GAP := 14

var shape := "wide"
var sheets: Dictionary = {}
var card_parts: Array = []
var _bar: Control
var _clock: Control
var _dock: PanelContainer
var _tools: VBoxContainer
var _panel: PanelContainer
var _note: PanelContainer
var _note_left := 0.0
var _cash: Label
var _date: Label
var _warn: Button
var _warn_box: PanelContainer
var _look_in := 0.0
var _speeds: Dictionary = {}
var _undo: Button
var _mode := ""
var _stale := true
var _scroll := 0
var _settle := 0 # frames in which wrapped text may still change height

func _ready() -> void:
	App.shell = self
	for f in ResourceLoader.list_directory("res://ui/sheets"):
		if f.ends_with(".gd") and ResourceLoader.exists("res://ui/sheets/" + f): sheets[f.get_basename()] = load("res://ui/sheets/" + f).new()
	for f in ResourceLoader.list_directory("res://ui/cards"):
		if f.ends_with(".gd") and ResourceLoader.exists("res://ui/cards/" + f): card_parts.append(load("res://ui/cards/" + f).new())
	card_parts.sort_custom(func(a: CardPart, b: CardPart) -> bool: return a.order() < b.order())
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	resized.connect(_build)
	var later := func() -> void: _stale = true
	App.game.changed.connect(func(_w: String) -> void: _stale = true)
	App.game.rules_changed.connect(func() -> void: if App.game.state.mode != _mode: _mode = App.game.state.mode; _build())
	App.view_changed.connect(_build)
	App.selected_changed.connect(later)
	App.sheet_changed.connect(func() -> void: _scroll = 0; _build())
	App.said.connect(_say)
	Player.setting_changed.connect(func(_n: String) -> void: _scale(); _build())
	_scale()
	_build()

## Buttons keep the size of a finger on every screen.
func _scale() -> void:
	var dots := 1.0
	if OS.has_feature("mobile"): dots = DisplayServer.screen_get_dpi() / 160.0
	elif DisplayServer.get_name() != "headless" and OS.has_feature("windows"): dots = DisplayServer.screen_get_dpi() / 96.0
	elif OS.has_feature("macos"): dots = DisplayServer.screen_get_scale()
	get_window().content_scale_factor = clampf(dots, 1.0, 4.0) * Player.get_set("text")

## The part of the screen without notch, rounded corners or home bar.
func safe() -> Rect2:
	var all := Rect2(Vector2.ZERO, size)
	if not OS.has_feature("mobile"): return all
	var s := Rect2(DisplayServer.get_display_safe_area())
	var k := get_window().content_scale_factor
	return all.intersection(Rect2(s.position / k, s.size / k))

func _process(dt: float) -> void:
	if _cash:
		_cash.text = MoneyPart.euro(App.game.money.data.cash) if App.game.rules.money else "Free play"
		var h := int(App.game.state.hours)
		_date.text = "Month %d, day %d" % [h / 720 + 1, h / 24 % 30 + 1] if shape == "wide" else "Day %d" % (h / 24 + 1)
	_look_in -= dt
	if _look_in <= 0.0: _count_warnings()
	if _stale and not _pressing(): _fill_panel()
	elif _settle > 0:
		_settle -= 1
		_place()
	if _note_left > 0:
		_note_left -= dt
		if _note_left <= 0 and _note: _note.queue_free(); _note = null

# ---------- building ----------

func _build() -> void:
	if size.x < 10 or not App.stage: return
	shape = "low" if size.y < 500 and size.x > size.y else "tall" if size.x < 680 else "wide"
	theme = Kit.theme()
	for c in [_bar, _clock, _dock, _tools, _warn_box]: if c: c.queue_free()
	_bar = _build_bar()
	_clock = _build_clock()
	_dock = _build_dock()
	_tools = _build_tools()
	_warn = Kit.button("", func() -> void: App.open_sheet("" if App.sheet == "warnings" else "warnings"), "Bare", "alert")
	_warn.name = "Warnings"
	_warn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_warn_box = _pill([_warn])
	_count_warnings()
	for c in [_bar, _clock, _dock, _tools, _warn_box]: add_child(c)
	move_child(_dock, 0)
	_fill_panel()
	_place.call_deferred()

## A button that is only there while something needs attention.
func _count_warnings() -> void:
	_look_in = 0.5
	var all := App.game.alerts.list().filter(func(a: Dictionary) -> bool: return a.level < 3)
	var text: String = "" if all.is_empty() else str(all.size()) if shape != "wide" else all[0].title if all.size() == 1 else "%d warnings" % all.size()
	if _warn.text == text and _warn_box.visible == (text != ""): return
	_warn.text = text
	_warn_box.visible = text != ""
	var c: Color = Look.c.warn_ink
	for s: String in ["font_color", "font_hover_color", "font_pressed_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color"]: _warn.add_theme_color_override(s, c)
	_place.call_deferred()

func _pill(kids: Array) -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = "Pill"
	p.add_child(Kit.row(kids, 2))
	return p

func _build_bar() -> Control:
	_cash = Kit.label("", 21 if shape == "wide" else 17, 700)
	_date = Kit.label("", 15 if shape == "wide" else 13, 500, true)
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 14)
	m.add_theme_constant_override("margin_right", 14)
	m.custom_minimum_size.y = 44 if shape == "wide" else 40
	m.add_child(Kit.row([_cash, _date], 10) if shape == "wide" else Kit.column([_cash, _date], -4))
	return _pill([m])

func _build_clock() -> Control:
	_speeds = {}
	var kids := []
	for s: float in SandboxPart.SPEEDS if App.game.state.mode == "sandbox" else [0.0, 1.0, 3.0, 8.0]:
		if shape == "tall" and s > 0: continue
		var b := Kit.button(_times(s), func() -> void: App.game.state.speed = s; _show_speed(), "Bare", "pause" if s == 0 else "")
		b.tooltip_text = "Pause" if s == 0 else ""
		_speeds[s] = b
		kids.append(b)
	if shape == "tall": # one button that steps through the speeds
		var step := Kit.button("1×", func() -> void:
			App.game.state.speed = { 1.0: 3.0, 3.0: 8.0, 8.0: 0.1 if App.game.state.mode == "sandbox" else 1.0 }.get(App.game.state.speed, 1.0)
			_show_speed(), "Bare")
		_speeds[1.0] = step
		kids.append(step)
	_undo = Kit.button("", func() -> void: App.game.undo(), "Bare", "undo")
	_undo.tooltip_text = "Undo"
	var set := Kit.button("", func() -> void: App.open_sheet("" if App.sheet == "settings" else "settings"), "Bare", "settings")
	set.tooltip_text = "Settings"
	_show_speed()
	# on an upright phone everything to press is near the thumb: these stand above the dock, and settings is in it
	return Kit.row([_pill([_undo]), _pill(kids)] if shape == "tall" else [_pill(kids), _pill([_undo, set])], 8)

static func _times(s: float) -> String: return "" if s == 0 else "⅒×" if s < 1 else "%d×" % s
func _show_speed() -> void:
	if shape == "tall" and App.game.state.speed > 0: _speeds[1.0].text = _times(App.game.state.speed)
	for s: float in _speeds:
		_speeds[s].theme_type_variation = "Button" if is_equal_approx(s, App.game.state.speed) or (shape == "tall" and (s > 0) == (App.game.state.speed > 0)) else "Bare"

const MOST := 5 ## buttons in the dock of a phone. What does not fit is under More

## Everything the player can open: views and sheets, in order.
func dock_items() -> Array:
	var all: Array = App.stage.order().filter(func(v: View) -> bool: return v.in_dock()).map(func(v: View) -> Dictionary: return { id = String(v.name), title = v.title(), icon = v.icon(), order = v.order(), view = true })
	for s: String in sheets: if sheets[s].in_dock(): all.append({ id = s, title = sheets[s].title(), icon = sheets[s].icon(), order = sheets[s].order(), view = false, badge = sheets[s].badge() })
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.order < b.order)
	if shape == "tall": all.append({ id = "settings", title = "Settings", icon = "settings", view = false })
	return all
func is_open(i: Dictionary) -> bool: return App.sheet == i.id if not i.view else (App.view == i.id and App.sheet == "")
func open(i: Dictionary) -> void:
	if not i.view: App.open_sheet("" if App.sheet == i.id else i.id)
	else:
		App.close_sheet()
		if App.view == i.id: App.stage.fit()
		else: App.go(i.id)

func _build_dock() -> PanelContainer:
	var kids := []
	var all := dock_items()
	if shape != "wide" and all.size() > MOST: all = all.slice(0, MOST - 1) + [{ id = "more", title = "More", icon = "more", view = false }]
	for i: Dictionary in all:
		var on: bool = is_open(i) or (i.id == "more" and dock_items().slice(MOST - 1).any(is_open))
		var b := Kit.button(i.title, func() -> void: open(i), "Main" if on else "Bare", i.icon)
		b.name = "Dock " + i.title
		if shape == "wide": b.custom_minimum_size = Vector2(0, 48)
		else: # icon above a small word
			b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.add_theme_font_size_override("font_size", 13)
			b.custom_minimum_size = Vector2(64 if shape == "low" else minf(64, (size.x - 26) / all.size() - 4), 54)
			b.size_flags_horizontal = SIZE_EXPAND_FILL
			for s: String in ["normal", "hover", "pressed", "hover_pressed"]:
				var box: StyleBoxFlat = theme.get_stylebox(s, b.theme_type_variation).duplicate()
				box.content_margin_left = 2; box.content_margin_right = 2; box.content_margin_top = 6; box.content_margin_bottom = 5
				b.add_theme_stylebox_override(s, box)
		if i.get("badge", 0): b.text += "  %d" % i.badge
		kids.append(b)
	var p := PanelContainer.new()
	p.theme_type_variation = "Pill"
	p.add_child(Kit.column(kids, 4) if shape == "low" else Kit.row(kids, 4))
	return p

func _build_tools() -> VBoxContainer:
	var kids := []
	for t: Dictionary in App.stage.now.tools() if App.stage.now else []:
		var p := _pill([Kit.button(t.label if shape == "wide" else "", t.run if t.run.get_argument_count() == 0 else func() -> void: t.run.call(), "Bare", t.icon)])
		p.get_child(0).get_child(0).name = t.label.validate_node_name()
		p.size_flags_horizontal = SIZE_SHRINK_BEGIN
		kids.append(p)
	var fit := _pill([Kit.button("", func() -> void: App.stage.fit(), "Bare", "fit")])
	fit.size_flags_horizontal = SIZE_SHRINK_BEGIN
	kids.append(fit)
	return Kit.column(kids, 8)

## A finger is down on the panel. Its buttons must stay until it is lifted, or the press would be lost.
func _pressing() -> bool: return _panel != null and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and _panel.get_global_rect().has_point(get_global_mouse_position())

## The card or the open sheet. Filled again whenever something changes, without losing the place in a long list.
func _fill_panel() -> void:
	_stale = false
	if _undo: _undo.disabled = not App.game.can_undo()
	var typing := get_viewport().gui_get_focus_owner()
	if _panel and typing is LineEdit and _panel.is_ancestor_of(typing) and not typing.text == typing.get_meta("was", typing.text): _stale = true; return
	if _panel:
		for s in _panel.find_children("*", "ScrollContainer", true, false): _scroll = s.scroll_vertical
		_panel.queue_free()
		_panel = null
	var into := Kit.column([], 12)
	var name := ""
	if App.sheet and sheets.has(App.sheet):
		name = sheets[App.sheet].title()
		sheets[App.sheet].fill(into)
	elif App.selected:
		for c: CardPart in card_parts:
			if not name: name = c.title(App.selected)
			c.fill(into, App.selected)
	if not into.get_child_count():
		into.free()
		_place()
		return
	for e in into.find_children("*", "LineEdit", true, false): e.set_meta("was", e.text)
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	var close := Kit.button("", func() -> void: App.close_sheet(); App.select(""), "Bare", "close")
	close.name = "Close"
	var head := Kit.label(name, 21, 650)
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.add_child(Kit.stretch(into))
	_panel.add_child(Kit.column([Kit.row([Kit.stretch(head), close]), scroll], 8))
	add_child(_panel)
	if _note: move_child(_note, -1)
	_settle = 3
	_place()
	scroll.set_deferred("scroll_vertical", _scroll)

## Put every piece in its place, and tell the stage what is left for the view.
func _place() -> void:
	if not _bar: return
	var s := safe().grow(-GAP if shape == "wide" else -8)
	for c in [_bar, _clock, _dock, _tools, _warn_box]: c.size = c.get_combined_minimum_size()
	_bar.position = s.position
	_clock.position = Vector2(s.end.x - _clock.size.x, s.position.y)
	var top := s.position.y + (_bar if shape == "tall" else _clock).size.y + 10
	var free := Rect2(s.position.x, top, s.size.x, s.end.y - top)
	match shape:
		"wide":
			_dock.position = Vector2(s.get_center().x - _dock.size.x / 2, s.end.y - _dock.size.y)
			_tools.position = Vector2(s.position.x, s.end.y - _tools.size.y)
			free.end.y = _dock.position.y - 10
		"tall":
			_dock.size.x = s.size.x
			_dock.position = Vector2(s.position.x, s.end.y - _dock.size.y)
			_tools.position = Vector2(s.position.x, _dock.position.y - _tools.size.y - 10)
			_clock.position = Vector2(s.end.x - _clock.size.x, _dock.position.y - _clock.size.y - 10)
			free.end.y = _dock.position.y - 10
		"low":
			_dock.position = Vector2(s.position.x, s.end.y - _dock.size.y)
			_tools.position = Vector2(s.position.x + _dock.size.x + 8, s.end.y - _tools.size.y)
			free.position.x = _tools.position.x + _tools.size.x + 8
			free.end.x = s.end.x
			_bar.position.x = s.position.x + (_dock.size.x + 8 if _dock.position.y < _bar.size.y + 16 else 0.0)
	_warn_box.position = Vector2(_bar.position.x + _bar.size.x + 8, s.position.y) if shape != "tall" else Vector2(s.position.x, top)
	var beside: bool = App.sheet != "" and sheets.has(App.sheet) and sheets[App.sheet].beside()
	if _panel:
		var w := 372.0 if shape == "wide" else minf(s.size.x, 340) if shape == "low" else s.size.x
		_panel.size.x = w
		_panel.custom_minimum_size.x = w
		var body: Control = _panel.find_children("*", "ScrollContainer", true, false)[0]
		var most := free.size.y if shape != "tall" else free.size.y * (0.75 if App.sheet and not beside else 0.45)
		var need: float = body.get_child(0).get_combined_minimum_size().y + 100
		_panel.size = Vector2(w, minf(need, most))
		_panel.position = Vector2(s.end.x - w, _dock.position.y - 10 - _panel.size.y) if shape == "tall" else Vector2(s.end.x - w, top)
		if shape == "tall": _clock.position.y = _panel.position.y - 10 - _clock.size.y
		if shape == "tall": free.end.y = _panel.position.y - 10 if beside or (App.selected and not App.sheet) else free.end.y
		else: free.end.x = _panel.position.x - 10
	_tools.visible = not (shape == "tall" and _panel)
	if _note: _note.size = _note.get_combined_minimum_size(); _note.position = Vector2(clampf((s if shape != "low" else free).get_center().x - _note.size.x / 2, s.position.x, maxf(s.position.x, s.end.x - _note.size.x)), s.position.y if shape == "wide" and size.x > 1100 else top)
	if free.size.x > 60 and free.size.y > 60: App.stage.set_free(free)

func _say(text: String, action: String, run: Callable) -> void:
	if _note: _note.queue_free()
	var l := Kit.label(text, 16, 550)
	var w := Pen.width(text, 16, 550)
	var room := size.x - 90 - (Pen.width(action, 16) + 34 if action else 0.0) # what the button leaves
	if w > room: l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size.x = room
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 14)
	m.add_theme_constant_override("margin_right", 14)
	m.custom_minimum_size.y = 44
	m.add_child(l)
	var kids := [m]
	if action:
		var act := Kit.button(action, func() -> void: run.call(); _note_left = 0.01, "Tint")
		if w + act.get_combined_minimum_size().x > size.x - 90: # no room beside the words, so it goes under them
			var both := VBoxContainer.new()
			m.remove_child(l)
			m.add_theme_constant_override("margin_top", 8)
			m.add_theme_constant_override("margin_bottom", 8)
			both.add_theme_constant_override("separation", 10)
			both.add_child(l)
			both.add_child(act)
			m.add_child(both)
		else: kids.append(act)
	_note = _pill(kids)
	_note.name = "Note"
	_note.mouse_filter = MOUSE_FILTER_PASS
	_note_left = 2.6 + text.length() * 0.05 + (6.0 if action else 0.0)
	add_child(_note)
	_place.call_deferred()

func _unhandled_key_input(e: InputEvent) -> void: if Keys.pressed(e): get_viewport().set_input_as_handled()
