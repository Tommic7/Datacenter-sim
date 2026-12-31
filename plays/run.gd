extends SceneTree
## Plays the game with a script:  tools/play.sh first_rack [phone|sideways]

func _initialize() -> void: _go.call_deferred()

func _go() -> void:
	var args := OS.get_cmdline_user_args()
	var player := root.get_node("Player")
	player.keep = false
	player._all = player.DEFAULTS.duplicate()
	player.change("look", "daylight")
	player.change("wait", false)
	var app := root.get_node("App")
	app.slot = "" # nothing is saved
	root.add_child(load("res://main.tscn").instantiate())
	await process_frame
	app.game.start()
	# Only the frames of a picture are drawn, which is much faster without a graphics card. It needs --fixed-fps
	# (tools/play.sh gives it), and it must go if the game ever gets GPU particles.
	RenderingServer.render_loop_enabled = args[0] == "sound"
	var play: Object = load("res://plays/%s.gd" % args[0]).new()
	play.tree = self
	if "sideways" in args:
		play.touch = true
		play.prefix = "side-"
		await play.resize(844, 390)
	elif "phone" in args:
		play.touch = true
		play.prefix = "phone-"
		await play.resize(390, 844)
	else: await play.resize(1360, 800)
	await play.run()
	for w: String in play.wrong: print("  WRONG  ", w)
	print("%s: %d checks, %d problems" % [args[0], play.checks, play.wrong.size()])
	quit(1 if play.wrong or play.checks == 0 else 0)
