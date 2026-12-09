extends Control

const Store := preload("res://Scripts/ProfileStore.gd")
const Route := Store.Cognition
const View := preload("res://Scripts/SquadView.gd")
const Squads := preload("res://Scripts/SquadRules.gd")
const Portrait := preload("res://Scripts/RecruitPortrait.gd")
const Rewards := preload("res://Scripts/CognitionRewards.gd")
const Light := preload("res://Scripts/FeedbackLight.gd")
const PANEL_EDGE := Color("676280")
const CLAIMED_EDGE := Color("5c978e")
const LAVENDER := Color("d9c6f7")
const LIT := Light.REWARD
const INK := Rewards.INK
const MUTED := Rewards.MUTED
const CURRENCY := Rewards.CURRENCY

var account := ""
var profile: Dictionary
var state: Dictionary
var defs := Squads.by_key()
var balance: Label
var summary: Label
var status: Label
var scroll: ScrollContainer
var stations: HBoxContainer
var open_button: Button
var history_button: Button
var previous: Button
var following: Button
var dev_amount: SpinBox
var confirm: ConfirmationDialog
var frame: MarginContainer
var overlay: Control
var inventory_count: Label
var focus_station_after := -1
var route_progress: ProgressBar

func setup(_main: Control, _args: Dictionary) -> void:
	account = Profiles.store.active_id()
	Rewards.backdrop(self, Color("080e1caa"))
	frame = MarginContainer.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 36)
	add_child(frame)
	var page_scroll := App.scroll()
	page_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	frame.add_child(page_scroll)
	var page := View.column(page_scroll)
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 20)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	page.add_child(header)
	var back := App.button("← 返回", 16)
	back.custom_minimum_size = Vector2(100, 44)
	back.pressed.connect(func(): App.goto("menu"))
	header.add_child(back)
	var title := App.title("认知模块", 34, INK)
	App.set_font_role(title, 36)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	balance = App.make_label("", 19, LIT)
	header.add_child(balance)
	var accounts := App.button("玩家账号", 15)
	accounts.pressed.connect(func(): App.goto("profiles"))
	header.add_child(accounts)

	var inventory := App.vgrad_panel(Color("2d2742ef"), Color("161c30fb"), PANEL_EDGE, 22, 20, LAVENDER)
	inventory.emboss = 0.0
	page.add_child(inventory)
	var inventory_row := HBoxContainer.new()
	inventory_row.add_theme_constant_override("separation", 24)
	inventory.add_child(inventory_row)
	var box_info := View.column(inventory_row)
	box_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box_info.alignment = BoxContainer.ALIGNMENT_CENTER
	var box_title := App.title("惊喜奖励箱", 32, INK)
	App.set_font_role(box_title, 38)
	box_info.add_child(box_title)
	inventory_count = App.body_label("", 17, LAVENDER)
	App.set_font_role(inventory_count, 23)
	box_info.add_child(inventory_count)
	status = App.body_label("", 15, MUTED)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box_info.add_child(status)

	var box_slot := Control.new()
	box_slot.custom_minimum_size = Vector2(252, 138)
	box_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box_slot.draw.connect(_draw_box_slot.bind(box_slot))
	box_slot.resized.connect(box_slot.queue_redraw)
	inventory_row.add_child(box_slot)
	var halo := _add_image(box_slot, Rewards.FLARE, Vector2(246, 102))
	halo.modulate = Color("b49fff65")
	_add_image(box_slot, Rewards.BOX, Vector2(128, 128))
	var inventory_actions := View.column(inventory_row)
	inventory_actions.size_flags_horizontal = Control.SIZE_SHRINK_END
	inventory_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	inventory_actions.add_theme_constant_override("separation", 9)
	open_button = App.button("预览并开启", 17, true)
	open_button.name = "OpenCognitionBox"
	open_button.custom_minimum_size = Vector2(244, 54)
	open_button.pressed.connect(_open_box, CONNECT_DEFERRED)
	inventory_actions.add_child(open_button)
	history_button = App.button("奖励记录", 15)
	history_button.custom_minimum_size.y = 46
	history_button.pressed.connect(_show_history, CONNECT_DEFERRED)
	inventory_actions.add_child(history_button)

	var course := App.vgrad_panel(Color("22273af8"), Color("121929fc"), PANEL_EDGE, 20, 18)
	course.emboss = 0.0
	course.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(course)
	var body := View.column(course)
	body.add_theme_constant_override("separation", 12)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	body.add_child(top)
	var heading := App.title("通行证路径", 24, INK)
	App.set_font_role(heading, 29)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(heading)
	route_progress = ProgressBar.new()
	route_progress.show_percentage = false
	route_progress.max_value = Route.STATIONS.size()
	route_progress.custom_minimum_size = Vector2(128, 5)
	route_progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var track := StyleBoxFlat.new()
	track.bg_color = Color("3c3a54")
	var fill := StyleBoxFlat.new()
	fill.bg_color = LAVENDER
	route_progress.add_theme_stylebox_override("background", track)
	route_progress.add_theme_stylebox_override("fill", fill)
	top.add_child(route_progress)
	summary = App.make_label("", 16, MUTED)
	top.add_child(summary)
	previous = App.button("←", 20)
	following = App.button("→", 20)
	for button in [previous, following]:
		button.custom_minimum_size = Vector2(44, 44)
		top.add_child(button)
	previous.tooltip_text = "查看前方已走过的站点"
	following.tooltip_text = "查看后续站点"
	previous.pressed.connect(func(): scroll.scroll_horizontal -= 236)
	following.pressed.connect(func(): scroll.scroll_horizontal += 236)

	var ground := Control.new()
	ground.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ground.custom_minimum_size.y = 306
	body.add_child(ground)
	scroll = App.scroll()
	scroll.name = "CognitionRoute"
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	ground.add_child(scroll)
	stations = HBoxContainer.new()
	stations.name = "Stations"
	stations.add_theme_constant_override("separation", 14)
	stations.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stations.minimum_size_changed.connect(func():
		ground.custom_minimum_size.y = maxf(306, stations.get_combined_minimum_size().y + 18))
	scroll.add_child(stations)
	scroll.get_h_scroll_bar().value_changed.connect(func(_value): _sync_navigation())
	scroll.get_h_scroll_bar().changed.connect(_sync_navigation)

	if OS.has_feature("editor") or OS.has_feature("cognition_dev"):
		_add_dev_controls(page)
	var progress: Dictionary = Profiles.store.profile(account).get("cognition", {})
	_refresh(int(progress.get("stations", 0)))
	if not Profiles.store.warning.is_empty():
		status.text = Profiles.store.warning
	elif profile.is_empty():
		status.text = "请在玩家账号中建立档案，再解锁站点。"
	else:
		var last: String = state.opened.back() if not state.opened.is_empty() else ""
		status.text = "解锁通行证站点可领取奖励箱。" if state.opened.is_empty() else "最近开箱 · " + _box_result(last)
	if not App.touch_ui():
		if profile.is_empty():
			back.grab_focus.call_deferred()
		else:
			focus_station_after = int(state.stations)
			_restore_reward_focus.call_deferred(weakref(open_button))

