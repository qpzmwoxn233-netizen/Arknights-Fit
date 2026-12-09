extends RefCounted
## Versioned local store. Two alternating slots: a failed replacement never touches the active slot.
const VERSION := 4
const Trophies := preload("res://Scripts/OperatorTrophies.gd")
const Cognition := preload("res://Scripts/Cognition.gd")
signal trophies_changed
const NICK_LIMIT := 20
const NICK_ERROR := "昵称需为 1 至 20 个可显示字符。"
static var _edge_spaces := RegEx.create_from_string("^\\p{Zs}+|\\p{Zs}+$")
const Squads := preload("res://Scripts/SquadRules.gd")
const MAX_NUMBER := 1_000_000_000_000
var path: String
var warning := ""
var _slot := ""
var _data: Dictionary = {}
var _blocked := false

func _init(file := "user://profiles.json") -> void:
	path = file
	reload()

static func new_id() -> String:
	# OS CSPRNG: never shares the battle, map or UI random streams.
	return Crypto.new().generate_random_bytes(16).hex_encode()

static func _id_ok(id: Variant) -> bool:
	return id is String and id.length() == 32 and id.is_valid_hex_number(false)

static func _counter_ok(n: Variant) -> bool:
	return (n is int or n is float) and n >= 0 and n <= MAX_NUMBER and floorf(n) == n

static func _nickname_ok(nick: Variant) -> bool:
	if not nick is String or nick != nick.strip_edges() or nick.is_empty() or nick.length() > NICK_LIMIT:
		return false
	for i in nick.length():
		var ch: int = nick.unicode_at(i)
		if ch < 32 or ch in [0x2028, 0x2029] or (ch >= 0x7f and ch <= 0x9f) or (ch >= 0x202a and ch <= 0x202e) or (ch >= 0x2066 and ch <= 0x2069):
			return false
	return true

static func player_name(raw: Variant) -> String:
	if not raw is String:
		return ""
	var nick := _edge_spaces.sub(raw.strip_edges(), "", true)
	return nick if _nickname_ok(nick) else ""

func _valid(d: Variant) -> bool:
	if not d is Dictionary or not _counter_ok(d.get("version")) or d.version < 1 or d.version > VERSION or not _counter_ok(d.get("revision")) or not d.get("active") is String:
		return false
	if not d.get("profiles") is Dictionary or not d.get("receipts") is Dictionary:
		return false
	var totals := {}
	var names := {}
	var cognition_receipts := {}
	for id in d.profiles:
		var p: Variant = d.profiles[id]
		if not _id_ok(id) or not p is Dictionary or not _nickname_ok(p.get("nick")) or not _counter_ok(p.get("orundum")):
			return false
		var name_key: String = p.nick.to_lower()
		if names.has(name_key):
			return false
		names[name_key] = true
		if d.version >= 2 and not _valid_squads(p.get("squads")):
			return false
		if d.version >= 4 and not _valid_cognition(id, p.get("cognition"), cognition_receipts):
			return false
		totals[id] = 0
	if (d.profiles.is_empty() and d.active != "") or (not d.profiles.is_empty() and not d.profiles.has(d.active)):
		return false
	for run in d.receipts:
		var receipt: Variant = d.receipts[run]
		if not _id_ok(run) or not receipt is Dictionary or not _id_ok(receipt.get("profile")) or not totals.has(receipt.profile):
			return false
		var kind: Variant = receipt.get("kind", "")
		var amount: Variant = receipt.get("amount")
		if not _signed_amount_ok(amount):
			return false
		if d.version < 4 or kind == "":
			if not _counter_ok(amount):
				return false
		elif cognition_receipts.has(run):
			var expected: Dictionary = cognition_receipts[run]
			if kind != expected.kind or receipt.profile != expected.profile or amount != expected.amount:
				return false
			cognition_receipts.erase(run)
		elif kind != "dev" or amount == 0 or not _valid_dev_reason(receipt.get("reason")):
			return false
		totals[receipt.profile] += int(receipt.amount)
	if not cognition_receipts.is_empty():
		return false
	for id in totals:
		if totals[id] != d.profiles[id].orundum:
			return false
	return d.version < 3 or Trophies.valid_ledger(d)

static func _signed_amount_ok(amount: Variant) -> bool:
	return (amount is int or amount is float) and _counter_ok(abs(amount))

static func _valid_dev_reason(reason: Variant) -> bool:
	return reason is String and not reason.strip_edges().is_empty() and reason.length() <= 80

