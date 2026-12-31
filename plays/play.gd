class_name Play extends RefCounted
## What a play extends: hands and eyes for a script that plays the real game. See plays/first_rack.gd.

var tree: SceneTree
var wrong: Array[String] = []
var checks := 0
var touch := false ## true: fingers instead of a mouse
var prefix := ""

func ok(fine: Variant, what: String) -> void:
	checks += 1
	if not fine: wrong.append(what)

func wait(seconds := 0.1) -> void: await tree.create_timer(seconds).timeout
func resize(w: int, h: int) -> void:
	tree.root.size = Vector2i(w, h)
	await wait(0.4)
	App.stage.fit(false)
	await wait(0.2)

func shot(name: String) -> void:
	await wait(0.05)
	RenderingServer.render_loop_enabled = true
	for i in 4: await tree.process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://shots")
	tree.root.get_texture().get_image().save_png("res://shots/%s%s.png" % [prefix, name])
	RenderingServer.render_loop_enabled = false

func _send(e: InputEvent) -> void:
	Input.parse_input_event(e)
	Input.flush_buffered_events()
func _press(at: Vector2, down: bool) -> void:
	if touch:
		var t := InputEventScreenTouch.new()
		t.position = at
		t.pressed = down
		_send(t)
	else:
		if down: # the mouse goes there first, as a real one does
			var there := InputEventMouseMotion.new()
			there.position = at
			there.global_position = at
			_send(there)
		var m := InputEventMouseButton.new()
		m.position = at
		m.global_position = at
		m.button_index = MOUSE_BUTTON_LEFT
		m.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		m.pressed = down
		_send(m)
func _slide(at: Vector2, by: Vector2) -> void:
	var e: InputEvent = InputEventScreenDrag.new() if touch else InputEventMouseMotion.new()
	e.position = at
	e.relative = by
	if not touch: e.global_position = at; e.button_mask = MOUSE_BUTTON_MASK_LEFT
	_send(e)

func tap(at: Vector2) -> void:
	_press(at, true)
	await tree.process_frame
	_press(at, false)
	await wait(0.12)
func pull(from: Vector2, to: Vector2, hold := false) -> void:
	_press(from, true)
	await tree.process_frame
	for i in range(1, 13):
		_slide(from.lerp(to, i / 12.0), (to - from) / 12)
		await tree.process_frame
	await wait(0.1)
	if not hold: _press(to, false)
	await wait(0.15)
func let_go(at: Vector2) -> void:
	_press(at, false)
	await wait(0.15)

## Where a thing in the view is on the screen.
func on_screen(id: String) -> Vector2: return App.stage.to_screen(App.stage.now.place_of(id).get_center())
func find_button(text: String) -> Button:
	for b in tree.root.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and not b.is_queued_for_deletion() and (b.text == text or (text.ends_with("…") and b.text.begins_with(text.trim_suffix("…"))) or b.name == text.validate_node_name()): return b
	return null
func press(text: String) -> void:
	await wait(0.05) # let a card that just changed be filled
	if text == "settings" and not find_button(text): text = "Dock Settings"
	if text.begins_with("Dock ") and not find_button(text) and find_button("Dock More"): # a phone's dock holds five buttons
		await press("Dock More")
	var b := find_button(text)
	ok(b, "there is a button '%s'" % text)
	if b == null: return
	ok(not b.disabled, "'%s' can be pressed" % text)
	var scroll := b.get_parent()
	while scroll and not scroll is ScrollContainer: scroll = scroll.get_parent()
	if scroll:
		for i in 12: # the panel may be filled again meanwhile, and long text settles over a few frames
			scroll.ensure_control_visible(b)
			await tree.process_frame
			b = find_button(text)
			if b == null: break
			if i > 1 and tree.root.get_visible_rect().encloses(b.get_global_rect().grow(-2)): break
			scroll = b.get_parent()
			while scroll and not scroll is ScrollContainer: scroll = scroll.get_parent()
			if not scroll: break
		if b == null: wrong.append("'%s' stays there" % text); return
	ok(tree.root.get_visible_rect().encloses(b.get_global_rect().grow(-2)), "'%s' is on the screen" % text)
	await tap(b.get_global_rect().get_center() * tree.root.content_scale_factor)