func _sync_navigation() -> void:
	var bar := scroll.get_h_scroll_bar()
	previous.disabled = bar.value <= 0
	following.disabled = bar.value >= bar.max_value - bar.page - 1

func _refresh(focus_station := -1) -> void:
	profile = Profiles.store.profile(account)
	state = profile.get("cognition", Route.fresh(""))
	var completed := int(state.stations)
	balance.text = "未启用档案" if profile.is_empty() else "%s   ·   合成玉 %d" % [profile.nick, profile.orundum]
	balance.clip_text = true
	balance.custom_minimum_size.x = 170
	balance.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	balance.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	balance.tooltip_text = balance.text
	route_progress.value = completed
	summary.text = "%d / %d 站已领取" % [completed, Route.STATIONS.size()]
	inventory_count.text = "%d 箱待开启 · %d 箱已开启" % [state.boxes, state.opened.size()]
	open_button.disabled = profile.is_empty() or state.boxes == 0 or Profiles.store._blocked
	Rewards.emphasize(open_button)
	history_button.disabled = profile.is_empty()
	var scroll_before := scroll.scroll_horizontal
	View.clear(stations)
	for index in Route.STATIONS.size():
		stations.add_child(_station_card(index, completed))
	scroll.set_deferred("scroll_horizontal", scroll_before)
	if focus_station >= 0:
		var focus: Control = stations.get_child(mini(focus_station, stations.get_child_count() - 1))
		scroll.ensure_control_visible.call_deferred(focus)
	_sync_navigation.call_deferred()

