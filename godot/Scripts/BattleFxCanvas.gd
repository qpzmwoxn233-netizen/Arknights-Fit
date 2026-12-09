extends Control
## Canvas choreography uses a deterministic clock, with no random calls or input targets.
const Style := preload("res://Scripts/BattleFxStyle.gd")
const Light := preload("res://Scripts/FeedbackLight.gd")
const HIT_FLARE := preload(Light.FLARE_PATH)
var effects: Array[Dictionary] = []
var project: Callable
var current_board := 0
var map_scale := 1.0
var reduced := false

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE

func _draw() -> void:
	if not project.is_valid():
		return
	var restore := get_global_transform_with_canvas().affine_inverse()
	for f in effects:
		if f["board"] != current_board:
			continue
		var av = project.call(f["a"], f["ar"])
		var bv = project.call(f["b"], f["br"])
		if av == null or bv == null:
			continue
		var a: Vector2 = restore * av
		var b: Vector2 = restore * bv
		var k: float = f["age"] / f["life"]
		if k < 0.0 or k >= 1.0:
			continue
		var p: Array = Style.profile(f["skin"])
		var alpha := (0.82 if reduced else 1.0) * clampf((1.0 - k) * 2.3, 0.0, 1.0)
		var ink := Color(Color(p[1]), alpha * 0.85)
		var edge := Color(Color(p[2]), alpha)
		var form: String = p[0]
		var scale_px := clampf(map_scale, 0.28, 1.48)
		var delta := b - a
		var angle := delta.angle() if delta.length_squared() > 25.0 else (0.0 if f["facing"] > 0 else PI)
		match f["kind"]:
			"engine_out":
				draw_set_transform(b, 0.0, Vector2.ONE * scale_px)
				_depart(k, ink, edge)
			"hit", "blocked", "no_damage", "hp_loss", "debuff", "heal_result", "shield_gain":
				_result_feedback(f, b, k, scale_px, ink, edge, delta)
			"kill":
				draw_set_transform(b, 0.0, Vector2.ONE * scale_px)
				_depart(k, ink, edge)
			"warning", "barrage":
				for cell in f.get("cells", []):
					var v = project.call(cell, Vector2(0.50, 0.53))
					if v == null:
						continue
					draw_set_transform(restore * v, 0.0, Vector2.ONE * scale_px)
					if f["kind"] == "warning":
						_bracket(39 - 12 * k, ink, 4, true)
						_stroke([Vector2(-34, 11), Vector2(0, -16), Vector2(34, 11)], edge, 2)
					else:
						_motif("mortar", k, Vector2(100, 0), ink, edge, 1)
			_:
				if f["kind"] == "move":
					# The first part traverses the real path; the second leaves a room-local accent.
					var u := ease(clampf(k / 0.62, 0.0, 1.0), 0.46)
					var speed_ink := Color(ink, ink.a * 0.52)
					for i in range(3):
						var v := maxf(0.0, u - 0.07 * (i + 1))
						var center := a.lerp(b, v) + _move_offset(form, v, i) * scale_px
						draw_set_transform(center, angle, Vector2.ONE * scale_px * (0.55 - 0.1 * i))
						_motif(form, k, Vector2(27, 0), speed_ink, speed_ink, 1)
					var roll := u * TAU if form == "bolts" else 0.0
					draw_set_transform(a.lerp(b, u) + _move_offset(form, u, 0) * scale_px, angle + roll, Vector2.ONE * scale_px)
					_motif(form, k, Vector2(34, 0), ink, edge, 1)
				elif f["kind"] == "attack":
					draw_set_transform(a, angle, Vector2.ONE * scale_px)
					_motif(form, k, Vector2(clampf(delta.length() / scale_px, 25, 1300), 0), ink, edge, int(f["hits"]))
				else:
					if delta.length_squared() > 2200:
						draw_set_transform(Vector2.ZERO)
						var waypoint := a.lerp(b, clampf(k * 1.9, 0.0, 1.0))
						draw_dashed_line(a, waypoint, Color(ink, ink.a * 0.62), 2, 7, true)
					var face := angle if f["kind"] in ["impact", "tactic", "command"] else 0.0
					draw_set_transform(b, face, Vector2.ONE * scale_px)
					_motif(form, k, Vector2(27, 0), ink, edge, 1)
					if f["kind"] in ["occupy", "task_complete", "command", "shield"]:
						_objective(k, ink, edge, f["kind"])
	draw_set_transform(Vector2.ZERO)

