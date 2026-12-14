extends RefCounted
## Offline fonts. Source attribution and unmodified SIL OFL notices live in assets/fonts.
const PACKS: Array[Dictionary] = [
	{"id":"default", "title":"Game default · Nunito + Figtree", "body_face":"figtree", "heading_face":"nunito", "body":500, "heading":850},
	{"id":"nunito", "title":"Playful · Nunito", "body":500, "heading":850},
	{"id":"figtree", "title":"Clean · Figtree", "body":500, "heading":750},
	{"id":"atkinsonhyperlegiblenext", "title":"High readability · Atkinson", "body":500, "heading":700},
]

static func resolve(id: String, heading: bool = false) -> Font:
	for pack: Dictionary in PACKS:
		if id != pack["id"]:
			continue
		var family := str(pack.get("heading_face" if heading else "body_face", id))
		var path := "res://assets/fonts/%s/upright-variable.ttf" % family
		if not ResourceLoader.exists(path, "FontFile"):
			break
		var font := load(path) as Font
		if font == null:
			break
		var face := FontVariation.new()
		face.base_font = font
		face.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): pack["heading" if heading else "body"]}
		var fallback: Font = ThemeDB.fallback_font
		if fallback != null:
			var fonts: Array[Font] = [fallback]
			face.fallbacks = fonts
		return face
	return null