func _station_card(index: int, completed: int) -> Control:
	var station: Dictionary = Route.STATIONS[index]
	var current := index == completed
	var visited := index < completed
	var border := LIT if current else (CLAIMED_EDGE if visited else PANEL_EDGE)
	var card := App.chamfer_card(16, 0.95, border, border.darkened(0.18), 13)
	card.name = "CognitionStation_%02d" % (index + 1)
	card.set("fill", Color("372f3d") if current else Color("242a3c"))
	card.set("fill_end", Color("231e31") if current else Color("171f30"))
	card.custom_minimum_size = Vector2(228, 254)
	App.deco(card, {"emboss": 0.0, "brackets": current, "reg": false, "ruler": false})
	var col := View.column(card)
	col.add_theme_constant_override("separation", 5)
	col.add_child(App.body_label("第 %02d 站" % (index + 1), 14, LIT if current else MUTED))
	var visual := Control.new()
	visual.custom_minimum_size.y = 82
	visual.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(visual)
	var name := ""
	var detail := ""
	if station.has("operator"):
		var def: Dictionary = defs[station.operator]
		name = def.name
		detail = "干员 · %d 星%s" % [Rewards.STARS[def.key], " · 仅合作" if def.get("coopOnly", false) else ""]
		var avatar := Portrait.new(def.avatar, def.key, border)
		avatar.scale = Vector2.ONE * (82.0 / Portrait.FRAME.y)
		avatar.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		avatar.offset_left = -41
		avatar.offset_top = -41
		visual.add_child(avatar)
	elif station.has("refund"):
		name = "合成玉补给"
		detail = "材料 · 返还 %d 合成玉" % station.refund
		_add_image(visual, CURRENCY, Vector2(88, 72))
	else:
		name = "惊喜奖励箱"
		detail = "奖励箱 · ×1"
		_add_image(visual, Rewards.BOX, Vector2(78, 78))
	var title := App.title(name, 22, INK)
	App.set_font_role(title, 25)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var caption := App.make_label(detail, 14, MUTED)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(caption)
	var price := App.body_label("%d 合成玉" % station.cost, 17, LIT if current else LAVENDER)
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(price)
	var action := App.button("解锁本站", 16, current)
	action.name = "UnlockStation"
	action.custom_minimum_size.y = 42
	var affordable: bool = not profile.is_empty() and profile.orundum >= station.cost
	action.text = "✓ 已领取" if visited else ("待前站解锁" if not current else ("领取本站奖励" if affordable else "合成玉不足"))
	if current and profile.is_empty():
		action.text = "请先启用档案"
	action.disabled = not current or not affordable or Profiles.store._blocked
	if current:
		Rewards.emphasize(action)
	else:
		action.add_theme_color_override("font_disabled_color", Light.MATERIAL if visited else MUTED)
	action.pressed.connect(_unlock_station.bind(index, action), CONNECT_DEFERRED)
	col.add_child(action)
	return card

func _add_image(visual: Control, texture: Texture2D, dimensions: Vector2) -> TextureRect:
	var art := TextureRect.new()
	art.texture = texture
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if texture == Rewards.BOX:
		art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	art.offset_left = -dimensions.x / 2
	art.offset_right = dimensions.x / 2
	art.offset_top = -dimensions.y / 2
	art.offset_bottom = dimensions.y / 2
	visual.add_child(art)
	return art

