extends Node
## LAN adapter. Only two fixed RPC endpoints accept bounded, object-free data.
signal updated(view: Dictionary)
signal notice(message: String)
signal combat(event: Dictionary)
signal danmaku_line(text: String)
signal danmaku_error(message: String)

const Chat := preload("res://Scripts/CoopDanmakuProtocol.gd")
var _chat_serial := 0
var _chat_room := ""
var _chat_floor := 0

const Session := preload("res://Scripts/CoopSession.gd")
const Names := preload("res://Scripts/ProfileStore.gd")
const Exchange := preload("res://Scripts/TrophyExchange.gd")
var trophy_store: Names
var _trophies: Exchange
const MAX_REQUEST := 4096
const MAX_UPDATE := 950000
const COMPRESS_SNAPSHOT_FROM := 8192
const CONNECT_MS := 8500
const NETWORK_TICK := 0.26
const SNAPSHOT_TICKS := 12

var session: Session
var peer: ENetMultiplayerPeer
var is_host := false
var slot := 0
var room_name := ""
var nonce := ""
var resume_key := ""
var address := ""
var port := 24687
var state := "closed"
var view: Dictionary = {}
var protocol := Session.VERSION
var _peer_slots: Dictionary = {}
var _resume: Dictionary = {}
var _waiting: Dictionary = {}
var _rate: Dictionary = {}
var _rejected: Dictionary = {}
var _deadline := 0
var _tick := 0.0
var _request := 0
var _revision := 0
var _peer_views: Dictionary = {}
var _zstd_peers: Dictionary = {}
var _setup_receipts: Dictionary = {}
var _dirty := false
var _published_ticks := 0
var _last_event := 0
var _api: SceneMultiplayer
var _scene_path: NodePath

## Bind the local identity and this room once. A later room's receipt has a different nonce.
func local_trophy_reader() -> Callable:
	if _trophies == null or nonce.is_empty() or slot < 1:
		return Callable()
	return _trophies.store.local_trophy_summary.bind(_trophies.account, nonce, slot)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_scene_path = get_path()
	_api = SceneMultiplayer.new()
	_api.allow_object_decoding = false
	_api.server_relay = false
	get_tree().set_multiplayer(_api, _scene_path)
	_api.peer_connected.connect(_peer_connected)
	_api.peer_disconnected.connect(_peer_disconnected)
	_api.connected_to_server.connect(_connected)
	_api.connection_failed.connect(func(): _failed("无法连接主持机；请检查 IP、端口与局域网防火墙"))
	_api.server_disconnected.connect(func(): _failed("与主持机断开，可重连原房间并取回席位"))

func _exit_tree() -> void:
	close()
	get_tree().set_multiplayer(null, _scene_path)

static func interfaces() -> Array:
	var result := [{"ip":"0.0.0.0","label":"全部 IPv4 网卡 · 0.0.0.0"}]
	var seen := {}
	for interface in IP.get_local_interfaces():
		for ip: String in interface.get("addresses", []):
			if _ipv4(ip) and not ip.begins_with("127.") and not ip.begins_with("169.254.") and ip != "0.0.0.0" and not seen.has(ip):
				seen[ip] = true
				result.append({"ip":ip,"label":"%s · %s" % [interface.get("friendly", interface.get("name", "网卡")), ip]})
	return result

static func _ipv4(ip: String) -> bool:
	return ip.is_valid_ip_address() and not ":" in ip

static func valid_port(raw: String) -> bool:
	return raw.is_valid_int() and int(raw) >= 1024 and int(raw) <= 65535

static func _id() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()

static func _safe_label(raw: String, fallback: String) -> String:
	var out := ""
	for ch in raw.strip_edges().left(24):
		var cp := ch.unicode_at(0)
		if cp >= 32 and cp != 127 and not cp in range(0x2028,0x2030) and not cp in range(0x2066,0x206A):
			out += ch
	return fallback if out.is_empty() else out

