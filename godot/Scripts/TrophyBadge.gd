extends HBoxContainer

const Store := preload("res://Scripts/ProfileStore.gd")
var _store: Store
var _operator: String
var _icon := TextureRect.new()
var _count := Label.new()

func _init(store: Store, operator: String) -> void:
	_store = store
	_operator = operator
	name = "Trophy_" + operator
	alignment = BoxContainer.ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.custom_minimum_size = Vector2(23, 23)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_icon)
	_count.add_theme_font_size_override("font_size", 15)
	_count.add_theme_color_override("font_color", Color("#ebc874"))
	_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_count)
	_store.trophies_changed.connect(_refresh)
	_refresh()

func _refresh() -> void:
	var cups := _store.cups(_store.active_id(), _operator)
	var tier := Store.Trophies.level(cups)
	_icon.texture = load("res://Assets/Trophies/level%d.png" % tier)
	_count.text = str(cups)
	tooltip_text = "奖杯 %d · 等级 %d" % [cups, tier]
