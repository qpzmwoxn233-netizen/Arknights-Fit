extends Control
## A click-through coach; the blue outline follows the actual live control.
const Scenario := preload("res://Scripts/DobermannScenario.gd")
const INK := Color("60caff")
var strip := PanelContainer.new()
var body := VBoxContainer.new()
var row := HBoxContainer.new()
var photo := TextureRect.new()
var nav := BoxContainer.new()
var copy: RichTextLabel
var target: Control
var highlight := Rect2()
var battle: Control

func mount(host: Control) -> void:
	battle = host
	name = "DobermannGuide"
	host.add_child(self)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	strip.mouse_filter = MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color("10151af5")
	style.border_color = Color("9eacb4")
	style.set_border_width_all(1)
	style.content_margin_left = 5
	style.content_margin_right = 14
	style.content_margin_top = 5
	style.content_margin_bottom = 5
	strip.add_theme_stylebox_override("panel", style)
	add_child(strip)
	body.mouse_filter = MOUSE_FILTER_IGNORE
	strip.add_child(body)
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)
	body.add_child(row)
	if ResourceLoader.exists(Scenario.PORTRAIT, "Texture2D"):
		photo.texture = load(Scenario.PORTRAIT)
	photo.custom_minimum_size = Vector2(100,100)
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	photo.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(photo)
	var col := VBoxContainer.new()
	col.mouse_filter = MOUSE_FILTER_IGNORE
	col.size_flags_horizontal = SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(col)
	var by := App.make_label("杜宾　／　实战教学", 15, App.GOLD)
	by.mouse_filter = MOUSE_FILTER_IGNORE
	col.add_child(by)
	copy = RichTextLabel.new()
	copy.bbcode_enabled = true
	copy.fit_content = true
	copy.scroll_active = false
	copy.add_theme_font_size_override("normal_font_size", 22)
	copy.mouse_filter = MOUSE_FILTER_IGNORE
	col.add_child(copy)
	nav.vertical = true
	nav.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(nav)
	for caption in ["规则速查", "重新演练"]:
		var button := App.button(caption, 16)
		button.custom_minimum_size.y = 50
		button.pressed.connect(host.main.open_pause.bind("rules") if caption == "规则速查" else host.restart_lesson)
		nav.add_child(button)

func message(line: String) -> void:
	copy.text = line.replace("【", "[color=#60caff]").replace("】", "[/color]")

func _safe_rect() -> Rect2:
	var area := Rect2(Vector2.ZERO, size)
	if OS.has_feature("mobile"):
		var screen_area := Rect2(DisplayServer.get_display_safe_area())
		area = area.intersection(get_viewport().get_screen_transform().affine_inverse() * screen_area)
	return area.grow(-14)

func _allocation_panel() -> Control:
	if battle.stage() != "assign" or not is_instance_valid(target):
		return null
	# The CenterContainer positions the whole dialog, including the footer
	# below the operator card. Keep that entire rectangle available.
	var node := target
	while node != null and node != battle.modal_layer:
		if node.get_parent() is CenterContainer:
			return node
		node = node.get_parent_control()
	return null

func _side_layout(compact: bool) -> void:
	if compact == (nav.get_parent() == body):
		return
	nav.reparent(body if compact else row, false)
	nav.vertical = not compact
	photo.custom_minimum_size = Vector2(58, 58) if compact else Vector2(100, 100)

func _process(_delta: float) -> void:
	var show_guide: bool = not (battle.game.game_over or battle.unit_layer.visible or battle.task_detail_layer.visible or battle.map_info_layer.visible or battle.relic_layer.visible)
	strip.visible = show_guide
	var rect := Rect2()
	if show_guide and is_instance_valid(target) and target.is_visible_in_tree():
		rect = (get_global_transform().affine_inverse() * target.get_global_transform()) * Rect2(Vector2.ZERO, target.size)
	if rect != highlight:
		highlight = rect
		queue_redraw()
	if not show_guide:
		return
	var safe := _safe_rect()
	var dialog := _allocation_panel()
	_side_layout(dialog != null)
	if dialog != null:
		var bounds := dialog.get_global_rect()
		var left_width := bounds.position.x - safe.position.x - 10
		var right_width := safe.end.x - bounds.end.x - 10
		var side_width := minf(540, maxf(left_width, right_width))
		strip.size = Vector2(side_width, strip.get_combined_minimum_size().y)
		var x := safe.position.x if left_width >= right_width else safe.end.x - strip.size.x
		strip.position = Vector2(x, safe.get_center().y - strip.size.y * 0.5)
		return
	var width := minf(1060, safe.size.x)
	if strip.size.x != width:
		strip.size = Vector2(width, 0)
	var top := safe.position + Vector2(0, battle.topbar.size.y + 6)
	# A freshly queued banner is already centered before its scale tween has
	# a panel reference. Reserve the center all the way through its fade-out.
	if battle.banner_active:
		strip.position = top if not Rect2(top, strip.size).grow(10).intersects(rect) else Vector2(safe.position.x, safe.end.y - strip.size.y)
		return
	# The three rooms occupy just one row. Dock in the empty map space
	# underneath it when possible, keeping the hand and the map readable.
	var last_room: Control = battle._fx_rooms.get(Vector2i(2,1))
	if is_instance_valid(last_room) and not battle.modal_layer.visible:
		var below := last_room.get_global_rect().end.y + 12
		if below + strip.size.y + 8 < battle.action_bar.global_position.y:
			top.y = below
	if Rect2(top, strip.size).grow(10).intersects(rect):
		top.y = safe.end.y - strip.size.y
	strip.position = top

func _draw() -> void:
	if not highlight.has_area():
		return
	var box := highlight.grow(4)
	draw_rect(box, INK, false, 3)
	var tip := Vector2(box.get_center().x, box.position.y - 3)
	draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-9,-12), tip + Vector2(9,-12)]), INK)