func host(bind: String, new_port: int, name_: String, player: String, capacity: int, ai: int) -> String:
	if state != "closed":
		return "请先关闭当前会话"
	if not _ipv4(bind) or not valid_port(str(new_port)):
		return "绑定地址或端口无效"
	if capacity < 1 or capacity > 4 or ai < 0 or ai >= capacity:
		return "席位配置无效"
	var nick := Names.player_name(player)
	if nick.is_empty():
		return Names.NICK_ERROR
	var candidate := ENetMultiplayerPeer.new()
	candidate.set_bind_ip(bind)
	# Extra transport slots allow explicit refusal instead of silent queueing.
	var err := candidate.create_server(new_port, 8, 2)
	if err != OK:
		return "监听失败：%s（端口可能已占用）" % error_string(err)
	session = Session.new()
	if trophy_store != null:
		_trophies = Exchange.new()
		if not _trophies.open(trophy_store):
			candidate.close()
			return "无法保存开局账号的奖杯领取凭据"
	session.capacity = capacity
	session.add_seat(1, nick)
	for i in ai:
		session.add_seat(capacity - i, "AI-%d" % (i + 1), true)
	peer = candidate
	is_host = true
	slot = 1
	nonce = _id()
	if _trophies != null:
		_trophies.host(nonce)
		_trophies.save_error.connect(notice.emit)
	room_name = _safe_label(name_, "罗德岛合作房")
	address = bind
	port = new_port
	state = "listening"
	_last_event = 0
	_tick = 0.0
	_api.multiplayer_peer = peer
	_publish(true)
	return ""

func join(ip: String, new_port: int, player: String, reconnect := false) -> String:
	if state not in ["closed","disconnected"]:
		return "请先断开当前会话"
	if not _ipv4(ip) or ip == "0.0.0.0" or not valid_port(str(new_port)):
		return "请输入主持机 IPv4 地址和 1024–65535 之间的端口"
	var nick := Names.player_name(player)
	if nick.is_empty() and not reconnect:
		return Names.NICK_ERROR
	if not reconnect or ip != address or port != new_port:
		resume_key = ""
		nonce = ""
		_last_event = 0
		_revision = 0
		view = {}
	var candidate := ENetMultiplayerPeer.new()
	var err := candidate.create_client(ip, new_port, 2)
	if err != OK:
		return "创建连接失败：%s" % error_string(err)
	if trophy_store != null:
		_trophies = Exchange.new()
		if not _trophies.open(trophy_store):
			candidate.close()
			return "无法读取本地账号的奖杯领取凭据"
	is_host = false
	slot = 0
	address = ip
	port = new_port
	_player_label = nick
	peer = candidate
	state = "connecting"
	_deadline = Time.get_ticks_msec() + CONNECT_MS
	_api.multiplayer_peer = peer
	return ""

var _player_label := ""

func send(op: String, fields: Dictionary = {}) -> void:
	_request += 1
	var msg := fields.duplicate(true)
	if op == "stop_auto":
		msg["auto_id"] = view.get("auto_id", 0)
	msg.merge({"op":op, "slot":slot, "nonce":nonce, "mode":"coop", "version":protocol,
		"round_id":view.get("round",0), "turn_id":view.get("turn_id",0), "action_id":str(_request)}, true)
	if is_host:
		_dispatch(1, msg)
	elif state == "connected":
		_intent.rpc_id(1, var_to_bytes(msg))

func report_presentation(blocked: bool) -> void:
	if state in ["connected", "listening"] and slot > 0 and view.get("current_slot", 0) == slot:
		send("presentation", {"blocked":blocked})

func close() -> void:
	_detach()
	session = null
	_trophies = null
	state = "closed"
	slot = 0
	is_host = false
	_resume.clear()
	_peer_slots.clear()
	_waiting.clear()
	_rate.clear()
	_rejected.clear()
	_peer_views.clear()
	_zstd_peers.clear()
	_setup_receipts.clear()
	view = {}
	nonce = ""
	resume_key = ""
	_revision = 0

func send_danmaku(body: String) -> String:
	if state not in ["listening", "connected"]:
		return "请先连接房间"
	var error := Chat.text_error(body)
	if not error.is_empty():
		return error
	_chat_serial += 1
	var msg := {"mode":"coop", "version":protocol, "op":"danmaku_submit", "chat_version":Chat.VERSION,
		"nonce":nonce, "serial":_chat_serial, "body":body}
	if is_host:
		return _submit_danmaku(1, msg)
	_intent.rpc_id(1, var_to_bytes(msg))
	return ""

