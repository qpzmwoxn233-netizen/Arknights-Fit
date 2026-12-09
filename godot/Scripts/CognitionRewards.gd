extends Control
## Presentation only. The caller supplies rewards after the profile commit succeeds.
signal closed

const Light := preload("res://Scripts/FeedbackLight.gd")
const View := preload("res://Scripts/SquadView.gd")
const BOX := preload("res://Assets/Presentation/Cognition/randomMaterial_4.png")
const CURRENCY := preload("res://Assets/Currency/orundum.png")
const STAGE := preload("res://Assets/Presentation/Cognition/recruit_stage.png")
const SHUTTER := preload("res://Assets/Presentation/Cognition/recruit_shutter.png")
const FLARE := preload(Light.FLARE_PATH)
const PRIVATE_ART := "res://Assets/Presentation/SAbilityTest/Recruit/"
const STARS := {"chen": 6, "platinum": 5, "folivo": 5, "wayfarer": 5, "fengxu": 5,
	"kaleido": 5, "makiri": 5, "istina": 5, "yunji": 4}
const INK := Color("f1edf8")
const MUTED := Color("cbc2d8")
const PANEL_EDGE := Color("8072a2")
const PRELUDE := 0.34
const RARITY_HOLD := 0.34

enum Phase { PREVIEW, PRELUDE, RARITY, OPERATOR, RESULT, HISTORY }
var phase := Phase.PREVIEW
var reveal_index := 0
var rewards: Array[Dictionary] = []
var entrants: Array[Dictionary] = []
var receipt := ""
var content: Control
var sequence: Tween
var next_button: Button

static func backdrop(parent: Control, tint: Color) -> void:
	var art := TextureRect.new()
	art.texture = STAGE
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(art)
	var shade := ColorRect.new()
	shade.color = tint
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(shade)

static func emphasize(button: Button) -> void:
	var skin = button.get_child(0)
	skin.fill = Color("ddc9ff") if not button.disabled else Color("25283a")
	skin.line = Color("f2e5ff") if not button.disabled else Color("5c5875")
	skin.hot = Color.WHITE
	skin.press_fill = Color("c7acf1")
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, Color("231933"))
	button.add_theme_color_override("font_disabled_color", Color("b6aecb"))
	skin.queue_redraw()

static func rarity(key: String) -> Color:
	match int(STARS.get(key, 0)):
		6: return Light.SUPER_RARE
		5: return Light.RARE
		_: return Color("d9c1ff")

static func operator_art(key: String) -> Texture2D:
	var path := PRIVATE_ART + key + ".png"
	return load(path) as Texture2D if ResourceLoader.exists(path, "Texture2D") else null

func _ready() -> void:
	name = "CognitionRewards"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

func preview(title: String, details: String, icon: Texture2D, actions: Dictionary) -> void:
	_reset(Phase.PREVIEW)
	var body := _panel(title, true)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(row)
	var art := _image(icon)
	art.custom_minimum_size = Vector2(136, 136)
	art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(art)
	var copy := _description(details)
	App.set_font_role(copy, 24)
	copy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(copy)
	var controls := _actions(body)
	_button(controls, "取消", _close)
	var focus: Button
	for label in actions:
		var action := _button(controls, label, actions[label], focus == null)
		if focus == null:
			focus = action
			emphasize(focus)
	if focus != null:
		_focus(focus)

func present(items: Array[Dictionary], fresh: Array, heading: String) -> void:
	rewards = items
	receipt = heading
	entrants.clear()
	for item in items:
		if item.has("operator") and item.operator.key in fresh:
			entrants.append(item.operator)
	reveal_index = 0
	if entrants.is_empty():
		_show_result()
	else:
		_reveal_next()

func history(items: Array[Dictionary]) -> void:
	_reset(Phase.HISTORY)
	_show_items("奖励记录", "每项奖励均已记入当前档案。" if not items.is_empty() else "当前档案暂无领取记录。", items)

func _input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if phase in [Phase.PRELUDE, Phase.RARITY, Phase.OPERATOR]:
		_show_result()
	else:
		_close()

func _close() -> void:
	if is_queued_for_deletion():
		return
	set_process_input(false)
	closed.emit()
	queue_free()

