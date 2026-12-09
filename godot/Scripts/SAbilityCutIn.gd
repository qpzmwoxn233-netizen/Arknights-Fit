extends Control
## Non-interactive, below every battle modal. The presentation controller advances visible time.
const Style := preload("res://Scripts/BattleFxStyle.gd")
const Copy := preload("res://Scripts/CutInText.gd")
const INTRO := 0.18
const HOLD := 2.00
const FADE := 0.30
const TOTAL := INTRO + HOLD + FADE
const Assets := preload("res://Scripts/SPortraitAssets.gd")
const CACHE_LIMIT := 8

var cue: Dictionary = {}
var age := 0.0
var reduced := false
var fast := false
var art: Texture2D
var art_region := Rect2()
var _art_cache := {}
var _art_lru: Array[String] = []
var text_layout: Copy
var text_origin := Vector2.ZERO
var _layout_size := Vector2.ZERO
var _layout_scale := 0

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	resized.connect(queue_redraw)
	Settings.changed.connect(func(key): if key == "font_scale": queue_redraw())
	hide()

func is_active() -> bool:
	return not cue.is_empty()

func begin(data: Dictionary, soft: bool, quick: bool) -> void:
	cue = data
	text_layout = null
	age = 0.0
	reduced = soft
	fast = quick
	_load_art(cue["skin"])
	_update_fade()
	show()

func _load_art(key: String) -> void:
	art = null
	art_region = Rect2()
	var local := Assets.local_cut_in_path(key)
	# The raw file fallback remains editor-only and is never consulted by an export.
	var stamp := FileAccess.get_modified_time(local) if OS.has_feature("editor") and FileAccess.file_exists(local) else 0
	var cached: Array = _art_cache.get(key, [])
	if not cached.is_empty() and stamp == cached[0]:
		art = cached[1]
		art_region = cached[2]
	else:
		var imported := Assets.load_cut_in(key)
		if not imported.is_empty():
			art = imported[0]
			art_region = imported[1]
		elif stamp != 0:
			art = Assets.load_local_cut_in(key)
			if art != null:
				art_region = Rect2(Vector2.ZERO, art.get_size())
		if art == null:
			push_warning("S 级无可用立绘：%s · %s" % [key, Assets.release_path(key)])
		_art_cache[key] = [stamp, art, art_region]
	_art_lru.erase(key)
	_art_lru.append(key)
	if _art_lru.size() > CACHE_LIMIT:
		_art_cache.erase(_art_lru.pop_front())

func set_band(view: Rect2) -> void:
	position = view.position + Vector2(0, view.size.y * 0.10)
	size = Vector2(view.size.x, view.size.y * 0.80)

func clear() -> void:
	cue = {}
	art = null
	self_modulate.a = 0.0
	hide()

func advance(dt: float) -> void:
	var was_intro := age < INTRO
	age = minf(TOTAL, age + dt)
	_update_fade()
	if was_intro:
		queue_redraw()
	if age >= TOTAL:
		clear()

func _update_fade() -> void:
	var alpha := smoothstep(0.0, INTRO, age) * (1.0 - smoothstep(INTRO + HOLD, TOTAL, age))
	self_modulate.a = alpha
	# The holds share the same geometry; fade uses retained draw commands and modulate only.
	if age <= INTRO or age == TOTAL:
		queue_redraw()

func _draw() -> void:
	if not is_active() or size.x <= 0.0 or size.y <= 0.0:
		return
	var profile: Array = Style.profile(cue["skin"])
	var ink := Color(profile[1])
	var light := Color(profile[2])
	var w := size.x
	var h := size.y
	var edge := PackedVector2Array([Vector2.ZERO, Vector2(w, 0), size, Vector2(0, h)])
	draw_polygon(edge, PackedColorArray([
		Color("101727").lerp(ink, 0.20), Color("10151f"), Color("10151f"), Color("141b2b").lerp(ink, 0.09),
	]))
	var seam_top := Vector2(w * 0.57, 2)
	var seam_bottom := Vector2(w * 0.46, h - 2)
	draw_colored_polygon(PackedVector2Array([Vector2.ZERO, seam_top, seam_bottom, Vector2(0, h)]), Color(ink, 0.09))
	draw_line(seam_top, seam_bottom, Color(ink, 0.56), 2.0, true)
	for i in range(1, 5 if fast else 9):
		var offset := Vector2(i * 9.0, 0)
		draw_line(seam_top + offset, seam_bottom + offset, Color(ink, 0.085), 1.0, true)
	var frame := Rect2(Vector2(w * 0.025, h * 0.025), Vector2(w * 0.48, h * 0.95))
	if art != null:
		var fit := minf(frame.size.x / art_region.size.x, frame.size.y / art_region.size.y)
		var drawn := art_region.size * fit
		var to := Rect2(frame.get_center() - drawn * 0.5, drawn)
		var slide := (1.0 - smoothstep(0.0, INTRO, age)) * (0.0 if reduced else 26.0)
		to.position.x -= slide
		draw_texture_rect_region(art, to, art_region)
	else:
		# No silhouettes from other characters and no substitute artwork.
		draw_string(App.LATIN_FONT, frame.get_center() + Vector2(-frame.size.x * 0.5, h * 0.12), "S", HORIZONTAL_ALIGNMENT_CENTER,
			frame.size.x, App.font_px(App.FONT_MAIN), Color(ink, 0.45))
	var scale_percent := int(Settings.value("font_scale"))
	if text_layout == null or _layout_size != size or _layout_scale != scale_percent:
		_layout_size = size
		_layout_scale = scale_percent
		_layout_copy(light)
	_paint_copy(ink)
	var pulse := sin(PI * clampf(age / INTRO, 0.0, 1.0))
	if pulse > 0.001:
		draw_rect(Rect2(Vector2.ZERO, size), Color(ink, pulse * (0.14 if reduced else 0.35)))

