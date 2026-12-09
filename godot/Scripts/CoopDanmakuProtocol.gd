extends RefCounted
## Ephemeral room messages. Only the host owns this counter and the seat limits.
const VERSION := 1
const MAX_CHARS := 60
const INTERVAL_MS := 2000
var number := 0
var _last_request := {}
var _last_sent := {}

static func text_error(body: Variant) -> String:
	if not body is String or body.is_empty() or body.length() > MAX_CHARS or body.strip_edges().is_empty():
		return "请输入 1 至 60 字的弹幕"
	for i in body.length():
		var cp: int = body.unicode_at(i)
		if cp < 32 or (cp >= 0x7f and cp <= 0x9f) or cp in [0x2028, 0x2029] or (cp >= 0x202a and cp <= 0x202e) or (cp >= 0x2066 and cp <= 0x2069):
			return "弹幕只支持单行普通文本"
	return ""

func new_occupant(slot: int) -> void:
	_last_request.erase(slot)
	_last_sent.erase(slot)

func accept(seats: Dictionary, slot: int, msg: Dictionary, now: int) -> Dictionary:
	var seat: Dictionary = seats.get(slot, {})
	var serial = msg.get("serial")
	if not seat.get("online", false) or seat.get("ai", true) or msg.get("chat_version") != VERSION:
		return {}
	if not serial is int or serial <= _last_request.get(slot, 0):
		return {}
	_last_request[slot] = serial
	var body = msg.get("body")
	var error := text_error(body)
	if not error.is_empty():
		return {"error":error}
	if now - int(_last_sent.get(slot, -INTERVAL_MS)) < INTERVAL_MS:
		return {"error":"每 2 秒可发一条弹幕"}
	_last_sent[slot] = now
	number += 1
	return {"op":"danmaku_line", "chat_version":VERSION, "number":number, "text":seat.name + "：" + body.strip_edges()}