func _reset(next: Phase) -> void:
	phase = next
	if sequence != null:
		sequence.kill()
		sequence = null
	if is_instance_valid(content):
		remove_child(content)
		content.queue_free()
	content = Control.new()
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(content)

func _reveal_next() -> void:
	_reset(Phase.PRELUDE)
	var def := entrants[reveal_index]
	var key: String = def.key
	var ink := rarity(key)
	backdrop(content, Color("0a0d1a5e"))
	var portrait := _image_at(operator_art(key), Rect2(0.42, 0.08, 0.55, 0.80))
	if portrait.texture == null:
		portrait.texture = App.avatar_texture(def.avatar)
		_anchors(portrait, Rect2(0.57, 0.19, 0.30, 0.60))
	portrait.hide()
	var shutter := _image_at(SHUTTER, Rect2(0.49, 0.035, 0.44, 0.88))
	var flare := _image_at(FLARE, Rect2(0.39, 0.26, 0.57, 0.43))
	flare.modulate = Color(ink, 0.0)
	var rail := App.vgrad_panel(Color("1d223ceb"), Color("101423ed"), PANEL_EDGE, 28, 20, ink)
	rail.emboss = 0.0
	_anchors(rail, Rect2(0.062, 0.23, 0.36, 0.49))
	content.add_child(rail)
	var text := View.column(rail)
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_theme_constant_override("separation", 12)
	text.add_child(App.body_label("干员招募　%d / %d" % [reveal_index + 1, entrants.size()], 18, MUTED))
	text.add_child(App.gradient_rule([Color(ink, 0.8), Color(ink, 0.0)], 2))
	var stars := App.title("档案检索中", 24, MUTED)
	App.set_font_role(stars, 26)
	text.add_child(stars)
	var title := App.title(String(def.name), 44, INK)
	App.set_font_role(title, 48)
	title.hide()
	text.add_child(title)
	var role := _description("%s%s\n已加入干员名册" % [def.cls, " · 仅合作" if def.get("coopOnly", false) else ""])
	role.hide()
	text.add_child(role)
	var foot := _footer()
	var skip := _button(foot, "跳过演出", _show_result)
	next_button = _button(foot, "下一位" if reveal_index + 1 < entrants.size() else "查看结果", _advance, true)
	emphasize(next_button)
	next_button.hide()
	_focus(skip)
	sequence = create_tween()
	sequence.tween_interval(PRELUDE)
	sequence.tween_callback(func():
		phase = Phase.RARITY
		var count := int(STARS[key])
		stars.text = "★".repeat(count) + "　%d 星" % count
		stars.add_theme_color_override("font_color", ink)
		flare.modulate.a = 0.74 if Settings.value("shake") else 0.36
		Sfx.play("skill")
		Light.pulse(rail, ink))
	sequence.tween_property(flare, "modulate:a", 0.0, Light.REVEAL_TIME)
	sequence.tween_interval(RARITY_HOLD - Light.REVEAL_TIME)
	sequence.tween_callback(func():
		phase = Phase.OPERATOR
		title.show()
		role.show()
		portrait.modulate.a = 0.0
		portrait.show())
	sequence.tween_property(portrait, "modulate:a", 1.0, 0.20)
	sequence.parallel().tween_property(shutter, "modulate:a", 0.0, 0.20)
	if Settings.value("shake"):
		var travel := content.size.x * 0.09
		sequence.parallel().tween_property(shutter, "offset_left", travel, 0.20)
		sequence.parallel().tween_property(shutter, "offset_right", travel, 0.20)
	sequence.tween_callback(func():
		next_button.show()
		_focus(next_button))

func _advance() -> void:
	if phase != Phase.OPERATOR:
		return
	reveal_index += 1
	if reveal_index < entrants.size():
		_reveal_next()
	else:
		_show_result()

func _show_result() -> void:
	_reset(Phase.RESULT)
	var panel := _show_items("奖励已入库", receipt, rewards)
	Sfx.play("draw")
	Light.pulse(panel)