func _layout_copy(light: Color) -> void:
	text_origin = Vector2(size.x * 0.535, 0)
	var width := size.x * 0.415
	var h := size.y
	var scale_factor := _layout_scale / 100.0
	var small_px := App.font_px(App.FONT_DETAIL)
	var tag_px := roundi(clampf(h * 0.04, 16.0, 29.0) * scale_factor)
	var tag := RuleText.S_MARK + "   //   ACTIVATION"
	var tag_text := Copy.shape(tag, App.spaced_font(0), tag_px, width)
	var unit_line := String(cue.unit) + "  ·  S 级能力激活"
	var unit_text := Copy.shape(unit_line, App.head_font(), tag_px, width)
	var credit := Game.credit_text(cue.get("credit", {}))
	var credit_text := Copy.shape(credit, App.head_font(), small_px, width)
	# Keep the takeover status together when a long nickname fills the preceding line.
	var takeover := "（AI接管）"
	if cue.get("credit", {}).get("takeover", false) and credit.ends_with(takeover) and credit_text.get_line_count() > 1:
		var marker_start := credit.length() - takeover.length()
		if credit_text.get_line_range(credit_text.get_line_count() - 1).x > marker_start:
			credit_text = Copy.shape(credit.left(marker_start) + "\n" + takeover, App.head_font(), small_px, width)
	var gap := clampf(h * 0.012, 3, 9)
	var footer_height := unit_text.get_size().y
	if not credit.is_empty():
		footer_height += gap + credit_text.get_size().y
	var footer_y := minf(h * 0.785, h * 0.97 - footer_height)
	var tag_y := minf(h * 0.176, maxf(2, footer_y * 0.23))
	var title_top := tag_y + tag_text.get_size().y + gap
	var title_bottom := footer_y - 2.5 * gap
	var title_font := App.ability_title_font()
	var name_: String = cue.name
	var desired := maxi(16, roundi(h * minf(0.235, 0.193 * scale_factor)))
	var title_width := maxf(1, width - 6)
	var single_line := title_font.get_string_size(name_, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(desired * 0.72)).x <= title_width
	var low := 1
	var high := desired
	while low < high:
		var mid := ceili((low + high) * 0.5)
		var candidate := Copy.shape(name_, title_font, mid, title_width)
		if candidate.get_line_count() <= (1 if single_line else 2) and candidate.get_size().y <= title_bottom - title_top:
			low = mid
		else:
			high = mid - 1
	var title := Copy.shape(name_, title_font, low, title_width)
	var title_y := clampf(h * 0.535 - title.get_size().y * 0.5, title_top, maxf(title_top, title_bottom - title.get_size().y))
	text_layout = Copy.new()
	text_layout.place(tag, tag_text, tag_px, light, tag_y)
	text_layout.place(name_, title, low, Color("f8f5ec"), title_y)
	text_layout.place(unit_line, unit_text, tag_px, light, footer_y)
	if not credit.is_empty():
		text_layout.place(credit, credit_text, small_px, Color("d3d3dc"), footer_y + unit_text.get_size().y + gap)

func _paint_copy(ink: Color) -> void:
	var x := text_origin.x
	var right := size.x * 0.95
	var rule_y: float = maxf(2, text_layout.rows[0].y - size.y * 0.058)
	draw_line(Vector2(x, rule_y), Vector2(right, rule_y), Color(ink, 0.5), 2, true)
	var foot_y: float = text_layout.rows[2].y - clampf(size.y * 0.015, 4, 11)
	var accent := minf(58, size.x * 0.04)
	draw_rect(Rect2(x, foot_y, accent, 3), ink)
	draw_line(Vector2(x + accent + 6, foot_y + 1), Vector2(right, foot_y + 1), Color(ink, 0.50), 1, true)
	for index in text_layout.rows.size():
		var row: Dictionary = text_layout.rows[index]
		var paragraph: TextParagraph = row.paragraph
		var at := text_origin + Vector2(0, row.y)
		if index == 1:
			var depth := clampf(row.px * 0.045, 2, 6)
			paragraph.draw(get_canvas_item(), at + Vector2(depth * 0.5, depth), Color(ink, 0.70))
			paragraph.draw_outline(get_canvas_item(), at, maxi(2, roundi(depth * 0.7)), Color("0b1019"))
		paragraph.draw(get_canvas_item(), at, row.color)
