extends Control
## Owns an isolated draft; every operation is scoped to the account captured when opening this page.
const Rules := preload("res://Scripts/SquadRules.gd")
const View := preload("res://Scripts/SquadView.gd")
const Picker := preload("res://Scripts/SquadPicker.gd")
var profile_id := ""
var return_team := {}
var body: VBoxContainer
var status: Label
var editor: Picker
var form: LineEdit
var save_btn: Button
var squad_id := ""
var delete_box: PanelContainer

func setup(_main: Control, args: Dictionary) -> void:
	profile_id = Profiles.store.active_id()
	return_team = args.get("return_team", {}).duplicate(true)
	var page := View.page(self)
	page.add_child(App.latin("RHODES ISLAND  /  SQUAD ARCHIVE", 11, App.DIM))
	var head := HBoxContainer.new()
	page.add_child(head)
	var back := App.button("返回账号" if return_team.is_empty() else "返回出战准备", 16)
	back.pressed.connect(_back)
	head.add_child(back)
	var title := App.title("预设编队", 31)
	head.add_child(title)
	var identity := App.make_label("档案 · " + String(Profiles.store.profile(profile_id).get("nick", "尚未建立")), 17, App.GOLD)
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	identity.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(identity)
	page.add_child(App.hline(App.LINE2))
	body = View.column(page)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	status = App.make_label("", 15, App.TEXT)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(status)
	_list()

func _current() -> bool:
	if not profile_id.is_empty() and profile_id == Profiles.store.active_id():
		return true
	status.text = "档案未启用或已切换，请返回重新进入。"
	return false

func _back() -> void:
	if return_team.is_empty():
		App.goto("profiles")
	else:
		App.goto("team", return_team.duplicate(true))

func _list() -> void:
	View.clear(body)
	delete_box = null
	editor = null
	squad_id = ""
	if not _current():
		return
	var records := Profiles.store.squads(profile_id)
	var new_btn := App.button("创建第一支编队" if records.is_empty() else "创建编队", 17, true)
	new_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	new_btn.pressed.connect(func(): _edit.call_deferred(""))
	body.add_child(new_btn)
	if records.is_empty():
		body.add_child(App.title("暂未归档编队", 24))
		body.add_child(App.make_label("选满 8 名不同干员并命名，下次出战即可直接使用。", 17, App.DIM))
		return
	var sc := View.scroll(body)
	var list := View.column(sc)
	var unlocked := Profiles.store.unlocked_operators(profile_id)
	for id in records:
		var entry: Dictionary = records[id]
		var panel := App.vgrad_panel(Color("283542"), Color("15202a"), App.LINE2, 12, 16, App.GOLD_DIM)
		list.add_child(panel)
		var card := View.preset_card(entry.name, entry.keys, false, unlocked)
		panel.add_child(card)
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_END
		card.add_child(row)
		var edit := App.button("查看 / 编辑" if Rules.valid(entry.keys, unlocked) else "修复编队", 15)
		edit.name = "EditSquad_" + id
		edit.pressed.connect(func(): _edit.call_deferred(id))
		row.add_child(edit)
		var remove := App.button("删除", 15)
		remove.name = "DeleteSquad_" + id
		remove.pressed.connect(func(): _confirm_delete(id, entry.name, card, sc))
		row.add_child(remove)

func _edit(id: String) -> void:
	if not _current():
		return
	var entry := Profiles.store.squad(profile_id, id)
	if not id.is_empty() and entry.is_empty():
		status.text = "未找到该编队。"
		return
	View.clear(body)
	status.text = ""
	squad_id = id
	var head := HBoxContainer.new()
	body.add_child(head)
	var heading := App.title("新建编队" if id.is_empty() else "编辑 · " + String(entry.name), 22)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.clip_text = true
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(heading)
	head.add_child(App.make_label("队名", 16, App.DIM))
	form = LineEdit.new()
	form.name = "SquadName"
	form.custom_minimum_size = Vector2(400, 46)
	form.text = entry.get("name", "")
	form.placeholder_text = "输入队名（1–20 字）"
	App.set_ui_font_size(form, 17)
	head.add_child(form)
	var keys: Array = entry.get("keys", [])
	var review := Rules.inspect_roster(keys, Profiles.store.unlocked_operators(profile_id))
	var broken: Array[int] = review.unusable
	broken.append_array(review.locked)
	# Keep every selectable member, including suit overflow, for the player to edit.
	var draft := []
	for i in keys.size():
		if i not in broken and draft.size() < Rules.NEED:
			draft.append(keys[i])
	if not entry.is_empty() and keys.size() < Rules.NEED:
		for i in range(keys.size(), Rules.NEED):
			broken.append(i)
	editor = Picker.new()
	body.add_child(editor)
	editor.build(draft, broken, Profiles.store)
	if not review.locked.is_empty():
		status.text = review.error
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	body.add_child(foot)
	var cancel := App.button("取消编辑", 16)
	cancel.pressed.connect(func(): status.text = "未保存的修改已丢弃。"; _list.call_deferred())
	foot.add_child(cancel)
	save_btn = App.button("保存编队", 17, true)
	save_btn.pressed.connect(_save)
	foot.add_child(save_btn)
	editor.updated.connect(_refresh_save)
	form.text_changed.connect(func(_value): _refresh_save())
	_refresh_save()

func _refresh_save() -> void:
	save_btn.disabled = not Rules.valid(editor.picked, Profiles.store.unlocked_operators(profile_id)) or form.text.strip_edges().is_empty()

func _save() -> void:
	if not _current() or not is_instance_valid(editor):
		return
	var result := Profiles.store.save_squad(profile_id, squad_id, form.text, editor.picked)
	status.text = "编队已保存。" if result.ok else String(result.error)
	if result.ok:
		_list.call_deferred()

func _confirm_delete(id: String, label: String, parent: Control, sc: ScrollContainer) -> void:
	if is_instance_valid(delete_box):
		delete_box.get_parent().remove_child(delete_box)
		delete_box.queue_free()
	delete_box = App.vgrad_panel(Color("442e31"), Color("241c25"), App.ALERT, 10)
	parent.add_child(delete_box)
	var col := View.column(delete_box)
	var question := App.make_label("删除「%s」？此操作仅移除此编队。" % label, 16)
	question.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(question)
	var row := HBoxContainer.new()
	col.add_child(row)
	var cancel := App.button("取消删除", 15)
	cancel.pressed.connect(func(): delete_box.hide())
	row.add_child(cancel)
	var confirm := App.button("确认删除编队", 15, true)
	confirm.pressed.connect(func():
		if not _current():
			return
		var result := Profiles.store.delete_squad(profile_id, id)
		status.text = "编队已删除。" if result.ok else result.error
		if result.ok:
			_list.call_deferred())
	row.add_child(confirm)
	sc.ensure_control_visible.call_deferred(confirm)
