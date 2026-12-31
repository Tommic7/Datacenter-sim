extends SceneTree
## Lets the automatic player play:  tools/pace.sh yes|first|pick [minutes] [cash] [v]
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var g := Game.new().start("realistic", true, { place = "closet", start_cash = float(a[2]) if a.size() > 2 else 6000.0 })
	var bot := Bot.new(g, a[0] if a else "pick")
	var minutes := float(a[1]) if a.size() > 1 else 30.0
	print("== ", bot.way)
	for i in int(minutes / 5): bot.play(5); print(bot.line())
	if a.size() > 3: for n in bot.notes: print(n)
	print("things done %d, longest wait %.1f min, signed %d, lost %d" % [bot.counts.moments, bot.counts.longest, bot.counts.signed, bot.counts.lost])
	quit()
