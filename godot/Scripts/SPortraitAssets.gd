extends RefCounted
## Only named, imported Texture2D resources are eligible for a distribution.
## Runtime placement assumes a tightly alpha-trimmed, aspect-preserving canvas.
const ART := "res://Assets/Presentation/SAbility/"
const PRIVATE := "res://Assets/Presentation/SAbilityTest/"
const PRIVATE_FEATURE := "private_portrait_test"
const TRIMMED := Rect2(0, 0, 1, 1)
const ENTRIES := {
	"melan": [ART + "melan.png", TRIMMED, "立绘_玫兰莎_skin1.png"],
	"kroos": [ART + "kroos.png", TRIMMED, "立绘_克洛丝_skin1.png"],
	"fang": [ART + "fang.png", TRIMMED, "立绘_芬_skin1.png"],
	"hibisc": [ART + "hibisc.png", TRIMMED, "立绘_芙蓉_skin1.png"],
	"rope": [ART + "rope.png", TRIMMED, "立绘_暗索_2.png"],
	"glaze": [ART + "glaze.png", TRIMMED, "立绘_安比尔_2.png"],
	"greyy": [ART + "greyy.png", TRIMMED, "立绘_格雷伊_2.png"],
	"snakek": [ART + "snakek.png", TRIMMED, "立绘_蛇屠箱_2.png"],
	"chen": [ART + "chen.png", TRIMMED, "立绘_陈_2.png"],
	"kaleido": [ART + "kaleido.png", TRIMMED, "立绘_镜匠_2.png"],
	"folivo": [ART + "folivo.png", TRIMMED, "立绘_稀音_2.png"],
	"makiri": [ART + "makiri.png", TRIMMED, "立绘_松桐_2.png"],
	"platinum": [ART + "platinum.png", TRIMMED, "立绘_白金_2.png"],
	"wayfarer": [ART + "wayfarer.png", TRIMMED, "立绘_旅骨_2.png"],
	"istina": [ART + "istina.png", TRIMMED, "立绘_真理_2.png"],
	"fengxu": [ART + "fengxu.png", TRIMMED, "立绘_风絮_2.png"],
	"yunji": [ART + "yunji.png", TRIMMED, "立绘_云迹_2.png"],
}
# Record an approval reference per approved asset (not just a website or author credit).
# No PRTS reference checked into .local_portraits is approved for redistribution.
const RELEASE_APPROVALS: Dictionary = {}
const ENGINE_ICON := "res://Assets/Avatars/floating_engine.png"
const PRIVATE_ENGINE_ICON := PRIVATE + "floating_engine.png"
# Authorized elite-zero avatar sources are checked separately from S-ability art.
const AVATAR_APPROVALS: Dictionary = {}
const ELITE_ZERO_AVATARS := {
	"platinum": ["res://Assets/Avatars/platinum.tres", PRIVATE + "avatar_platinum.tres"],
	"wayfarer": ["res://Assets/Avatars/wayfarer.tres", PRIVATE + "avatar_wayfarer.tres"],
	"istina": ["res://Assets/Avatars/istina.png", PRIVATE + "avatar_istina.png"],
	"fengxu": ["res://Assets/Avatars/fengxu.png", PRIVATE + "avatar_fengxu.png"],
	"yunji": ["res://Assets/Avatars/yunji.png", PRIVATE + "avatar_yunji.png"],
}
const LOCAL_DIR := "res://.local_portraits/"
const MAX_LOCAL_SIDE := 768.0

static func resolve_avatar_path(path: String) -> String:
	if OS.has_feature("editor") or OS.has_feature(PRIVATE_FEATURE):
		if path == ENGINE_ICON and ResourceLoader.exists(PRIVATE_ENGINE_ICON, "Texture2D"):
			return PRIVATE_ENGINE_ICON
		for paths: Array in ELITE_ZERO_AVATARS.values():
			if path == paths[0] and ResourceLoader.exists(paths[1], "Texture2D"):
				return paths[1]
	return path

static func local_cut_in_path(key: String) -> String:
	return LOCAL_DIR + "s_" + key + ".png"

# Editor only. Trim the original's transparent border and keep the texture aspect ratio.
static func load_local_cut_in(key: String) -> Texture2D:
	if not OS.has_feature("editor") or not ENTRIES.has(key):
		return null
	var path := local_cut_in_path(key)
	var image := Image.new()
	if not FileAccess.file_exists(path) or image.load(path) != OK or image.is_empty():
		return null
	var region := image.get_used_rect()
	if not region.has_area():
		return null
	if region != Rect2i(Vector2i.ZERO, image.get_size()):
		image = image.get_region(region)
	var factor := minf(1.0, MAX_LOCAL_SIDE / maxf(image.get_width(), image.get_height()))
	if factor < 1.0:
		var px := Vector2(image.get_size()) * factor
		image.resize(maxi(1, roundi(px.x)), maxi(1, roundi(px.y)), Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(image)

static func release_path(key: String) -> String:
	return String(ENTRIES.get(key, [ART + key + ".png"])[0])

static func load_cut_in(key: String) -> Array:
	if not ENTRIES.has(key):
		return []
	var entry: Array = ENTRIES[key]
	var path: String = PRIVATE + key + ".png" if OS.has_feature(PRIVATE_FEATURE) else entry[0]
	if not OS.has_feature(PRIVATE_FEATURE) and not RELEASE_APPROVALS.has(key):
		return []
	if not ResourceLoader.exists(path, "Texture2D"):
		return []
	var tex := ResourceLoader.load(path, "Texture2D", ResourceLoader.CACHE_MODE_IGNORE) as Texture2D
	if tex == null or tex.get_size().x < 1 or tex.get_size().y < 1:
		return []
	var crop: Rect2 = entry[1]
	return [tex, Rect2(crop.position * tex.get_size(), crop.size * tex.get_size())]

static func release_blockers() -> PackedStringArray:
	var blockers := PackedStringArray()
	for def in GameData.DATA["CHARACTERS"]:
		if def.get("token", false):
			continue
		var key: String = def["key"]
		var path := release_path(key)
		if not ENTRIES.has(key) or String(RELEASE_APPROVALS.get(key, "")).strip_edges().is_empty():
			blockers.append("%s · 缺少立绘分发许可 · %s" % [key, path])
		elif not ResourceLoader.exists(path, "Texture2D") or not (ResourceLoader.load(path, "Texture2D", ResourceLoader.CACHE_MODE_IGNORE) is Texture2D):
			blockers.append("%s · 缺少可读的导入立绘 · %s" % [key, path])
	for key in ELITE_ZERO_AVATARS:
		var path: String = ELITE_ZERO_AVATARS[key][0]
		if String(AVATAR_APPROVALS.get(key, "")).strip_edges().is_empty():
			blockers.append("%s · 缺少精英零头像分发许可 · %s" % [key, path])
		elif not ResourceLoader.exists(path, "Texture2D") or not (ResourceLoader.load(path, "Texture2D", ResourceLoader.CACHE_MODE_IGNORE) is Texture2D):
			blockers.append("%s · 缺少可读的精英零头像 · %s" % [key, path])
	if String(RELEASE_APPROVALS.get("floating_engine", "")).strip_edges().is_empty() or not ResourceLoader.exists(ENGINE_ICON, "Texture2D"):
		blockers.append("floating_engine · 缺少获准分发、可导入的技能 座浅.png · " + ENGINE_ICON)
	return blockers
