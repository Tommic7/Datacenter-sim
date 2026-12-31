class_name LogoArt
## The company's logo: 12 by 12 dots, see rules/parts/looks.gd.

static func draw(p: Pen, logo: String, r: Rect2) -> void:
	var dot := r.size.x / LooksPart.LOGO
	for i in logo.length(): if logo[i] != "0": p.rect(&"plastic", Rect2(r.position + Vector2(i % LooksPart.LOGO, i / LooksPart.LOGO) * dot, Vector2.ONE * dot * 1.03), Color(LooksPart.INKS[logo[i].to_int()]))
