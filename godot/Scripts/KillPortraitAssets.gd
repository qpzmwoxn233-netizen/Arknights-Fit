extends RefCounted

const Manifest := preload("res://Scripts/KillPortraitManifest.gd")
const SquadRules := preload("res://Scripts/SquadRules.gd")
const PRIVATE_FEATURE := "private_portrait_test"
const RELEASE_DIR := "res://Assets/Presentation/Kill/"
const RELEASE_APPROVALS: Dictionary = {}

static func portrait(key: String) -> Texture2D:
	if key == "yanyou":
		# The relic summon has its own credit and no operator owner.
		return load("res://Assets/Avatars/yanyou.png")
	if not Manifest.ENTRIES.has(key):
		if SquadRules.by_key().has(key):
			push_error("击杀精零清单缺失干员键：" + key)
		return null
	var path: String = Manifest.ENTRIES[key].private_path
	if not (OS.has_feature("editor") or OS.has_feature(PRIVATE_FEATURE)):
		if String(RELEASE_APPROVALS.get(key, "")).strip_edges().is_empty():
			return null
		path = RELEASE_DIR + key + ".png"
	if not ResourceLoader.exists(path, "Texture2D"):
		push_error("缺少击杀精零半身导入资源：%s %s" % [key, path])
		return null
	return load(path) as Texture2D

static func release_blockers() -> PackedStringArray:
	var errors := PackedStringArray()
	for def in SquadRules.candidates():
		var key: String = def.key
		if not Manifest.ENTRIES.has(key):
			errors.append("击杀精零清单缺失干员键：" + key)
		elif String(RELEASE_APPROVALS.get(key, "")).strip_edges().is_empty():
			errors.append("缺少击杀精零半身分发许可：" + key)
		elif not ResourceLoader.exists(RELEASE_DIR + key + ".png", "Texture2D"):
			errors.append("缺少获准导入的击杀精零半身：" + key)
	return errors
