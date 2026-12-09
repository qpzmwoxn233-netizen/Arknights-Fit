extends SceneTree
const Rules := preload("res://Scripts/SquadRules.gd")
const Store := preload("res://Scripts/ProfileStore.gd")
const Progression := preload("res://Tests/CognitionFixture.gd")
var checks := 0
var fails := 0
var folder := "user://preset-test-%s" % Store.new_id()

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		printerr("[FAIL SQUAD] ", label)

func _json(path: String, snapshot: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(snapshot))
	f.close()

func _run() -> void:
	DirAccess.make_dir_absolute(folder)
	var path := folder + "/profiles.json"
	var a := Store.new_id()
	var b := Store.new_id()
	var run_id := Store.new_id()
	var old := {"version": 1, "revision": 22, "active": a, "profiles": {
		a: {"nick": "甲账号", "orundum": 45}, b: {"nick": "乙账号", "orundum": 0}}, "receipts": {run_id: {"profile": a, "amount": 45}}}
	var older := old.duplicate(true)
	older.revision = 21
	older.active = b
	_json(path, older)
	_json(path + ".bak", old)
	var store := Store.new(path)
	check(store.active_id() == a and store.profile(a).orundum == 45 and store.squads(a).is_empty() and store.warning.is_empty(), "两份 V1 扫描后选最新，迁移保留余额和当前账号")
	check(JSON.parse_string(FileAccess.get_file_as_string(path + ".bak")).version == 1, "读取旧档时不直接覆盖磁盘旧槽")
	var defs := Rules.candidates()
	var keys: Array = defs.slice(0,8).map(func(d): return d.key)
	var other: Array = defs.slice(1,9).map(func(d): return d.key)
	check(Progression.unlock_through(store, a, 4) and Progression.unlock_through(store, b, 4), "解锁陈后可用另一份八人名单")
	var duplicate := keys.duplicate(); duplicate[0] = keys[1]
	var token := keys.duplicate(); token[0] = GameData.DATA.CHARACTERS.filter(func(d): return d.get("token", false))[0].key
	var invalid := keys.duplicate(); invalid[2] = "previously_removed_unit"
	for bad in [keys.slice(0,7), defs.slice(0,9).map(func(d): return d.key), duplicate, token, invalid]:
		check(not Rules.valid(bad) and not store.save_squad(a, "", "无效名单", bad).ok, "出战与保存共用的规则拒绝无效八人名单")
	var first := store.save_squad(a, "", "第一梯队", keys)
	var second := store.save_squad(a, "", "第二梯队", other)
	var third := store.save_squad(b, "", "第一梯队", other)
	check(first.ok and second.ok and third.ok and store.squads(a).size() == 2 and store.squads(b).size() == 1, "两支队共用成员，跨账号允许同名")
	if not first.ok or not second.ok or not third.ok:
		return _finish()
	check(not store.save_squad(a, "", "第一梯队", other).ok and not store.save_squad(a, "", "坏\n名称", keys).ok, "同档重名及无效队名被拒")
	check(store.squad(b, first.id).is_empty() and not store.delete_squad(b, first.id).ok and not store.save_squad(b, first.id, "借用", keys).ok, "明确的账号 ID 隔离读取、改名和删除")
	var detached := store.squads(a)
	detached[first.id].keys.clear()
	var detached_profile := store.profile(a)
	detached_profile.squads[first.id].keys.clear()
	check(store.squad(a, first.id).keys == keys, "账号和全部队伍的视图都是深拷贝")
	var renamed := store.save_squad(a, first.id, "先锋战备", other)
	check(renamed.ok and renamed.id == first.id and store.squad(a, first.id).keys == other, "改名与编辑保留队伍 ID")
	var tmp: String = (path + ".bak" if store._slot == path else path) + ".tmp"
	DirAccess.make_dir_absolute(tmp)
	check(not store.save_squad(a, first.id, "失败名称", keys).ok and not store.delete_squad(a, first.id).ok and not store.save_squad(a, "", "失败的新队", keys).ok, "真实 I/O 故障拒绝新建、更新和删除")
	check(store.squad(a, first.id).name == "先锋战备" and Store.new(path).squad(a, first.id).keys == other, "提交失败内存和磁盘都保留上次成功内容")
	DirAccess.remove_absolute(tmp)
	store = Store.new(path)
	check(store.active_id() == a and store.profile(a).orundum == 45 and store.settle(run_id, a, 45).ok and store.profile(a).orundum == 45, "重开仍有队伍与旧收据，旧对局不重复入账")
	var obsolete := store._data.duplicate(true)
	obsolete.revision += 1
	obsolete.profiles[a].squads[first.id].keys = invalid
	_json(path, obsolete)
	store = Store.new(path)
	check(store.warning.is_empty() and store.profile(a).orundum == 45 and Rules.invalid_slots(store.squad(a, first.id).keys) == [2], "失效角色不损坏账号，准确定位第 3 槽")
	check(store.save_squad(a, first.id, "先锋战备", keys).ok and Rules.valid(store.squad(a, first.id).keys), "手选替补后按原队 ID 保存修复")
	check(store.delete_squad(a, second.id).ok and store.squads(a).size() == 1 and store.squads(b).size() == 1 and store.profile(a).orundum == 45, "删除只移除指定队伍")
	var future := store._data.duplicate(true)
	future.version = Store.VERSION + 1
	future.revision += 1
	var future_path: String = path if store._slot != path else path + ".bak"
	_json(future_path, future)
	store = Store.new(path)
	check(store.warning.contains("更新版本") and not store.save_squad(a, first.id, "未来挡住", keys).ok and not store.delete_squad(a, first.id).ok, "遇到未来版本保护两个槽，不提交队伍更改")
	check(JSON.parse_string(FileAccess.get_file_as_string(future_path)).version == future.version, "不覆盖未来版本数据")
	_finish()

func _finish() -> void:
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("Squad store: %d checks, %d failed" % [checks, fails])
	quit(0 if fails == 0 else 1)
