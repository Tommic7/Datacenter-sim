class_name Icons
## Line icons on a 24 by 24 grid. Another file may add its own: Icons.PATHS is only the start, see add().

static var paths := {
	room = "M3 4h18v16H3zM3 14h7M14 20v-6h7", rack = "M5 3h14v18H5zM5 9h14M5 15h14M8 6h3M8 12h3M8 18h3", shop = "M4 8h16l-1.5 12h-13zM8.5 8a3.5 3.5 0 0 1 7 0",
	settings = "M4 7h9M17 7h3M4 17h3M11 17h9M15 4.5v5M9 14.5v5", undo = "M8 5 4 9l4 4M4 9h10a6 6 0 0 1 0 12h-3", close = "M6 6l12 12M18 6 6 18",
	rules = "M4 6h7M4 12h4M4 18h7M14 6h6v5h-6zM11 18h3M14 15h6v5h-6zM17 11v4", sandbox = "M9 3h6M10 3v6l-5 9a2 2 0 0 0 1.8 3h10.4A2 2 0 0 0 19 18l-5-9V3M7.5 15h9", lab = "M5 5h5v5H5zM14 14h5v5h-5zM10 7.500h4a2.500 2.500 0 0 1 2.500 2.500v4", back = "M11 6l-6 6 6 6M5 12h14",
	plus = "M12 5v14M5 12h14", fit = "M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5", pause = "M9 6v12M15 6v12", turn = "M19 9a8 8 0 0 0-14-2M5 4v4h4M5 15a8 8 0 0 0 14 2M19 20v-4h-4",
	tidy = "M4 5v7a4 4 0 0 0 8 0v-1a4 4 0 0 1 8 0v8M4 3v2M20 19v2", customers = "M9 11a3.5 3.5 0 1 0 0-7 3.5 3.5 0 0 0 0 7zM2.5 20c0-4 3-6 6.5-6s6.5 2 6.5 6M16 4.5a3.5 3.5 0 0 1 0 6.3M18 14.4c2.2.8 3.5 2.7 3.5 5.6",
	sun = "M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8zM12 2v2.5M12 19.5V22M2 12h2.5M19.5 12H22M5 5l1.8 1.8M17.2 17.2 19 19M19 5l-1.8 1.8M6.8 17.2 5 19",
	heat = "M10 14.5V5a2 2 0 0 1 4 0v9.5a4 4 0 1 1-4 0zM12 9v8", alert = "M12 4 2.5 20h19zM12 10v4.5M12 17.4v.1", next = "M9 5l7 7-7 7",
	fan = "M12 10.4a1.6 1.6 0 1 0 0 3.2 1.6 1.6 0 0 0 0-3.2zM12 10.4C9.5 8 9.8 4 12.6 3.6c2.800-.3 3.6 4.200.8 7.100M13.500 11.700c3.200-1.300 6.600.9 5.800 3.600-.8 2.700-5.200 1.800-6.600-1.700M11.200 13.500c-.4 3.400-3.900 5.300-5.800 3.300-2-2.100.800-5.400 5-4.700",
	power = "M13 3 5 14h6l-1 7 8-11h-6z", network = "M9 3h6v5H9zM3 16h6v5H3zM15 16h6v5h-6zM12 8v4M6 16v-4h12v4", pen = "M4 20l1-4L16 5l3 3L8 19z", check = "M4 12l5 5L20 6", more = "M6 12h.01M12 12h.01M18 12h.01",
}
static var _made: Dictionary = {}

static func add(name: String, path: String) -> void: paths[name] = path
## A white picture, to be tinted by whoever shows it. `name` may also be a path itself.
static func picture(name: String, size := 24) -> Texture2D:
	var key := "%s %d" % [name, size]
	if not _made.has(key):
		var img := Image.new()
		img.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><path d="%s" fill="none" stroke="#fff" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg>' % paths.get(name, name), size * 3 / 24.0)
		img.generate_mipmaps()
		_made[key] = ImageTexture.create_from_image(img)
	return _made[key]