func _submit_danmaku(sender: int, msg: Dictionary) -> String:
	if msg.get("nonce") != nonce:
		return ""
	var seat: int = 1 if sender == 1 else _peer_slots.get(sender, 0)
	var result := session.danmaku.accept(session.seats, seat, msg, Time.get_ticks_msec())
	if result.is_empty():
		return ""
	if result.has("error"):
		if sender != 1:
			_send_packet(sender, {"op":"danmaku_error", "message":result.error})
		return result.error
	for id in _peer_slots:
		_send_packet(id, result)
	_receive_danmaku(result)
	return ""

func _receive_danmaku(packet: Dictionary) -> void:
	if packet.get("chat_version") != Chat.VERSION or not packet.get("number") is int or not packet.get("text") is String:
		return
	if _chat_room != nonce:
		_chat_room = nonce
		_chat_floor = 0
	if packet.number > _chat_floor:
		_chat_floor = packet.number
		danmaku_line.emit(packet.text)

func _detach() -> void:
	var connection := peer
	peer = null
	if connection != null:
		_api.multiplayer_peer = null
		connection.close()

func _failed(message: String) -> void:
	if state in ["closed", "disconnected"]:
		return
	state = "disconnected"
	_detach_failed.call_deferred(peer)
	notice.emit(message)

func _detach_failed(connection: ENetMultiplayerPeer) -> void:
	if connection == null:
		return
	if peer == connection:
		_detach()
	else:
		connection.close()

func leave_for_reconnect() -> void:
	if not is_host and state == "connected":
		peer.disconnect_peer(1, false)
		_failed("已断开，可重连原房间并取回席位")

func _peer_connected(peer_id: int) -> void:
	if is_host:
		_waiting[peer_id] = Time.get_ticks_msec() + CONNECT_MS

func _peer_disconnected(peer_id: int) -> void:
	if not is_host:
		return
	if _peer_slots.has(peer_id):
		var disconnected_slot: int = _peer_slots[peer_id]
		session.offline(disconnected_slot, Time.get_ticks_msec())
		if session.stage == "lobby":
			if _trophies != null:
				_trophies.owners.erase(disconnected_slot)
			_resume.erase(disconnected_slot)
			_setup_receipts.erase(disconnected_slot)
	_peer_slots.erase(peer_id)
	_zstd_peers.erase(peer_id)
	if _trophies != null:
		_trophies.forget(peer_id)
	_peer_views.erase(peer_id)
	_waiting.erase(peer_id)
	_rate.erase(peer_id)
	_rejected.erase(peer_id)
	_check_return_to_lobby()
	_dirty = true

func _check_return_to_lobby() -> void:
	if session.stage != "over":
		return
	for seat in session.seats.values():
		if seat.online and not seat.ai and not seat.get("return_ready", false):
			return
	var previous := session
	session = Session.new()
	session.capacity = previous.capacity
	for id in previous.seats:
		var seat: Dictionary = previous.seats[id]
		if seat.online:
			session.add_seat(id, seat.name, seat.ai)
		else:
			_resume.erase(id)
			if _trophies != null:
				_trophies.owners.erase(id)
	# Keep the socket and seat assignments. A fresh nonce scopes the next
	# game's requests, events and signed trophy receipts to that game.
	var prior := nonce
	nonce = _id()
	_last_event = 0
	_setup_receipts.clear()
	_peer_views.clear()
	if _trophies != null:
		_trophies.host(nonce)
	for who in _peer_slots:
		_waiting[who] = Time.get_ticks_msec() + CONNECT_MS
		_send_packet(who, {"op":"next_lobby", "prior":prior})
	_dirty = true

func _connected() -> void:
	_send_hello({})

func _send_hello(identity: Dictionary) -> void:
	_intent.rpc_id(1, var_to_bytes({"mode":"coop", "version":protocol, "op":"hello",
		"name":_player_label, "resume":resume_key, "nonce":nonce, "identity":identity, "snapshot_zstd":true}))