func _show_items(title: String, note: String, items: Array[Dictionary]) -> Control:
	var body := _panel(title)
	var status := _description(note)
	status.add_theme_color_override("font_color", Light.MATERIAL if phase == Phase.RESULT else MUTED)
	body.add_child(status)
	if not items.is_empty():
		var scroll := App.scroll()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.custom_minimum_size.y = 110
		scroll.focus_mode = Control.FOCUS_ALL
		body.add_child(scroll)
		var list := View.column(scroll)
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_theme_constant_override("separation", 6)
		for item in items:
			list.add_child(_reward_row(item))
	var controls := _actions(body)
	var done := _button(controls, "确认结果" if phase == Phase.RESULT else "返回认知模块", _close, true)
	emphasize(done)
	_focus(done)
	return body.get_parent()

func _reward_row(item: Dictionary) -> Control:
	var operator: Dictionary = item.get("operator", {})
	var box_reward: bool = item.has("boxes")
	var accent := rarity(operator.key) if not operator.is_empty() else Light.MATERIAL
	var card := App.vgrad_panel(Color("282b41") if not operator.is_empty() else Color("203436"),
		Color("1c2031") if not operator.is_empty() else Color("17282d"), Color(accent, 0.45), 7, 8, accent)
	card.emboss = 0.0
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	if operator.is_empty():
		var art := _image(BOX if box_reward else CURRENCY)
		art.custom_minimum_size = Vector2(50, 50)
		row.add_child(art)
	else:
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(50, 50)
		var face := preload("res://Scripts/RecruitPortrait.gd").new(operator.avatar, operator.key, accent)
		face.scale = Vector2.ONE * (50.0 / face.FRAME.y)
		holder.add_child(face)
		row.add_child(holder)
	var labels := View.column(row)
	labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	labels.alignment = BoxContainer.ALIGNMENT_CENTER
	labels.add_theme_constant_override("separation", 2)
	var label := str(operator.name) if not operator.is_empty() else (
		"奖励箱　×%d" % item.boxes if box_reward else "合成玉　+%d" % item.orundum)
	var name_label := App.head(label, 19, INK)
	App.set_font_role(name_label, 22)
	labels.add_child(name_label)
	labels.add_child(App.body_label(item.source, 14, MUTED))
	var category := "%d 星干员" % STARS[operator.key] if not operator.is_empty() else ("奖励箱" if box_reward else "材料")
	var tag := App.body_label(category, 15, accent)
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(tag)
	return card

func _panel(title: String, compact := false) -> VBoxContainer:
	backdrop(content, Color("080c18d9"))
	var panel := App.vgrad_panel(Color("242940"), Color("141a2b"), PANEL_EDGE, 24, 18)
	panel.emboss = 0
	var bounds := Rect2(0.18, 0.09, 0.64, 0.82)
	if compact:
		bounds = Rect2(0.19, 0.19, 0.62, 0.62)
	elif phase == Phase.RESULT:
		bounds = Rect2(0.18, 0.05, 0.64, 0.90)
	_anchors(panel, bounds)
	content.add_child(panel)
	var body := View.column(panel)
	body.add_theme_constant_override("separation", 14)
	var heading := App.title(title, 32, INK)
	App.set_font_role(heading, 32)
	body.add_child(heading)
	return body

func _footer() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 12)
	_anchors(row, Rect2(0.045, 0.89, 0.91, 0.08))
	content.add_child(row)
	return row

func _actions(body: VBoxContainer) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 10)
	body.add_child(row)
	return row

func _button(row: HBoxContainer, label: String, callback: Callable, primary := false) -> Button:
	var action := App.button(label, 16, primary)
	action.custom_minimum_size.y = 46
	action.pressed.connect(callback, CONNECT_DEFERRED)
	row.add_child(action)
	return action

func _focus(button: Button) -> void:
	if not App.touch_ui():
		button.grab_focus.call_deferred()

func _description(value: String) -> Label:
	var copy := App.body_label(value, 17, MUTED)
	copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return copy

func _image_at(texture: Texture2D, bounds: Rect2) -> TextureRect:
	var art := _image(texture)
	_anchors(art, bounds)
	content.add_child(art)
	return art

func _image(texture: Texture2D) -> TextureRect:
	var art := TextureRect.new()
	art.texture = texture
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if texture == BOX:
		art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return art

func _anchors(control: Control, rect: Rect2) -> void:
	control.anchor_left = rect.position.x
	control.anchor_top = rect.position.y
	control.anchor_right = rect.end.x
	control.anchor_bottom = rect.end.y
