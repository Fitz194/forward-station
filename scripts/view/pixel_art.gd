extends RefCounted
## Turns data/art.json into textures: room interiors, crew sprites, the tug, Oriel's
## glyph and a background planet. Everything is drawn into small Images at one pixel
## per art pixel and shown scaled up with nearest filtering, so it stays crisp.

const ART_PATH := "res://data/art.json"
const FONT_REGULAR := "res://fonts/PixelifySans-Regular.ttf"
const FONT_BOLD := "res://fonts/PixelifySans-SemiBold.ttf"

var px := 4  # world units per art pixel
var room_w := 60
var room_h := 34
var palette: Dictionary = {}  # name -> Color
var _art: Dictionary = {}
var _cache: Dictionary = {}  # key -> ImageTexture


func _init() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ART_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("PixelArt: could not read %s" % ART_PATH)
		return
	_art = parsed as Dictionary
	px = int(_art.get("px", 4))
	room_w = int(_art.get("room_w", 60))
	room_h = int(_art.get("room_h", 34))
	var pal: Dictionary = _art.get("palette", {})
	for key: Variant in pal.keys():
		palette[str(key)] = Color.html(str(pal[key]))


static func pixel_font(bold: bool = false) -> Font:
	var f := load(FONT_BOLD if bold else FONT_REGULAR) as FontFile
	if f == null:
		return ThemeDB.fallback_font
	f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	f.hinting = TextServer.HINTING_NONE
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	return f


func col(name: String) -> Color:
	return palette.get(name, Color.MAGENTA)


## Colours a room uses for its walls, from the module's own colour.
func room_tokens(accent: Color) -> Dictionary:
	var wall := col("hull0").lerp(accent, 0.13)
	return {
		"$acc": accent,
		"$accD": accent.lerp(Color.BLACK, 0.45),
		"$wall": wall,
		"$wallD": wall.lerp(Color.BLACK, 0.25),
	}


func room_texture(module_id: String, accent: Color) -> ImageTexture:
	var key := "room:" + module_id
	if _cache.has(key):
		return _cache[key]
	var img := Image.create_empty(room_w, room_h, false, Image.FORMAT_RGBA8)
	var tokens := room_tokens(accent)
	run_ops(img, _art.get("room_base", []), tokens)
	var rooms: Dictionary = _art.get("rooms", {})
	run_ops(img, rooms.get(module_id, []), tokens)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


## A small named sprite from art.json ("tug", "oriel").
func sprite_texture(name: String) -> ImageTexture:
	var key := "sprite:" + name
	if _cache.has(key):
		return _cache[key]
	var def: Dictionary = _art.get(name, {})
	var img := Image.create_empty(maxi(int(def.get("w", 1)), 1), maxi(int(def.get("h", 1)), 1), false, Image.FORMAT_RGBA8)
	run_ops(img, def.get("ops", []), {})
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


func sprite_size(name: String) -> Vector2:
	var def: Dictionary = _art.get(name, {})
	return Vector2(float(def.get("w", 1)), float(def.get("h", 1))) * px


func crew_texture(uniform: Color, skin_i: int, hair_i: int, frame: int) -> ImageTexture:
	var key := "crew:%s:%d:%d:%d" % [uniform.to_html(false), skin_i, hair_i, frame]
	if _cache.has(key):
		return _cache[key]
	var def: Dictionary = _art.get("crew", {})
	var skins: Array = def.get("skins", ["#f1c9a5"])
	var hairs: Array = def.get("hair", ["#2b1d14"])
	var cmap := {
		"h": Color.html(str(hairs[hair_i % hairs.size()])),
		"s": Color.html(str(skins[skin_i % skins.size()])),
		"U": uniform,
		"u": uniform.lerp(Color.BLACK, 0.3),
		"b": col("white"),
		"L": col("hull2"),
		"B": col("black"),
	}
	var w := int(def.get("w", 7))
	var h := int(def.get("h", 12))
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var frames: Array = def.get("frames", [])
	if not frames.is_empty():
		var rows: Array = frames[frame % frames.size()]
		for y in mini(rows.size(), h):
			var row := str(rows[y])
			for x in mini(row.length(), w):
				var ch := row[x]
				if cmap.has(ch):
					img.set_pixel(x, y, cmap[ch])
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