@rpc("any_peer", "call_remote", "reliable", 1)
func _intent(data: PackedByteArray) -> void:
	var sender := _api.get_remote_sender_id()
	if not is_host or sender <= 1 or _rejected.has(sender) or data.size() > MAX_REQUEST or data.size() < 4:
		return
	var second := int(Time.get_ticks_msec() / 1000)
	var quota: Vector2i = _rate.get(sender, Vector2i(-1,0))
	quota = Vector2i(second, quota.y + 1 if quota.x == second else 1)
	_rate[sender] = quota
	if quota.y > 24:
		return
	var msg = bytes_to_var(data)
	if not msg is Dictionary or msg.size() > 14:
		return
	if msg.get("mode") != "coop" or msg.get("version") != Session.VERSION:
		_error(sender, "合作协议版本不一致", true)
		return
	if msg.get("op") == "hello" and _waiting.has(sender):
		if _trophies != null:
			if not _trophies.challenges.has(sender):
				_send_packet(sender, _trophies.challenge(sender, nonce))
				return
			if not _trophies.verify(sender, nonce, msg.get("identity")):
				_error(sender, "无法核验奖杯领取账号，请使用相同版本连接", true)
				return
		_hello(sender, msg)
	elif msg.get("op") == "trophy_ack" and _trophies != null and msg.get("nonce") == nonce:
		if _trophies.acknowledge(sender, msg.get("receipt_id")):
			if not _offer_trophy(sender) and _trophies.claims_only.has(sender):
				_error(sender, "原对局奖杯已领取并确认，可返回大厅。", true)
	elif msg.get("op") == "danmaku_submit" and _peer_slots.has(sender):
		_submit_danmaku(sender, msg)
	elif _peer_slots.has(sender):
		_dispatch(sender, msg)

func _hello(sender: int, msg: Dictionary) -> void:
	var new_slot := 0
	var key: String = msg.get("resume", "") if msg.get("resume") is String else ""
	if not key.is_empty():
		for id in _resume:
			# An already connected peer renews its per-run trophy ticket on
			# the same transport. Its verified account and public key stay bound.
			if _peer_slots.get(sender, 0) == id and _resume[id] == key and msg.get("nonce") == nonce and session.stage == "lobby":
				if _trophies == null or (_trophies.owners[id].account == _trophies.peers[sender].account and _trophies.owners[id].owner == _trophies.peers[sender].owner):
					new_slot = id
				break
			var same_account: bool = _trophies == null or _trophies.owners.get(id) == _trophies.peers[sender]
			if same_account and _resume[id] == key and msg.get("nonce") == nonce and session.reconnect(id, Time.get_ticks_msec()):
				new_slot = id
				break
		if new_slot == 0:
			if _open_claim_only(sender):
				return
			_error(sender, "无法恢复原席位，请核对房间与账号", true)
			return
	elif session.stage == "lobby":
		for id in range(2, session.capacity + 1):
			if not session.seats.has(id):
				new_slot = id
				break
		if new_slot > 0:
			var label := Names.player_name(msg.get("name"))
			if label.is_empty() or not session.add_seat(new_slot, label):
				_error(sender, Names.NICK_ERROR, true)
				return
	if new_slot == 0:
		if _open_claim_only(sender):
			return
		_error(sender, "房间已满" if session.stage == "lobby" else "对局已开始，只允许原席位重连", true)
		return
	_waiting.erase(sender)
	for old_peer in _peer_slots.keys():
		if old_peer != sender and _peer_slots[old_peer] == new_slot:
			_peer_slots.erase(old_peer)
			_peer_views.erase(old_peer)
			peer.disconnect_peer(old_peer)
	_peer_slots[sender] = new_slot
	if msg.get("snapshot_zstd") == true:
		_zstd_peers[sender] = true
	if _trophies != null:
		_trophies.owners[new_slot] = _trophies.peers[sender].duplicate()
	_resume[new_slot] = _id()
	# Existing peers also receive the full snapshot, but no historical events.
	_send_packet(sender, {"op":"welcome", "slot":new_slot, "resume":_resume[new_slot], "room":room_name,
		"revision":_revision, "snapshot":session.view(new_slot), "event_floor":_event_number()})
	_peer_views.erase(sender)
	_offer_trophy(sender)
	_dirty = true

func _offer_trophy(sender: int) -> bool:
	if _trophies == null:
		return false
	var packet := _trophies.offer(sender)
	if packet.is_empty():
		return false
	_send_packet(sender, packet)
	return true