func _result_feedback(f: Dictionary, point: Vector2, k: float, scale_px: float, ink: Color, edge: Color, direction: Vector2) -> void:
	var event: Dictionary = f.result
	var kind: String = f.kind
	var amount := int(event.get("amount", 0))
	var alpha := clampf((1.0 - k) * 2.2, 0.0, 1.0)
	var color := Color("ffb7a7") if kind == "hit" else Color("acd4ff")
	var text := ""
	# Keep the two ends visible at contact, including additional and counter hits
	# that have no preceding attack animation of their own.
	if kind in ["hit", "blocked"] and not event.actor.is_empty() and direction.length() > 28.0 and k < 0.33:
		draw_set_transform(Vector2.ZERO)
		var source := point - direction
		var line_alpha := 1.0 - k / 0.33
		draw_arc(source, 9.0 * scale_px, -PI * 0.7, PI * 0.7, 16, Color(edge, line_alpha), 2.2, true)
		draw_line(source, point, Color(ink, 0.46 * line_alpha), 1.6, true)
	match kind:
		"hit":
			text = "HP −%d" % int(event.get("hp_lost", amount))
			var absorbed := int(event.get("shield_absorbed", 0))
			if absorbed > 0:
				text = "破盾 %d · " % absorbed + text
				draw_set_transform(point, 0.0, Vector2.ONE * scale_px)
				for side in [-1, 1]:
					var center := Vector2(side * (5.0 + 19.0 * k), 0.0)
					var angle := 0.0 if side == 1 else PI
					draw_arc(center, 20.0, angle - 1.20, angle + 1.20, 14, Color(Color("b6deff"), alpha), 3.1, true)
			var motion := 0.0 if reduced else sin(PI * clampf(k * 2.4, 0.0, 1.0))
			var facing := direction.normalized() if direction.length_squared() > 3.0 else Vector2(float(f.facing), 0)
			var squash := Vector2(1.0 + motion * 0.12, 1.0 - motion * 0.10)
			draw_set_transform(point + facing * scale_px * motion * 4.0, 0.0, squash * scale_px)
			var radius := 12.0 + 21.0 * ease(maxf(0.0, (k - 0.10) / 0.9), 0.6)
			draw_arc(Vector2.ZERO, radius, -0.35, TAU * 0.85, 24, Color(edge, alpha * 0.72), 1.8, true)
			var light_age := float(f.age) / Light.HIT_TIME
			if light_age < 1.0:
				var gain := 0.42 if reduced else (0.82 if absorbed > 0 else 0.62)
				draw_texture_rect(HIT_FLARE, Rect2(-53, -17, 106, 34), false,
					Color(Light.IMPACT, gain * (1.0 - light_age)))
			if not reduced and k < 0.72:
				_burst(Vector2.ZERO, radius * 0.94, Color(ink, alpha * 0.6), 4)
		"blocked":
			text = "缓冲 · HP 0" if event.get("blocked") == "缓冲" else "盾挡 %d · HP 0" % amount
			draw_set_transform(point, 0.0, Vector2.ONE * scale_px)
			_bracket(15.0 + 15.0 * k, Color(color, alpha * 0.75), 1.7, true)
		"hp_loss":
			text = "HP −%d" % amount
			color = Color("ffcdb1")
		"debuff":
			text = String(event.get("label", "减益"))
			color = Color("e2c2ff")
		"no_damage":
			text = "无伤"
			color = Color("cbd2de")
		"heal_result":
			text = "核心 +%d" % amount
			color = Color("a2edbe")
			draw_set_transform(point, 0.0, Vector2.ONE * scale_px)
			draw_line(Vector2(-9, 0), Vector2(9, 0), Color(color, alpha), 3.0, true)
			draw_line(Vector2(0, -9), Vector2(0, 9), Color(color, alpha), 3.0, true)
		"shield_gain":
			text = "防护 +%d" % amount
			draw_set_transform(point, 0.0, Vector2.ONE * scale_px)
			_bracket(22.0 - 6.0 * k, Color(color, alpha), 2.4, true)
	draw_set_transform(Vector2.ZERO)
	var lane := int(f.get("lane", 0))
	var font_size := App.font_px(App.FONT_MAIN)
	var label_size := ceilf(App.head_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x) + 10.0
	var font_height := App.head_font().get_height(font_size)
	var top_global = project.call(f.b, f.label_anchor)
	if top_global == null:
		return
	var top: Vector2 = get_global_transform_with_canvas().affine_inverse() * top_global
	var label_height := font_height + 4.0
	var rise := 6.0 + 12.0 * k + lane * (label_height + 2.0)
	var corner := top - Vector2(label_size * 0.5, label_height + rise)
	var viewport_size := get_parent_control().size
	if corner.y < 2.0:
		var half_portrait := absf(point.y - top.y)
		corner.x = point.x + half_portrait + 6.0
		if corner.x + label_size > viewport_size.x:
			corner.x = point.x - half_portrait - label_size - 6.0
		corner.y = point.y + lane * (label_height + 2.0) - label_height * 0.5
	corner.x = clampf(corner.x, 2.0, maxf(2.0, viewport_size.x - label_size - 2.0))
	corner.y = clampf(corner.y, 2.0, maxf(2.0, viewport_size.y - label_height - 2.0))
	draw_rect(Rect2(corner, Vector2(label_size, label_height)), Color(0.06, 0.08, 0.11, alpha * 0.95))
	var baseline := corner + Vector2(5.0, 2.0 + App.head_font().get_ascent(font_size))
	draw_string(App.head_font(), baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(color, alpha))

