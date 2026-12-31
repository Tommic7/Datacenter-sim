class_name ShopPart extends Part
## More machines to choose from, so that a job has more than one answer.

func kinds() -> Dictionary:
	return {
		small = { name = "Small server", about = "Four cores for a small customer. One power cord.", sort = "server",
			build = BenchPart.recipe("1u", { cpu = "cpu-4", mem = ["mem-s", 1], disk = ["flash", 1], fan = ["fan", 3], psu = ["psu", 1], ctl = "ctl", bay = "cu-2" }) },
		compute16 = { name = "Dense server", about = "Sixteen cores in one unit. It draws more than a compute server, but less than two.", sort = "server", lock = "part:cpu-16",
			build = BenchPart.recipe("1u", { cpu = "cpu-16", mem = ["mem-s", 4], disk = ["flash", 4], fan = ["fan", 6], psu = ["psu", 2], ctl = "ctl", bay = "cu-2" }, 1) },
		switch2 = { name = "Switch with two cords", about = "Like the 24-port switch, but it survives losing one feed.", sort = "network", lock = "kind:switch-2",
			build = BenchPart.recipe("switch", { psu = ["psu", 2], bay = ["cu-4", 6, "sfp-2", 2] }) },
	}

func order() -> int: return 3