func _open_claim_only(sender: int) -> bool:
	if _trophies == null or _trophies.offer(sender).is_empty():
		return false
	_waiting.erase(sender)
	_trophies.claims_only[sender] = true
	_send_packet(sender, {"op": "trophy_lobby"})
	_offer_trophy(sender)
	return true

func _event_number() -> int:
	return session.game.presentation_event_seq if session.game != null else 0

func _roster_entitlements(msg: Dictionary, keys: Array) -> Variant:
	if not msg.has("cognition_unlocked"):
		# Older peers can use their submitted roster. Bonus recruits still honor the lock.
		return keys.filter(func(key): return key is String and Session.Squad.Cognition.is_locked(key, []))
	var unlocked: Variant = msg.cognition_unlocked
	if not unlocked is Array or unlocked.size() > 9:
		return null
	var unique := {}
	for key in unlocked:
		if not key is String or not Session.Squad.Cognition.is_locked(key, []) or unique.has(key):
			return null
		unique[key] = true
	return unlocked

func _dispatch(sender: int, msg: Dictionary) -> void:
	var authorized: int = 1 if sender == 1 else _peer_slots.get(sender, 0)
	if authorized == 0 or msg.get("slot") != authorized or msg.get("nonce") != nonce:
		return
	var error := ""
	var seat: Dictionary = session.seats.get(authorized, {})
	if seat.is_empty() or not seat.online or (seat.ai and not seat.get("takeover", false)):
		return
	if msg.get("op") == "presentation":
		if msg.get("blocked") is bool and msg.get("turn_id") is int:
			if session.set_presentation_blocked(authorized, msg.turn_id, msg.blocked, Time.get_ticks_msec()):
				_dirty = true
		return
	var setup_command: bool = msg.get("op") in ["roster", "set_roster", "start", "deploy"]
	var receipts: Dictionary = _setup_receipts.get(authorized, {})
	if setup_command:
		var id = msg.get("action_id")
		if not id is String or id.is_empty() or id.length() > 48:
			_error(sender, "行动编号无效")
			return
		if receipts.has(id):
			var prior: Dictionary = receipts[id]
			error = prior.result if prior.request == msg else "行动编号已用于不同请求"
			if not error.is_empty():
				_error(sender, error)
			return
		if receipts.size() >= Session.MAX_REQUESTS_PER_ROUND:
			_error(sender, "本席准备请求已达上限")
			return
	match msg.get("op", ""):
		"return_to_lobby":
			if session.stage == "over":
				seat["return_ready"] = true
				_check_return_to_lobby()
		"roster", "set_roster":
			var keys = msg.get("keys") if msg.op == "roster" else msg.get("roster")
			if not keys is Array:
				error = "编队名单格式无效"
			else:
				var unlocked = _roster_entitlements(msg, keys)
				error = "认知模块解锁名单无效" if unlocked == null else Session.Squad.roster_error(keys, unlocked)
				if error.is_empty() and not session.set_roster(authorized, keys, unlocked):
					error = "当前阶段无法更改编队"
		"start":
			var level = msg.get("level")
			var difficulty = msg.get("difficulty")
			var input_seed = msg.get("seed")
			if authorized != 1 or typeof(level) != TYPE_INT or level not in Game.COOP_LEVELS or difficulty not in Game.DIFFICULTIES or typeof(input_seed) != TYPE_INT or input_seed < 0 or input_seed > 2147483647:
				error = "无权开始或关卡参数无效"
			else:
				var unlocked: Variant = null
				if not msg.get("roster", []) is Array:
					error = "编队名单格式无效"
				elif msg.has("roster"):
					unlocked = _roster_entitlements(msg, msg.roster)
					error = "认知模块解锁名单无效" if unlocked == null else Session.Squad.roster_error(msg.roster, unlocked)
				if error.is_empty() and not session.start(level, difficulty, input_seed, msg.get("roster", []), unlocked):
					error = "请等待各席完成编队"
				elif error.is_empty() and _trophies != null:
					_trophies.watch(session.game, nonce, session.seats)
		"deploy":
			if not msg.get("keys") is Array or not session.deploy(authorized, msg["keys"]):
				error = "请从本席候选中选两名首发"
		"recover":
			if authorized != 1 or not session.recover_blocked():
				error = "当前没有可恢复的阻塞选择"
		"resync":
			if sender != 1:
				var slot: int = _peer_slots.get(sender, 0)
				_send_packet(sender, {"op":"sync", "revision":_revision,
					"snapshot":session.view(slot), "event_floor":_event_number()})
			return
		_:
			session.tick_offline(Time.get_ticks_msec())
			error = session.handle(authorized,msg)
	if setup_command:
		receipts[msg.action_id] = {"request":msg.duplicate(true), "result":error}
		_setup_receipts[authorized] = receipts
	if not error.is_empty():
		_error(sender,error)
	_dirty = true