func _move_offset(form: String, t: float, trail: int) -> Vector2:
	var hop := sin(t * PI)
	match form:
		"bolts", "shell", "slime": return Vector2(0, -absf(sin(t * 2.0 * PI)) * (16 + trail * 4))
		"hook", "crescent": return Vector2(hop * (13 + trail * 3), -hop * (38 + trail * 5))
		"electric", "prism": return Vector2(11 * sin(t * TAU) * hop, -absf(sin(t * PI * 3.0)) * hop * 16)
		"medical", "aperture": return Vector2(0, -hop * (27 + trail * 6))
		"embers": return Vector2(-8 * hop, 7 * hop)
		"scanner", "barricade", "spear": return Vector2(0, -hop * 4)
	return Vector2(0, -hop * (9 + trail * 5))

func _stroke(points: Array, ink: Color, w := 2.0) -> void:
	if points.size() > 1:
		draw_polyline(PackedVector2Array(points), ink, w, true)

func _blade(p: Vector2, r: float, tilt: float, ink: Color, edge: Color, width: float) -> void:
	var points := PackedVector2Array()
	for i in range(17):
		var u := float(i) / 16
		points.append(p + Vector2.from_angle(tilt - 1.25 + u * 2.50) * (r + sin(u * PI) * 2))
	for i in range(16, -1, -1):
		var u := float(i) / 16
		points.append(p + Vector2.from_angle(tilt - 1.25 + u * 2.50) * (r - sin(u * PI) * width - 1.5))
	draw_colored_polygon(points, ink)
	draw_polyline(points.slice(0, 17), edge, 2.1, true)

func _bracket(r: float, ink: Color, width: float, diamond := false) -> void:
	for i in range(4):
		var tilt := PI * 0.5 * i + (PI * 0.25 if diamond else 0.0)
		var a := Vector2(r, r - 10).rotated(tilt)
		var b := Vector2(r, r).rotated(tilt)
		var c := Vector2(r - 10, r).rotated(tilt)
		_stroke([a, b, c], ink, width)

func _burst(p: Vector2, r: float, ink: Color, count := 6) -> void:
	for i in range(count):
		var ray := Vector2.from_angle(TAU * float(i) / count + 0.17)
		draw_line(p + ray * r * 0.39, p + ray * r, ink, 2.0, true)

func _arrow(p: Vector2, r: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([p + Vector2(r, 0), p + Vector2(-r * 0.48, -r * 0.38), p + Vector2(-r * 0.12, 0), p + Vector2(-r * 0.48, r * 0.38)]), color)

func _poly(n: int, p: Vector2, r: float, rot: float, ink: Color, fill := false) -> void:
	var points := PackedVector2Array()
	for j in range(n + (0 if fill else 1)):
		points.append(p + r * Vector2.from_angle(rot + j * TAU / n))
	if fill:
		draw_colored_polygon(points, ink)
	else:
		draw_polyline(points, ink, 2.6, true)

