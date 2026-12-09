extends Control
## Only recruitment cards use this framing. All crops are square, in fractions of the source.
const FRAME := Vector2(124, 124)
# Tailored around head + shoulders; preserve visible hair, ears and hats rather than center on alpha alone.
const FRAMING := {
	"istina": Rect2(0, 0, 1, 1), "fengxu": Rect2(0, 0, 1, 1), "yunji": Rect2(0, 0, 1, 1),
	"melan": Rect2(0.02, 0.02, 0.96, 0.96), "chen": Rect2(0.02, 0.015, 0.94, 0.94),
	"fang": Rect2(0.09, 0.05, 0.88, 0.88), "folivo": Rect2(0.04, 0.05, 0.90, 0.90),
	"kroos": Rect2(0.025, 0.015, 0.96, 0.96), "hibisc": Rect2(0.08, 0.08, 0.87, 0.87),
	"rope": Rect2(0.015, 0.005, 0.98, 0.98), "glaze": Rect2(0.04, 0.13, 0.86, 0.86),
	"greyy": Rect2(0.014, 0.012, 0.96, 0.96), "snakek": Rect2(0.025, 0.045, 0.93, 0.93),
	"kaleido": Rect2(0.015, 0.018, 0.96, 0.96), "makiri": Rect2(0.02, 0.02, 0.96, 0.96),
}
var texture: Texture2D
var region := Rect2()
var ink := Color.WHITE

func _init(path: String, key: String, accent: Color) -> void:
	name = "RecruitPortrait"
	custom_minimum_size = FRAME
	mouse_filter = MOUSE_FILTER_IGNORE
	theme_changed.connect(queue_redraw)
	size_flags_horizontal = SIZE_SHRINK_CENTER
	ink = accent
	texture = App.avatar_texture(path)
	if texture == null:
		return
	var pixels := texture.get_size()
	if texture is AtlasTexture:
		# These avatar resources already supply a square framing of the source.
		region = Rect2(Vector2.ZERO, pixels)
	elif FRAMING.has(key) and is_equal_approx(pixels.x, pixels.y):
		var framing: Rect2 = FRAMING[key]
		region = Rect2(framing.position * pixels, framing.size * pixels)
	else:
		var image := texture.get_image()
		region = Rect2(image.get_used_rect()) if image != null else Rect2(Vector2.ZERO, pixels)
	if not region.has_area():
		texture = null

func _draw() -> void:
	var box := Rect2(Vector2.ZERO, FRAME)
	draw_rect(box, Color("171e28").lerp(ink, 0.13))
	var inset := box.grow(-5.0)
	if texture != null:
		var scale_to_fit := minf(inset.size.x / region.size.x, inset.size.y / region.size.y)
		var target := region.size * scale_to_fit
		draw_texture_rect_region(texture, Rect2(box.get_center() - target * 0.5, target), region)
	else:
		var px := App.font_px(App.FONT_MARK)
		var baseline := (FRAME.y - App.head_font().get_height(px)) * 0.5 + App.head_font().get_ascent(px)
		draw_string(App.head_font(), Vector2(0, baseline), "—", HORIZONTAL_ALIGNMENT_CENTER, FRAME.x, px, App.DIM)
	draw_rect(box.grow(-0.5), Color(ink, 0.65), false, 1.0)