func _send_packet(to: int, fields: Dictionary) -> void:
	var packet := fields.duplicate()
	packet.merge({"mode":"coop","version":Session.VERSION,"nonce":nonce}, true)
	var encoded := var_to_bytes(packet)
	if encoded.size() > MAX_UPDATE:
		return
	# A four-seat battle snapshot spans many reliable UDP fragments. Compress
	# the whole snapshot and its events together after negotiating support.
	if fields.has("snapshot") and _zstd_peers.has(to) and encoded.size() >= COMPRESS_SNAPSHOT_FROM:
		var packed := encoded.compress(FileAccess.COMPRESSION_ZSTD)
		if not packed.is_empty() and packed.size() + 128 < encoded.size():
			encoded = var_to_bytes({"op":"snapshot_zstd", "raw_size":encoded.size(), "data":packed})
	_authority.rpc_id(to, encoded)

func _error(to: int, message: String, reject := false) -> void:
	if to == 1:
		notice.emit(message)
		return
	_send_packet(to, {"op":"reject" if reject else "error", "message":message})
	if reject and peer != null:
		# ENet disconnect can discard pending reliable sends; give rejection time to arrive.
		_rejected[to] = Time.get_ticks_msec() + 1000

@rpc("authority", "call_remote", "reliable", 1)
func _authority(data: PackedByteArray) -> void:
	if is_host or data.size() > MAX_UPDATE or data.size() < 4 or _api.get_remote_sender_id() != 1:
		return
	var packet = bytes_to_var(data)
	if packet is Dictionary and packet.get("op") == "snapshot_zstd":
		var raw_size = packet.get("raw_size")
		var packed = packet.get("data")
		if not raw_size is int or raw_size < COMPRESS_SNAPSHOT_FROM or raw_size > MAX_UPDATE or not packed is PackedByteArray or packed.is_empty():
			return
		var raw: PackedByteArray = packed.decompress(raw_size, FileAccess.COMPRESSION_ZSTD)
		if raw.size() != raw_size:
			return
		packet = bytes_to_var(raw)
	if not packet is Dictionary or packet.get("mode") != "coop" or not packet.get("op") is String:
		return
	if packet.get("op") == "reject":
		_failed(String(packet.message))
		return
	if packet.get("version") != protocol:
		_failed("合作协议版本不一致")
		return
	match packet.get("op", ""):
		"next_lobby":
			if state == "connected" and packet.get("prior") == nonce:
				nonce = packet.nonce
				state = "connecting"
				_deadline = Time.get_ticks_msec() + CONNECT_MS
				_send_hello({})
		"trophy_challenge":
			if state == "connecting":
				_send_hello(_trophies.identify(packet) if _trophies != null else {})
		"trophy_lobby":
			if state == "connecting":
				nonce = packet.nonce
				state = "claiming"
				notice.emit("已连接主持端，正在核对原对局奖杯。")
		"trophy_receipt":
			if state in ["connected", "claiming"] and packet.nonce == nonce and _trophies != null:
				var saved := _trophies.receive(packet)
				if saved.ok:
					_ack_trophy(Names.Trophies.id(packet.receipt))
					if not saved.get("repeat", false):
						notice.emit("胜利奖杯已保存至本机账号。")
				else:
					notice.emit(saved.get("error", "奖杯收据不符"))
		"danmaku_line", "danmaku_error":
			if state == "connected" and packet.get("nonce") == nonce:
				if packet.op == "danmaku_line":
					_receive_danmaku(packet)
				else:
					danmaku_error.emit(packet.message)
		"welcome":
			if state != "connecting":
				return
			nonce = packet.nonce
			resume_key = packet.resume
			slot = packet.slot
			room_name = packet.room
			state = "connected"
			_last_event = int(packet.event_floor)
			_revision = packet.revision
			view = packet.snapshot
			updated.emit(view)
		"error":
			if state == "connected" and packet.nonce == nonce:
				notice.emit(packet.message)
		"clock":
			if state == "connected" and packet.nonce == nonce and packet.revision > _revision and packet.turn_id == view.get("turn_id"):
				_revision = packet.revision
				view = view.duplicate()
				view.remaining_ms = packet.remaining_ms
				updated.emit(view)
		"sync":
			if state != "connected" or packet.nonce != nonce or packet.revision < _revision:
				return
			view = packet.snapshot
			for event in packet.get("events", []):
				_receive_event(event)
			_last_event = maxi(_last_event, int(packet.event_floor))
			_revision = packet.revision
			updated.emit(view)