func _valid_cognition(id: String, state: Variant, receipts: Dictionary) -> bool:
	if not state is Dictionary or not _id_ok(state.get("seed")) or not _counter_ok(state.get("stations")) or state.stations > Cognition.STATIONS.size():
		return false
	if not _counter_ok(state.get("boxes")) or not state.get("opened") is Array:
		return false
	var replay := Cognition.fresh(state.seed)
	for index in int(state.stations):
		var station: Dictionary = Cognition.STATIONS[index]
		Cognition.reward_station(replay, station)
		receipts[Cognition.receipt_id(id, "station", index)] = {
			"profile": id, "kind": "station", "amount": station.get("refund", 0) - station.cost}
	if state.opened.size() > replay.boxes:
		return false
	for index in state.opened.size():
		var key := Cognition.draw_box(replay)
		if state.opened[index] != key:
			return false
		receipts[Cognition.receipt_id(id, "box", index)] = {
			"profile": id, "kind": "box", "amount": Cognition.BOX_REFUND if key.is_empty() else 0}
	return state.boxes == replay.boxes and state.get("pool") == replay.pool and state.get("unlocked") == replay.unlocked

# Check persisted shape, not today's roster: a removed operator must not invalidate balances.
func _valid_squads(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	var names := {}
	for id in value:
		var squad: Variant = value[id]
		if not _id_ok(id) or not squad is Dictionary or not _nickname_ok(squad.get("name")) or not squad.get("keys") is Array:
			return false
		var name_key: String = squad.name.to_lower()
		if names.has(name_key):
			return false
		names[name_key] = true
		for key in squad.keys:
			if not key is String:
				return false
	return true

func reload() -> void:
	_slot = ""
	_blocked = false
	warning = ""
	_data = {"version": VERSION, "revision": 0, "active": "", "profiles": {}, "receipts": {},
		"station": new_id(), "trophy_host": {}, "trophy_local": {}}
	var damaged := false
	var future_version := false
	for file in [path, path + ".bak"]:
		if not FileAccess.file_exists(file):
			continue
		var value: Variant = _read(file)
		if value is Dictionary and _counter_ok(value.get("version")) and value.version > VERSION:
			future_version = true
		if not _valid(value):
			damaged = true
			continue
		if _slot == "" or value.revision > _data.revision:
			_slot = file
			_data = value
	# Upgrade only the best readable snapshot in memory; the next commit saves it.
	if _data.version == 1:
		for p in _data.profiles.values():
			p["squads"] = {}
	if _data.version < 3:
		_data.merge({"station": new_id(), "trophy_host": {}, "trophy_local": {}})
		for p in _data.profiles.values():
			p.merge({"cups": {}, "claim_secret": new_id()})
	if _data.version < 4:
		for id in _data.profiles:
			# The same legacy snapshot may be reopened before its first commit.
			_data.profiles[id].cognition = Cognition.fresh(Cognition.receipt_id(id, "seed", 0))
		_data.version = VERSION
	if future_version or (damaged and _slot == ""):
		_blocked = true
		warning = "存在更新版本的档案，当前版本不会覆盖它。" if future_version else "档案损坏且没有可读备份；已保留原文件并停止写入。"
	elif damaged:
		warning = "一个档案副本不可读取，已载入最近可读的副本。"

func active_id() -> String:
	return _data.active

func profile(id: String) -> Dictionary:
	var result: Dictionary = _data.profiles.get(id, {}).duplicate(true)
	result.erase("claim_secret")
	result.erase("signing_key")
	return result

func ids() -> Array:
	return _data.profiles.keys()

func ensure_active() -> Dictionary:
	if _blocked:
		return {"ok": false, "error": warning}
	if active_id() != "":
		return {"ok": true, "id": active_id()}
	return create("默认档案")

func create(nickname: String) -> Dictionary:
	var nick := player_name(nickname)
	var error := _name_error(nick, "")
	if error != "":
		return {"ok": false, "error": error}
	var id := new_id()
	if not _id_ok(id) or _data.profiles.has(id):
		return {"ok": false, "error": "无法分配档案 ID，请重试。"}
	var next := _data.duplicate(true)
	next.profiles[id] = {"nick": nick, "orundum": 0, "squads": {}, "cups": {}, "claim_secret": new_id(),
		"cognition": Cognition.fresh(new_id())}
	next.active = id
	var result := _commit(next)
	if result.ok:
		result["id"] = id
	return result

func select_profile(id: String) -> Dictionary:
	if not _data.profiles.has(id):
		return {"ok": false, "error": "未找到该档案。"}
	var next := _data.duplicate(true)
	next.active = id
	return _commit(next)

func rename_profile(id: String, nickname: String) -> Dictionary:
	if not _data.profiles.has(id):
		return {"ok": false, "error": "未找到该档案。"}
	var nick := player_name(nickname)
	var error := _name_error(nick, id)
	if error != "":
		return {"ok": false, "error": error}
	var next := _data.duplicate(true)
	next.profiles[id].nick = nick
	return _commit(next)

func _name_error(nick: String, except_id: String) -> String:
	if not _nickname_ok(nick):
		return NICK_ERROR
	for id in _data.profiles:
		if id != except_id and _data.profiles[id].nick.to_lower() == nick.to_lower():
			return "已有同名档案。"
	return ""

func squads(id: String) -> Dictionary:
	if not _data.profiles.has(id):
		return {}
	return _data.profiles[id].squads.duplicate(true)

func unlocked_operators(id: String) -> Array:
	if not _data.profiles.has(id):
		return []
	return _data.profiles[id].cognition.unlocked.duplicate()

func squad(id: String, squad_id: String) -> Dictionary:
	if not _data.profiles.has(id):
		return {}
	return _data.profiles[id].squads.get(squad_id, {}).duplicate(true)

func save_squad(id: String, squad_id: String, name: String, keys: Array) -> Dictionary:
	if not _data.profiles.has(id):
		return {"ok": false, "error": "未找到该档案。"}
	var label := name.strip_edges()
	if not _nickname_ok(label):
		return {"ok": false, "error": "队名需为 1 至 20 个可显示字符。"}
	var roster_error := Squads.roster_error(keys, unlocked_operators(id))
	if not roster_error.is_empty():
		return {"ok": false, "error": roster_error}
	var saved: Dictionary = _data.profiles[id].squads
	if not squad_id.is_empty() and not saved.has(squad_id):
		return {"ok": false, "error": "未找到该编队。"}
	for other in saved:
		if other != squad_id and saved[other].name.to_lower() == label.to_lower():
			return {"ok": false, "error": "本档案已有同名编队。"}
	var new_key := new_id() if squad_id.is_empty() else squad_id
	if not _id_ok(new_key) or (squad_id.is_empty() and saved.has(new_key)):
		return {"ok": false, "error": "无法分配编队 ID，请重试。"}
	var next := _data.duplicate(true)
	next.profiles[id].squads[new_key] = {"name": label, "keys": keys.duplicate()}
	var result := _commit(next)
	if result.ok:
		result["id"] = new_key
	return result

func delete_squad(id: String, squad_id: String) -> Dictionary:
	if not _data.profiles.has(id) or not _data.profiles[id].squads.has(squad_id):
		return {"ok": false, "error": "未找到该档案下的编队。"}
	var next := _data.duplicate(true)
	next.profiles[id].squads.erase(squad_id)
	return _commit(next)

func settle(run_id: String, id: String, amount: int, trophy: Dictionary = {}) -> Dictionary:
	if _blocked:
		return {"ok": false, "error": warning}
	if not _id_ok(run_id) or not _data.profiles.has(id) or not _counter_ok(amount):
		return {"ok": false, "error": "对局、档案或结算数额无效。"}
	var receipt: Dictionary = _data.receipts.get(run_id, {})
	if not trophy.is_empty() and (not Trophies.valid(trophy) or trophy.account != id or trophy.run != run_id):
		return {"ok": false, "error": "奖杯收据无效。"}
	var balance := int(_data.profiles[id].orundum)
	if not receipt.is_empty():
		if receipt.get("kind", "") != "" or receipt.profile != id or receipt.amount != amount or (not trophy.is_empty() and not Trophies.matches(_data.trophy_local.get(Trophies.id(trophy)), trophy)):
			return {"ok": false, "error": "对局编号与已有结算记录不符。"}
		return {"ok": true, "amount": amount, "balance": balance}
	var next := _data.duplicate(true)
	if not trophy.is_empty() and not Trophies.credit(next, trophy):
		return {"ok": false, "error": "奖杯收据无效。"}
	return _post_orundum(next, run_id, id, amount)

func unlock_cognition_station(id: String, index: int) -> Dictionary:
	if not _data.profiles.has(id) or index < 0 or index >= Cognition.STATIONS.size():
		return {"ok": false, "error": "档案或通行证站点无效。"}
	var player: Dictionary = _data.profiles[id]
	if index < player.cognition.stations:
		return {"ok": true, "repeat": true}
	if index > player.cognition.stations:
		return {"ok": false, "error": "请先解锁前一站。"}
	var station: Dictionary = Cognition.STATIONS[index]
	if player.orundum < station.cost:
		return {"ok": false, "error": "合成玉不足。"}
	var next := _data.duplicate(true)
	Cognition.reward_station(next.profiles[id].cognition, station)
	return _post_orundum(next, Cognition.receipt_id(id, "station", index), id,
		int(station.get("refund", 0)) - int(station.cost), {"kind": "station"})

func open_cognition_box(id: String, index: int) -> Dictionary:
	var result := open_cognition_boxes(id, index, 1)
	if result.ok:
		result["operator"] = result.operators[0]
	return result

func open_cognition_boxes(id: String, index: int, count: int) -> Dictionary:
	if not _data.profiles.has(id) or index < 0 or count <= 0:
		return {"ok": false, "error": "档案或开箱编号无效。"}
	var current: Dictionary = _data.profiles[id].cognition
	if index < current.opened.size():
		if count <= current.opened.size() - index:
			var operators: Array = current.opened.slice(index, index + count)
			return {"ok": true, "repeat": true, "operators": operators,
				"amount": operators.count("") * Cognition.BOX_REFUND, "balance": _data.profiles[id].orundum}
		return {"ok": false, "error": "开箱记录已更新，请重新预览。"}
	if index != current.opened.size() or count > current.boxes:
		return {"ok": false, "error": "可开启的惊喜奖励箱数量已变化。"}
	if _blocked:
		return {"ok": false, "error": warning}
	var next := _data.duplicate(true)
	var player: Dictionary = next.profiles[id]
	var operators: Array[String] = []
	var amount := 0
	for offset in count:
		var receipt_id := Cognition.receipt_id(id, "box", index + offset)
		if next.receipts.has(receipt_id):
			return {"ok": false, "error": "收据编号已用于其他结算。"}
		var key := Cognition.draw_box(player.cognition)
		var refund := Cognition.BOX_REFUND if key.is_empty() else 0
		next.receipts[receipt_id] = {"profile": id, "amount": refund, "kind": "box"}
		operators.append(key)
		amount += refund
	var balance := int(player.orundum) + amount
	if not _counter_ok(balance):
		return {"ok": false, "error": "调整后的合成玉超出范围。"}
	player.orundum = balance
	var result := _commit(next)
	if result.ok:
		result.merge({"operators": operators, "amount": amount, "balance": balance})
	return result

func grant_orundum(id: String, delta: int, reason: String, receipt_id := "") -> Dictionary:
	if not (OS.has_feature("editor") or OS.has_feature("cognition_dev")):
		return {"ok": false, "error": "当前构建未启用开发者调账。"}
	if not _data.profiles.has(id) or delta == 0 or not _signed_amount_ok(delta) or not _valid_dev_reason(reason):
		return {"ok": false, "error": "档案、调整数额或开发来源无效。"}
	var entry := {"kind": "dev", "reason": reason}
	return _post_orundum(_data.duplicate(true), new_id() if receipt_id.is_empty() else receipt_id, id, delta, entry)

func _post_orundum(next: Dictionary, receipt_id: String, id: String, delta: int, fields := {}) -> Dictionary:
	if _blocked:
		return {"ok": false, "error": warning}
	if not _id_ok(receipt_id):
		return {"ok": false, "error": "收据编号无效。"}
	var receipt := {"profile": id, "amount": delta}
	receipt.merge(fields)
	var balance := int(_data.profiles[id].orundum)
	if _data.receipts.has(receipt_id):
		var previous: Dictionary = _data.receipts[receipt_id]
		if fields.get("kind") == "dev" and previous.get("kind") == "dev" and previous.profile == id and previous.amount == delta and previous.reason == fields.reason:
			return {"ok": true, "repeat": true, "amount": delta, "balance": balance}
		return {"ok": false, "error": "收据编号已用于其他结算。"}
	balance += delta
	if not _counter_ok(balance):
		return {"ok": false, "error": "调整后的合成玉超出范围。"}
	next.receipts[receipt_id] = receipt
	next.profiles[id].orundum = balance
	var result := _commit(next)
	if result.ok:
		result["amount"] = delta
		result["balance"] = balance
	return result

func cups(account: String, key: String) -> int:
	return int(_data.profiles.get(account, {}).get("cups", {}).get(key, 0))

## Only an award already credited on this device can appear on the player's receipt.
func local_trophy_summary(account: String, run: String, seat: int) -> Dictionary:
	var receipt: Dictionary = _data.trophy_local.get("%s/%d" % [run, seat], {})
	if receipt.is_empty() or receipt.account != account:
		return {}
	return {"nickname": _data.profiles[account].nick, "operators": receipt.operators.duplicate(),
		"each": Trophies.amount(int(receipt.map), receipt.difficulty)}

func station() -> String:
	return _data.station

func signing_key(account: String) -> CryptoKey:
	if not _data.profiles.has(account):
		return null
	var key := CryptoKey.new()
	var pem: String = _data.profiles[account].get("signing_key", "")
	if not pem.is_empty():
		return key if key.load_from_string(pem) == OK else null
	key = Crypto.new().generate_rsa(2048)
	if key == null:
		return null
	var next := _data.duplicate(true)
	next.profiles[account].signing_key = key.save_to_string()
	return key if _commit(next).ok else null

func run_ticket(account: String, host_id: String, run: String) -> String:
	if not _data.profiles.has(account):
		return ""
	return Crypto.new().hmac_digest(HashingContext.HASH_SHA256,
		String(_data.profiles[account].claim_secret).hex_decode(), (host_id + "/" + run).to_utf8_buffer()).hex_encode()

func record_victory(entries: Array, host_account: String) -> Dictionary:
	var next := _data.duplicate(true)
	for entry in entries:
		var r: Dictionary = entry.receipt
		var rid := Trophies.id(r)
		if next.trophy_host.has(rid):
			var old: Dictionary = next.trophy_host[rid]
			if not Trophies.matches(old.receipt, r) or old.owner != entry.owner or old.ticket != entry.ticket:
				return {"ok": false, "error": "对局已有不同的胜利收据。"}
			continue
		next.trophy_host[rid] = entry.duplicate(true)
		if r.seat == 1:
			if r.account != host_account or not Trophies.credit(next, r):
				return {"ok": false, "error": "主持席奖杯账号不符。"}
			next.trophy_host[rid].done = true
	return _commit(next)

func pending_trophy(account: String, owner: String) -> Dictionary:
	for entry in _data.trophy_host.values():
		if not entry.done and entry.owner == owner and entry.receipt.account == account:
			return entry.duplicate(true)
	return {}

func receive_trophy(account: String, r: Dictionary) -> Dictionary:
	if not Trophies.valid(r) or r.account != account or account != active_id():
		return {"ok": false, "error": "奖杯收据与当前账号不符。"}
	var rid := Trophies.id(r)
	if _data.trophy_local.has(rid):
		return {"ok": Trophies.matches(_data.trophy_local[rid], r), "repeat": true}
	var roster := Squads.by_key()
	if not r.operators.all(func(key): return roster.has(key)):
		return {"ok": false, "error": "奖杯收据包含未知干员。"}
	var next := _data.duplicate(true)
	Trophies.credit(next, r)
	return _commit(next)

func confirm_trophy(account: String, owner: String, rid: String) -> bool:
	var entry: Dictionary = _data.trophy_host.get(rid, {})
	if entry.is_empty() or entry.owner != owner or entry.receipt.account != account:
		return false
	if entry.done:
		return true
	var next := _data.duplicate(true)
	next.trophy_host[rid].done = true
	return _commit(next).ok

func _commit(next: Dictionary) -> Dictionary:
	if _blocked:
		return {"ok": false, "error": warning}
	next.revision = int(_data.revision) + 1
	var dest := path + ".bak" if _slot == path else path
	if next.version != VERSION or not _valid(next) or not _write_slot(dest, next):
		return {"ok": false, "error": "无法写入本机档案，最近有效记录未改动。请检查存储空间和写入权限。"}
	var refresh: bool = next.active != _data.active or next.trophy_local.size() != _data.trophy_local.size()
	_data = next
	_slot = dest
	warning = ""
	if refresh:
		trophies_changed.emit()
	return {"ok": true}

func _read(file: String) -> Variant:
	var parser := JSON.new()
	return parser.data if parser.parse(FileAccess.get_file_as_string(file)) == OK else null

func _write_slot(dest: String, value: Dictionary) -> bool:
	var temp := dest + ".tmp"
	var f := FileAccess.open(temp, FileAccess.WRITE)
	if f == null:
		return false
	var written := f.store_string(JSON.stringify(value, "\t"))
	f.flush()
	var ok := written and f.get_error() == OK
	f.close()
	if not ok or not _valid(_read(temp)):
		return false
	# On Windows the destination might not be replaceable by rename. Only remove the inactive slot.
	if FileAccess.file_exists(dest) and DirAccess.remove_absolute(dest) != OK:
		return false
	return DirAccess.rename_absolute(temp, dest) == OK