func _draw_box_slot(slot: Control) -> void:
	var center := slot.size * 0.5
	slot.draw_circle(center, 69.0, Color("101325"), true, -1.0, true)
	slot.draw_arc(center, 69.0, 0.0, TAU, 48, Color("9c86c9"), 1.5, true)
	slot.draw_arc(center, 75.0, -PI * 0.65, PI * 0.65, 32, Color("a78ac280"), 1.0, true)

func _account_current() -> bool:
	if not account.is_empty() and account == Profiles.store.active_id():
		return true
	if is_instance_valid(overlay):
		overlay._close()
	status.text = "当前档案已切换。请重新进入认知模块。"
	return false

func _unlock_station(index: int, origin: Button) -> void:
	if not _account_current():
		return
	var station: Dictionary = Route.STATIONS[index]
	if not station.has("operator"):
		_commit_station(index)
		return
	var def: Dictionary = defs[station.operator]
	var reward := _reward_overlay(origin)
	reward.preview("确认招募", "消耗 %d 合成玉招募 %s。\n当前余额 %d 合成玉%s。" %
		[station.cost, def.name, profile.orundum, " · 仅限合作模式" if def.get("coopOnly", false) else ""],
		App.avatar_texture(def.avatar), {"确认招募": _commit_station.bind(index)})

func _commit_station(index: int) -> void:
	if not _account_current():
		return
	var before := Profiles.store.unlocked_operators(account)
	var result := Profiles.store.unlock_cognition_station(account, index)
	if not result.ok:
		_transaction_error(result.error)
		return
	status.text = "第 %02d 站奖励已领取。" % (index + 1)
	focus_station_after = index + 1
	var reward := overlay if is_instance_valid(overlay) else _reward_overlay(open_button)
	var items: Array[Dictionary] = [_station_reward(index)]
	reward.present(items, _new_operators(before, result), "第 %02d 站 · 合成玉余额 %d" %
		[index + 1, Profiles.store.profile(account).orundum])
	_refresh.call_deferred()

func _open_box() -> void:
	if is_instance_valid(overlay) or not _account_current() or open_button.disabled:
		return
	var count := int(state.boxes)
	var index := int(state.opened.size())
	var reward := _reward_overlay(open_button)
	var options := {"开启 1 箱": _commit_boxes.bind(index, 1)}
	if count > 1:
		options["开启全部 %d 箱" % count] = _commit_boxes.bind(index, count)
	var pool := PackedStringArray(state.pool.map(func(key): return defs[key].name))
	var pool_text := "剩余干员：%s。\n每位干员仅可获得一次。箱池领完后，每箱返还 %d 合成玉。" % [
		"、".join(pool), Route.BOX_REFUND] if not pool.is_empty() else "箱池已领完。每箱返还 %d 合成玉。" % Route.BOX_REFUND
	reward.preview("开箱预览", "%d 箱待开启\n%s" % [count, pool_text], Rewards.BOX, options)

func _commit_boxes(index: int, count: int) -> void:
	if not _account_current():
		return
	var before := Profiles.store.unlocked_operators(account)
	var result := Profiles.store.open_cognition_boxes(account, index, count)
	if not result.ok:
		_transaction_error(result.error)
		return
	var items: Array[Dictionary] = []
	for offset in result.operators.size():
		items.append(_box_reward(index + offset, result.operators[offset]))
	status.text = _box_result(result.operators[0]) if count == 1 else "%d 箱奖励已入库。" % count
	overlay.present(items, _new_operators(before, result), "开启 %d 箱 · 合成玉余额 %d" % [count, result.balance])
	_refresh.call_deferred()

func _transaction_error(message: String) -> void:
	if is_instance_valid(overlay):
		overlay._close()
	status.text = message
	_refresh.call_deferred()

