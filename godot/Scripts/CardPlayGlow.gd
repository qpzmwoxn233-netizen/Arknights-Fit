extends Control
## Cached vertex-gradient rings outside the card; pulsing the child never dims the card face.
const INK := Color("adffe1")
const DISTANCES := [-1.8, 0.0, 2.4, 6.0, 11.0, 16.0]
const INTENSITIES := [0.0, 1.0, 0.55, 0.24, 0.08, 0.0]
var outline := PackedVector2Array()

func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE

func _draw() -> void:
	var n := outline.size()
	if n < 3:
		return
	var normals := PackedVector2Array()
	for i in n:
		var edge := outline[(i + 1) % n] - outline[i]
		normals.append(Vector2(edge.y, -edge.x).normalized())
	var corners := PackedVector2Array()
	for i in n:
		var a := normals[(i + n - 1) % n]
		var b := normals[i]
		corners.append((a + b) / (1.0 + a.dot(b)))
	for layer in DISTANCES.size() - 1:
		var inner: float = DISTANCES[layer]
		var outer: float = DISTANCES[layer + 1]
		var core := Color(INK, INTENSITIES[layer])
		var fading := Color(INK, INTENSITIES[layer + 1])
		for i in n:
			var j := (i + 1) % n
			draw_polygon(PackedVector2Array([
				outline[i] + corners[i] * inner, outline[j] + corners[j] * inner,
				outline[j] + corners[j] * outer, outline[i] + corners[i] * outer,
			]), PackedColorArray([core, core, fading, fading]))
