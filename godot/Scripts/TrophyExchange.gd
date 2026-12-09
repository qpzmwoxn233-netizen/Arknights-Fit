extends RefCounted
## Private LAN state, deliberately absent from seat projections and battle snapshots.
const Store := preload("res://Scripts/ProfileStore.gd")
const Awards := preload("res://Scripts/OperatorTrophies.gd")
var store: Store
var account := ""
var station := ""
var owners := {}
var peers := {}
var challenges := {}
var claims_only := {}
var _key: CryptoKey
var _victory: Array = []
var _reported_error := ""
signal save_error(message: String)

func open(storage: Store) -> bool:
	store = storage
	var active := store.ensure_active()
	if not active.ok:
		return false
	account = active.id
	_key = store.signing_key(account)
	return _key != null

func host(run: String) -> void:
	station = store.station()
	owners[1] = {"account": account, "owner": _key.save_to_string(true).sha256_text(),
		"ticket": store.run_ticket(account, station, run)}

func challenge(sender: int, run: String) -> Dictionary:
	var salt := Store.new_id()
	challenges[sender] = salt
	return {"op": "trophy_challenge", "station": station, "salt": salt, "run": run}

static func _digest(host_id: String, run: String, salt: String, id: String, ticket: String) -> PackedByteArray:
	return (host_id + "/" + run + "/" + salt + "/" + id + "/" + ticket).sha256_buffer()

func identify(packet: Dictionary) -> Dictionary:
	if account != store.active_id() or not Awards.hex(packet.get("station"), 32) or not Awards.hex(packet.get("salt"), 32) or not Awards.hex(packet.get("run"), 32):
		return {}
	station = packet.station
	var ticket := store.run_ticket(account, station, packet.run)
	var sig := Crypto.new().sign(HashingContext.HASH_SHA256, _digest(station, packet.run, packet.salt, account, ticket), _key)
	return {"account": account, "public": _key.save_to_string(true), "ticket": ticket, "signature": sig}

func verify(sender: int, run: String, identity: Variant) -> bool:
	var salt: String = challenges.get(sender, "")
	challenges.erase(sender)
	if salt.is_empty() or not identity is Dictionary or not Awards.hex(identity.get("account"), 32) or not Awards.hex(identity.get("ticket"), 64):
		return false
	if not identity.get("public") is String or identity.public.length() > 900 or not identity.get("signature") is PackedByteArray or identity.signature.size() != 256:
		return false
	var key := CryptoKey.new()
	if key.load_from_string(identity.public, true) != OK:
		return false
	if not Crypto.new().verify(HashingContext.HASH_SHA256, _digest(station, run, salt, identity.account, identity.ticket), identity.signature, key):
		return false
	peers[sender] = {"account": identity.account, "owner": key.save_to_string(true).sha256_text(), "ticket": identity.ticket}
	return true

func forget(sender: int) -> void:
	challenges.erase(sender)
	peers.erase(sender)
	claims_only.erase(sender)

func watch(game, run: String, seats: Dictionary) -> void:
	var humans := {}
	for slot in seats:
		if not seats[slot].ai and owners.has(slot):
			humans[slot] = owners[slot].duplicate()
	game.run_ended.connect(_finish.bind(weakref(game), run, humans), CONNECT_ONE_SHOT)

func _finish(_earned: int, won: bool, ref: WeakRef, run: String, humans: Dictionary) -> void:
	if not won:
		return
	var game = ref.get_ref()
	for slot in humans:
		var owner: Dictionary = humans[slot]
		_victory.append({"receipt": Awards.snapshot(game, run, slot, owner.account),
			"owner": owner.owner, "ticket": owner.ticket, "done": false})
	var error := flush_victory()
	if not error.is_empty():
		save_error.emit(error)

func flush_victory() -> String:
	if _victory.is_empty():
		return ""
	var saved := store.record_victory(_victory, account)
	if saved.ok:
		_victory.clear()
		_reported_error = ""
	elif _reported_error != saved.error:
		_reported_error = saved.error
		return _reported_error
	return ""

func offer(sender: int) -> Dictionary:
	if not peers.has(sender):
		return {}
	var who: Dictionary = peers[sender]
	var entry := store.pending_trophy(who.account, who.owner)
	if entry.is_empty():
		return {}
	return {"op": "trophy_receipt", "receipt": entry.receipt, "ticket": entry.ticket}

func receive(packet: Dictionary) -> Dictionary:
	var r: Variant = packet.get("receipt")
	if not Awards.valid(r) or r.seat < 2 or r.account != account or packet.get("ticket") != store.run_ticket(account, station, r.run):
		return {"ok": false, "error": "无法核验主持端奖杯收据。"}
	return store.receive_trophy(account, r)

func acknowledge(sender: int, rid: Variant) -> bool:
	if not peers.has(sender) or not rid is String or rid.length() > 35:
		return false
	var who: Dictionary = peers[sender]
	return store.confirm_trophy(who.account, who.owner, rid)