func _ack_trophy(rid: String) -> void:
	_intent.rpc_id(1, var_to_bytes({"mode": "coop", "version": protocol, "op": "trophy_ack",
		"nonce": nonce, "receipt_id": rid}))

func _receive_event(event: Dictionary) -> void:
	if int(event.get("number", 0)) <= _last_event:
		return
	_last_event = int(event.number)
	# Consume the sequence even when this viewer only sees the authoritative log.
	if event.kind in ["ability_banner", "s_activation"]:
		var credit: Dictionary = event.credit
		if credit.seat != slot or credit.ai or credit.takeover:
			return
	combat.emit(event)

func _only_time_changed(next: Dictionary, previous: Dictionary) -> bool:
	if not previous.has("remaining_ms") or not next.has("remaining_ms"):
		return false
	var aligned := previous.duplicate()
	aligned.remaining_ms = next.remaining_ms
	return aligned == next

func _publish(full := false) -> void:
	var next := session.view(1)
	var batch := session.events.duplicate()
	session.events.clear()
	var changed := full or next != view or not batch.is_empty()
	var snapshots := {}
	for who in _peer_slots:
		var seat: int = _peer_slots[who]
		var peer_view: Dictionary = session.view(seat)
		snapshots[who] = peer_view
		if _peer_views.get(who, {}) != peer_view:
			changed = true
	if not changed:
		return
	_revision += 1
	view = next
	for who in _peer_slots:
		var snapshot: Dictionary = snapshots[who]
		if not full and batch.is_empty() and _only_time_changed(snapshot, _peer_views.get(who, {})):
			_send_packet(who, {"op":"clock", "revision":_revision, "turn_id":snapshot.turn_id, "remaining_ms":snapshot.remaining_ms})
		else:
			_send_packet(who, {"op":"sync", "revision":_revision,
				"snapshot":snapshot, "events":batch, "event_floor":_event_number()})
		_peer_views[who] = snapshot
	for event in batch:
		_receive_event(event)
	updated.emit(view)

func _process(dt: float) -> void:
	var now := Time.get_ticks_msec()
	if state == "connecting" and now >= _deadline:
		_failed("等待房间响应超时；检查 IP、端口及版本")
	if not is_host or session == null or peer == null:
		return
	for p in _rejected.keys():
		if now >= _rejected[p]:
			_rejected.erase(p)
			peer.disconnect_peer(p)
	for p in _waiting.keys():
		if now >= _waiting[p]:
			_waiting.erase(p)
			peer.disconnect_peer(p)
	if session.tick_offline(now):
		_dirty = true
	_tick += dt
	if _tick < NETWORK_TICK:
		return
	_tick = 0.0
	_published_ticks += 1
	if session.stage in ["planning", "enemy", "settlement", "longspring_map"]:
		session.advance()
		_dirty = true
	if _dirty:
		_dirty = false
		_publish()
	if _published_ticks % SNAPSHOT_TICKS == 0:
		if _trophies != null:
			var failure := _trophies.flush_victory()
			if not failure.is_empty():
				notice.emit(failure)
			for who in _trophies.peers:
				if not _rejected.has(who):
					_offer_trophy(who)
		for who in _peer_slots:
			var seat: int = _peer_slots[who]
			_send_packet(who, {"op":"sync", "revision":_revision,
				"snapshot":session.view(seat), "event_floor":_event_number()})