func _objective(k: float, ink: Color, edge: Color, kind: String) -> void:
	if kind == "task_complete":
		_bracket(22 + 26 * k, edge, 2.8, true)
		_stroke([Vector2(-14, -2), Vector2(-5, 7), Vector2(15, -13)], edge, 3.0)
	elif kind == "command":
		_bracket(28 + 21 * k, ink, 2.0)
		for i in range(3):
			_arrow(Vector2(16 + 13 * i + 20 * k, 31), 11, edge)
	else:
		draw_arc(Vector2.ZERO, 20 + 21 * k, 0, TAU * (0.33 + 0.67 * k), 29, ink, 2, true)

func _depart(k: float, ink: Color, edge: Color) -> void:
	var r := 12 + k * 48
	for i in range(5):
		var v := Vector2.from_angle(float(i) * 1.26 + 0.3)
		var p := v * r + Vector2(0, -25 * k)
		_poly(4, p, 6.5 * (1.0 - k) + 1.6, v.angle() + k * 1.5, ink, true)
	if k < 0.6:
		draw_arc(Vector2.ZERO, r * 0.65, 0.2, TAU - 0.8, 23, edge, 2.3, true)

func _motif(form: String, k: float, dst: Vector2, ink: Color, edge: Color, hits: int) -> void:
	var reach := dst.x
	var travel := ease(clampf(k * 2.0, 0.0, 1.0), 0.65)
	var p := dst * travel
	match form:
		"page":
			for n in 2:
				var leaf := p + Vector2(-9.0 * n, -3.0 * n)
				_stroke([leaf + Vector2(-10, -10), leaf + Vector2(11, -6), leaf + Vector2(6, 10), leaf + Vector2(-13, 5), leaf + Vector2(-10, -10)], edge if n == 0 else ink, 1.9)
		"wind":
			for n in range(-1, 2):
				var curl := p + Vector2(-13 * absi(n), 9 * n)
				_stroke([curl + Vector2(-20, 3), curl + Vector2(-9, -2), curl + Vector2(6, -2), curl + Vector2(13, -7)], ink if n else edge, 2.1)
		"airburst":
			for n in 3:
				var center := p - Vector2(11 * n, 0)
				draw_arc(center, 9 + n * 4 + k * 8, -1.25, 1.25, 17, edge if n == 0 else ink, 2.0, true)
		"crescent":
			var cut := dst * clampf((k - 0.10) * 2.0, 0.1, 1.0) + Vector2(-12, 7)
			_blade(cut, 28 + 19 * k, -1.28 + minf(2.4, 4 * k), ink, edge, 10)
			if k > 0.36:
				_stroke([dst + Vector2(-38, 18), dst + Vector2(-12, 8), dst + Vector2(24, -6)], edge, 2)
		"bowline":
			var release := clampf((k - 0.18) * 2.5, 0, 1)
			draw_arc(Vector2.ZERO, 16, -1.37, 1.37, 25, ink, 2.4, true)
			_stroke([Vector2(4, -15), Vector2(-13 * (1.0 - release), 0), Vector2(4, 15)], edge, 1.9)
			for i in range(-1, 2):
				var tip := Vector2(reach * release, float(i) * (3.0 + release * 9.0))
				draw_line(tip - Vector2(30, i * 3), tip, ink, 1.7, true)
				_arrow(tip, 6.5, edge)
		"sonar", "engine":
			var center := Vector2(reach * travel if reach > 34 else 0.0, 0)
			for i in range(3):
				var r := 10.0 + 38.0 * k + i * 7.0
				var spin := k * 1.8 + i * 0.6
				draw_arc(center, r, spin, spin + PI * 1.4, 28, Color(edge if i == 0 else ink, ink.a * (1.0 - i * 0.22)), 2.0, true)
			_poly(4, center, 6.0, PI * 0.25, edge, true)
		"bolts":
			for i in range(clampi(hits, 1, 3)):
				var life := clampf((k - i * 0.11) * 2.5, 0.0, 1.0)
				if life <= 0.0:
					continue
				var tip := Vector2(reach * life, -5 + 8 * i)
				draw_line(tip - Vector2(28, 0), tip, edge, 2.2, true)
				_arrow(tip, 8, ink)
				if life == 1.0:
					_burst(tip, 14 + 8 * k, edge, 3)
		"spear":
			_arrow(p, 28 + 10 * sin(k * PI), ink)
			_stroke([p - Vector2(minf(reach * travel, 62), 0), p + Vector2(22, 0)], edge, 2.4)
			for j in range(2):
				_arrow(p - Vector2(34 + j * 15, 0), 11 - j * 2, Color(edge, edge.a * (0.56 - 0.15 * j)))
		"medical":
			for j in range(3):
				var d := clampf(k * 1.6 - j * 0.16, 0.0, 1.0)
				if d <= 0:
					continue
				var q := p + Vector2(0, 10 - d * 34)
				draw_arc(q, 10 + 19 * d, -0.6, 5.0, 28, ink, 2.0, true)
				var fog := q + Vector2(11 * cos(j * 2.5 + k * 3), -5 - 13 * k)
				draw_circle(fog, 4 + k * 4, Color(edge, edge.a * 0.44))
			_stroke([p + Vector2(-7, -9), p + Vector2(8, -9)], edge, 2.1)
			_stroke([p + Vector2(0, -16), p + Vector2(0, -2)], edge, 2.1)
		"hook":
			var ext := minf(1, k * 3.5) * (1.0 - 0.48 * smoothstep(0.54, 0.94, k))
			var tip := dst * ext
			_stroke([Vector2.ZERO, tip * 0.34 + Vector2(0, 17 * sin(k * TAU)), tip * 0.72 + Vector2(0, -9 * sin(k * TAU)), tip], ink, 2.4)
			_stroke([tip + Vector2(-9, -8), tip + Vector2(6, -6), tip + Vector2(11, 2), tip + Vector2(5, 11), tip + Vector2(-5, 9)], edge, 3.0)
		"reticle":
			if k < 0.43:
				_aim(dst, 30 - k * 36, edge)
			else:
				draw_line(Vector2.ZERO, dst, Color(ink, ink.a * 0.63), 3, true)
				draw_line(dst - Vector2(39, 0), dst, edge, 2, true)
				_burst(dst, 9 + k * 28, edge, 9)
		"electric":
			var cap := maxf(14.0, reach * travel)
			var points: Array[Vector2] = [Vector2.ZERO]
			for j in range(1, 7):
				points.append(Vector2(cap * j / 7.0, sin(j * 13.0 + floorf(k * 9.0) * 2.4) * (8 + 7 * sin(j * 0.5))))
			points.append(Vector2(cap, 0))
			_stroke(points, ink, 5)
			_stroke(points, edge, 1.8)
			for j in [2, 4]:
				var q := points[j]
				_stroke([q, q + Vector2(7, -18), q + Vector2(21, -23), q + Vector2(28, -31)], ink, 1.6)
				draw_circle(q, 3.3, edge)
		"shell":
			var center := dst * (0.2 + travel * 0.8)
			for j in range(3):
				var q := center + Vector2(-16 + j * 17, abs(j - 1) * 9)
				_poly(6, q, 12 + 6 * sin(k * PI), PI / 6, Color(ink, ink.a * 0.29), true)
				_poly(6, q, 12 + 6 * sin(k * PI), PI / 6, edge)
			var ball := p + Vector2(0, -30 * abs(sin(k * TAU * 1.25)))
			draw_circle(ball, 5.6, edge)
		"crosscut":
			for i in range(maxi(3, mini(5, hits + 1))):
				var lag := k - i * 0.075
				if lag < 0:
					continue
				var q := dst * clampf(lag * 2.7, 0.4, 1.0) + Vector2(-20 + i * 7, 1)
				var dir := 1 if i % 2 == 0 else -1
				_blade(q, 24 + lag * 9, dir * (0.67 + lag * 1.2), Color(ink, ink.a * maxf(0.18, 1 - lag)), edge, 8)
		"prism":
			for i in range(3):
				var arm := (i - 1) * 0.47
				var q := p + Vector2(10 + k * 19, -(i - 1) * (12 + k * 21))
				_stroke([Vector2.ZERO, p * 0.54 + Vector2(0, i * 3), q], ink if i % 2 == 0 else edge, 1.6)
				_poly(3, q, 12 + 9 * sin(k * PI), arm + k * 1.9, Color(ink, ink.a * 0.38), true)
				_poly(3, q, 12 + 9 * sin(k * PI), arm + k * 1.9, edge)
		"aperture":
			var q := dst
			_aim(q, 37 - minf(k * 47, 20.0), ink)
			if k > 0.30:
				_poly(6, q, 14 + 18 * k, 0.55, edge)
				draw_circle(q, 4.0, edge)
		"cards":
			for i in range(3):
				var u := clampf(k * 1.6 - i * 0.085, 0.0, 1.0)
				if u < 0.02:
					continue
				var q := dst * u + Vector2(-18 + i * 14, 14 - i * 11)
				var w := 11 * maxf(0.14, abs(cos(u * PI)))
				var card := Rect2(q - Vector2(w, 16), Vector2(w * 2, 32))
				draw_rect(card, Color(ink, ink.a * 0.36))
				draw_rect(card, edge, false, 1.7)
				_poly(4, q, w * 0.60, 0, edge)
		"scanner":
			var q := dst * minf(1, k * 2.65)
			var d := 18 + 36 * k
			draw_colored_polygon(PackedVector2Array([q, q + Vector2(d, -d * 0.43), q + Vector2(d, d * 0.36)]), Color(ink, ink.a * 0.30))
			_stroke([q + Vector2(9, 0), q + Vector2(d, 0)], edge, 2.6)
			if k > 0.35:
				_aim(dst, 12 + 7 * k, edge)
		"embers":
			for j in range(10):
				var t := clampf(k * 1.64 - j * 0.051, 0, 1)
				var q := Vector2(reach * t, 10 - (13 + j % 3 * 10) * sin(t * PI))
				_poly(4, q, 3.0 + 6 * sin(t * PI), t + j, edge if j % 3 == 0 else ink, true)
			draw_arc(p + Vector2(0, 10), 10 + k * 17, 0.12, PI - 0.1, 20, ink, 3.0, true)
		"slime":
			var q := p + Vector2(0, -26 * sin(k * PI))
			draw_polyline(PackedVector2Array([q + Vector2(-19, 13), q + Vector2(-9, -3), q + Vector2(2, 5), q + Vector2(16, -8)]), ink, 5, true)
			for i in range(5):
				draw_circle(q + Vector2((i - 2) * (6 + k * 11), 13 - (i % 2 + 1) * 14 * sin(k * PI)), 4 + i % 2, edge)
		"baton":
			for i in range(mini(3, hits)):
				var q := dst * clampf(k * 2.0, 0.32, 1.0) - Vector2(8 * i, 0)
				_stroke([q + Vector2(-29, -35 + 17 * i), q + Vector2(21, 19 - 6 * i)], ink, 8)
			_burst(p, 13 + k * 15, edge, 4)
		"breach":
			for i in range(4):
				var t := clampf(k * 2.4 - i * 0.11, 0, 1)
				var q := dst * t - Vector2(6 * i, 0)
				_stroke([q + Vector2(-9, -9), q, q + Vector2(-9, 9)], ink, 3)
		"barbs":
			var q := dst * clampf((k - 0.15) * 2.8, 0, 1)
			_stroke([q - Vector2(27, -4), q + Vector2(8, 0), q - Vector2(19, 5)], ink, 2.9)
			for i in range(3):
				_stroke([q + Vector2(-13 + i * 6, -6), q + Vector2(-9 + i * 6, 0), q + Vector2(-13 + i * 6, 6)], edge, 1.6)
		"barricade":
			for i in range(4):
				var q := p + Vector2(-7 + i * 8, 4)
				draw_rect(Rect2(q - Vector2(4, 20), Vector2(7, 37 * (1.0 - k * 0.45))), Color(ink, ink.a * 0.38))
				_stroke([q + Vector2(0, -20), q + Vector2(0, 15)], edge, 2.1)
		"mortar":
			var tip := Vector2(reach * travel, -46 * sin(travel * PI))
			draw_line(tip - Vector2(28, -9), tip, ink, 8, true)
			_poly(4, tip, 11, 0.52, edge, true)
			if k > 0.36:
				var q := dst if reach < 90.0 else Vector2.ZERO
				_burst(q, 16 + 49 * k, edge, 9)
				draw_arc(q, 13 + 27 * k, 0, TAU, 24, ink, 4, true)
		_:
			_depart(k, ink, edge)

func _aim(q: Vector2, r: float, ink: Color) -> void:
	for i in range(4):
		var tilt := PI * 0.5 * i
		_stroke([q + Vector2(r, 8).rotated(tilt), q + Vector2(r, -8).rotated(tilt)], ink, 2.0)
		_stroke([q + Vector2(r - 6, 0).rotated(tilt), q + Vector2(r + 3, 0).rotated(tilt)], ink, 1.6)

