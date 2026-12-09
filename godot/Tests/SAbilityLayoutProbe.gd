extends RefCounted
## Called after drawing. Keep the receipt JSON-compatible for the external EXE driver.
const TITLE_FACE := preload("res://Assets/Fonts/YouSheBiaoTiHei.ttf")
const TAKEOVER := "（AI接管）"

static func inspect(cut: Control, title: String, unit: String, credit: String, percent: int) -> Dictionary:
	var errors: Array[String] = []
	var rows: Array[Dictionary] = []
	var result := {"rows": rows, "errors": errors, "percent": percent,
		"band": [cut.size.x, cut.size.y], "origin": [cut.text_origin.x, cut.text_origin.y]}
	if cut.text_layout == null or cut.text_layout.rows.size() != (3 if credit.is_empty() else 4):
		errors.append("标识、能力名、干员说明及可选署名的行数错误")
		return result
	var box := Rect2(Vector2.ZERO, cut.size)
	var bottom := 0.0
	var text_server := TextServerManager.get_primary_interface()
	var uses_title_face := false
	for i in cut.text_layout.rows.size():
		var row: Dictionary = cut.text_layout.rows[i]
		var paragraph: TextParagraph = row.paragraph
		var pos: Vector2 = cut.text_origin + Vector2(0, row.y)
		var lines := paragraph.get_line_count()
		var width := 0.0
		for line in lines:
			width = maxf(width, paragraph.get_line_size(line).x)
			if i == 1:
				for glyph in text_server.shaped_text_get_glyphs(paragraph.get_line_rid(line)):
					var font_rid: RID = glyph.font_rid
					if font_rid.is_valid() and text_server.font_get_name(font_rid) == TITLE_FACE.get_font_name():
						uses_title_face = true
						break
		var bounds := Rect2(pos, Vector2(width, paragraph.get_size().y))
		rows.append({"text": row.text, "px": row.px, "lines": lines,
			"bounds": [pos.x, pos.y, bounds.size.x, bounds.size.y]})
		var length := String(row.text).length()
		var last := paragraph.get_line_range(lines - 1) if lines > 0 else Vector2i(-1, -1)
		if i == 3 and cut.cue.get("credit", {}).get("takeover", false) and credit.ends_with(TAKEOVER):
			var marker_start := credit.length() - TAKEOVER.length()
			var hard_breaks: Array[int] = []
			for glyph in text_server.shaped_text_get_glyphs(paragraph.get_rid()):
				if int(glyph.flags) & TextServer.GRAPHEME_IS_BREAK_HARD:
					hard_breaks.append(int(glyph.start))
			if not hard_breaks.is_empty():
				if hard_breaks != [marker_start]:
					errors.append("显示换行只能插在接管标记前")
				else:
					var natural := TextParagraph.new()
					natural.width = paragraph.width
					natural.break_flags = paragraph.break_flags
					natural.add_string(credit, cut.get_node("/root/App").head_font(), row.px)
					if natural.get_line_range(natural.get_line_count() - 1).x <= marker_start:
						errors.append("接管标记本可同行，无需强制换行")
					length += 1
					marker_start += 1
			if last.x > marker_start or last.y != marker_start + TAKEOVER.length():
				errors.append("完整（AI接管）须在同一行")
			rows[i]["last_range"] = [last.x, last.y]
			rows[i]["hard_breaks"] = hard_breaks
		if last.y != length:
			errors.append("未排完全文：" + row.text)
		if not box.grow(0.5).encloses(bounds) or pos.y < bottom - 0.5:
			errors.append("文字超出横带或与上一行重叠：" + row.text)
		bottom = bounds.end.y
	if String(rows[0].text).replace(" ", "") != "⑤-S//ACTIVATION":
		errors.append("标识错误")
	if rows[1].text != title or rows[1].lines > 2 or not uses_title_face:
		errors.append("能力名、最多两行或优设标题黑不符")
	if rows[1].px <= rows[2].px or rows[1].px > ceili(cut.size.y * 0.235):
		errors.append("能力名字号与说明层级或横带动态上限不符")
	var footer := String(rows[2].text).split("·")
	if footer.size() != 2 or footer[0].strip_edges() != unit or footer[1].strip_edges() != "S 级能力激活":
		errors.append("干员能力激活行错误")
	if not credit.is_empty():
		if rows[3].text != credit or rows[3].px != roundi(19 * percent / 100.0):
			errors.append("底部署名或次要说明字号不符")
		if rows[3].bounds[1] < cut.size.y * 0.5:
			errors.append("署名未在横带下半部")
	return result
