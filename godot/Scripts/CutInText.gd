extends RefCounted
## Measure and paint the same shaped paragraphs, including fallback fonts and grapheme breaks.
var rows: Array[Dictionary] = []
var height := 0.0

func add(content: String, font: Font, base: int, width: float, color: Color, gap := 6.0) -> void:
	if content.is_empty():
		return
	var px := App.font_px(base)
	var paragraph := shape(content, font, px, width)
	place(content, paragraph, px, color, height + (0.0 if rows.is_empty() else gap))

static func shape(content: String, font: Font, px: int, width: float) -> TextParagraph:
	var paragraph := TextParagraph.new()
	paragraph.width = maxf(1, width)
	paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	paragraph.add_string(content, font, px)
	return paragraph

func place(content: String, paragraph: TextParagraph, px: int, color: Color, y: float) -> void:
	rows.append({"text": content, "px": px, "y": y, "color": color, "paragraph": paragraph})
	height = maxf(height, y + paragraph.get_size().y)

func paint(canvas: Control, origin: Vector2, opacity := 1.0) -> void:
	for row in rows:
		var pos := origin + Vector2(0, row.y)
		var paragraph: TextParagraph = row.paragraph
		paragraph.draw_outline(canvas.get_canvas_item(), pos, 3, Color(0.05, 0.07, 0.09, opacity))
		paragraph.draw(canvas.get_canvas_item(), pos, Color(row.color, opacity))