func crew_size() -> Vector2:
	var def: Dictionary = _art.get("crew", {})
	return Vector2(float(def.get("w", 7)), float(def.get("h", 12))) * px


## A banded gas giant with a lit edge, drawn procedurally.
func planet_texture(size: int = 96) -> ImageTexture:
	var key := "planet:%d" % size
	if _cache.has(key):
		return _cache[key]
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var r := size * 0.5 - 1.0
	var c := Vector2(size * 0.5, size * 0.5)
	var light := Vector2(-0.7, -0.5).normalized()
	var bands: Array[Color] = [Color.html("#3c5a6e"), Color.html("#4f7381"), Color.html("#6b8f8a"), Color.html("#3f5f74"), Color.html("#58767f")]
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5, y + 0.5) - c
			if d.length() > r:
				continue
			var n := d / r
			var band_i := int(floor((n.y + 1.0) * 6.0 + sin(n.x * 3.0 + n.y * 7.0) * 0.6)) % bands.size()
			var base: Color = bands[absi(band_i)]
			var z := sqrt(maxf(0.0, 1.0 - n.length_squared()))
			var lit := clampf(n.x * light.x + n.y * light.y + z * 0.35, -1.0, 1.0)
			# Posterise the lighting into four steps so it reads as pixel art.
			var step := floorf((lit + 1.0) * 2.0) / 4.0
			var shade := base.lerp(Color.BLACK, clampf(0.75 - step, 0.0, 0.85))
			if lit > 0.75:
				shade = shade.lerp(Color.WHITE, 0.15)
			img.set_pixel(x, y, shade)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


# --- Ops interpreter (keep in step with tools/preview_art.py) ----------------

func run_ops(img: Image, ops: Array, tokens: Dictionary) -> void:
	for op_v: Variant in ops:
		var op := op_v as Array
		if op.is_empty():
			continue
		var kind := str(op[0])
		match kind:
			"rect":
				_rect(img, int(op[1]), int(op[2]), int(op[3]), int(op[4]), _c(op[5], tokens))
			"px":
				_put(img, int(op[1]), int(op[2]), _c(op[3], tokens))
			"hline":
				_rect(img, int(op[1]), int(op[2]), int(op[3]), 1, _c(op[4], tokens))
			"vline":
				_rect(img, int(op[1]), int(op[2]), 1, int(op[3]), _c(op[4], tokens))
			"frame":
				var fx := int(op[1])
				var fy := int(op[2])
				var fw := int(op[3])
				var fh := int(op[4])
				var fc := _c(op[5], tokens)
				_rect(img, fx, fy, fw, 1, fc)
				_rect(img, fx, fy + fh - 1, fw, 1, fc)
				_rect(img, fx, fy, 1, fh, fc)
				_rect(img, fx + fw - 1, fy, 1, fh, fc)
			"circle":
				var cx := int(op[1])
				var cy := int(op[2])
				var cr := int(op[3])
				var cc := _c(op[4], tokens)
				for yy in range(cy - cr, cy + cr + 1):
					for xx in range(cx - cr, cx + cr + 1):
						if (xx - cx) * (xx - cx) + (yy - cy) * (yy - cy) <= cr * cr + cr * 0.8:
							_put(img, xx, yy, cc)
			"dither":
				var dc := _c(op[5], tokens)
				for yy in range(int(op[2]), int(op[2]) + int(op[4])):
					for xx in range(int(op[1]), int(op[1]) + int(op[3])):
						if (xx + yy) % 2 == 0:
							_put(img, xx, yy, dc)


func _c(v: Variant, tokens: Dictionary) -> Color:
	var s := str(v)
	if s.begins_with("$"):
		return tokens.get(s, Color.MAGENTA)
	if s.begins_with("#"):
		return Color.html(s)
	return col(s)


func _put(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)


func _rect(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			_put(img, xx, yy, c)
