extends Sheet
static var ink := 3
func title() -> String: return "Your company"
func in_dock() -> bool: return false
func fill(into: VBoxContainer) -> void:
	var l := game.looks
	into.add_child(Kit.field(l.data.company, "Name of your company", func(t: String) -> void: App.did(l.set_company(t, l.data.logo))))
	into.add_child(Kit.words("Draw your logo. It goes on every rack."))
	into.add_child(LogoField.new(l.data.logo, ink, func(logo: String) -> void: App.did(l.set_company(l.data.company, logo))))
	var kids := [Kit.button("Erase", func() -> void: ink = 0; App.sheet_changed.emit(), "Main" if ink == 0 else "")]
	for i in range(1, LooksPart.INKS.size()): kids.append(Swatches.swatch(LooksPart.INKS[i], "Ink %d" % i, ink == i, func() -> void: ink = i; App.sheet_changed.emit()))
	into.add_child(Kit.flow(kids, 6))
	if l.data.logo: into.add_child(Kit.button("Start again", func() -> void: App.did(l.set_company(l.data.company, ""))))
