class_name ShopPart extends Part
## More machines to choose from, so that a job has more than one answer.

func kinds() -> Dictionary:
	return {
		small = {
			name = "Small server", about = "Four cores for a small customer. One power cord.",
			sort = "server", price = 1200, idle = 45.0, max = 130.0, kg = 9.0, gives = { compute = 4 }, drives = 2, ports = Catalog.server_ports(1, 1),
		},
		compute16 = {
			name = "Dense server", about = "Sixteen cores in one unit. Uses twice the power of a compute server.",
			sort = "server", price = 7400, idle = 180.0, max = 700.0, kg = 19.0, gives = { compute = 16 }, drives = 8, ports = Catalog.server_ports(1), lock = "part:cpu-16",
		},
		switch2 = {
			name = "Switch with two cords", about = "Like the 24-port switch, but it survives losing one feed.",
			sort = "network", price = 3100, idle = 60.0, max = 95.0, kg = 5.0, passes = "network", lock = "kind:switch-2",
			ports = [{ id = "psu1", type = "c14", x = 34.0, y = 12.0, label = "power supply 1" }, { id = "psu2", type = "c14", x = 34.0, y = 34.0, label = "power supply 2" }] + Catalog.two_rows(24, "p", "rj45", 92, 16.4, "port") + Catalog.two_rows(4, "up", "sfp", 326, 18, "fibre port"),
		},
	}

func order() -> int: return 3