func _new_operators(before: Array, result: Dictionary) -> Array:
	if result.get("repeat", false):
		return []
	return Profiles.store.unlocked_operators(account).filter(func(key): return key not in before)

func _reward_overlay(origin: Control) -> Control:
	var origin_ref := weakref(origin)
	overlay = Rewards.new()
	add_child(overlay)
	frame.hide()
	overlay.closed.connect(func():
		overlay = null
		frame.show()
		_restore_reward_focus.call_deferred(origin_ref))
	return overlay

func _restore_reward_focus(origin_ref: WeakRef) -> void:
	var origin := origin_ref.get_ref() as Button
	var focus: Control = history_button if open_button.disabled else open_button
	if focus_station_after >= 0:
		var card: Control = stations.get_child(mini(focus_station_after, stations.get_child_count() - 1))
		scroll.ensure_control_visible(card)
		var action: Button = card.find_child("UnlockStation", true, false)
		if not action.disabled:
			focus = action
		focus_station_after = -1
	elif is_instance_valid(origin) and origin.is_inside_tree() and not origin.disabled:
		focus = origin
	if not App.touch_ui():
		focus.grab_focus()

func _station_reward(index: int) -> Dictionary:
	var station: Dictionary = Route.STATIONS[index]
	var source := "通行证 · 第 %02d 站" % (index + 1)
	if station.has("operator"):
		return {"operator": defs[station.operator], "source": source}
	if station.has("box"):
		return {"boxes": 1, "source": source}
	return {"orundum": station.refund, "source": source}

func _box_reward(index: int, key: String) -> Dictionary:
	var source := "惊喜奖励箱 · 第 %d 箱" % (index + 1)
	if key.is_empty():
		return {"orundum": Route.BOX_REFUND, "source": source + " · 箱池领完"}
	return {"operator": defs[key], "source": source}

func _box_result(key: String) -> String:
	return "箱池已空，返还 %d 合成玉" % Route.BOX_REFUND if key.is_empty() else "已解锁干员「%s」" % defs[key].name

func _show_history() -> void:
	if is_instance_valid(overlay):
		return
	var items: Array[Dictionary] = []
	for i in range(state.opened.size() - 1, -1, -1):
		items.append(_box_reward(i, state.opened[i]))
	for i in range(int(state.stations) - 1, -1, -1):
		items.append(_station_reward(i))
	_reward_overlay(history_button).history(items)

func _add_dev_controls(page: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	page.add_child(row)
	row.add_child(App.latin("DEV", 14, LAVENDER))
	dev_amount = SpinBox.new()
	dev_amount.name = "DevOrundumAmount"
	dev_amount.min_value = -1000000
	dev_amount.max_value = 1000000
	dev_amount.custom_minimum_size = Vector2(120, 42)
	dev_amount.value = 100
	row.add_child(dev_amount)
	var request := App.button("DEV 调整合成玉", 15)
	request.name = "DevOrundum"
	request.disabled = account.is_empty() or Profiles.store._blocked
	row.add_child(request)
	confirm = ConfirmationDialog.new()
	confirm.title = "DEV 调整确认"
	confirm.ok_button_text = "确认调账"
	confirm.cancel_button_text = "取消"
	add_child(confirm)
	request.pressed.connect(func():
		dev_amount.apply()
		var delta := int(dev_amount.value)
		if delta == 0 or not _account_current():
			return
		confirm.set_meta("delta", delta)
		confirm.set_meta("receipt", Store.new_id())
		confirm.dialog_text = "确认将「%s」的合成玉调整 %+d？" % [profile.nick, delta]
		confirm.popup_centered())
	confirm.confirmed.connect(func():
		if not _account_current():
			return
		var result := Profiles.store.grant_orundum(account, int(confirm.get_meta("delta")),
			"认知模块 DEV 调账", String(confirm.get_meta("receipt")))
		status.text = "DEV 调账已记入收据。" if result.ok else result.error
		if result.ok:
			_refresh.call_deferred())
