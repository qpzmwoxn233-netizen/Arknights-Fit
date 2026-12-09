extends RefCounted
## key -> [vector choreography, two inks, kill-card call sign].
const PROFILES := {
	"melan": ["crescent", "d073a8", "ffd7e9", "DUSK DRAW"],
	"kroos": ["bolts", "e3a460", "ffe3aa", "DOUBLE MARK"],
	"fang": ["spear", "6dc9e1", "c5f6ff", "VANGUARD"],
	"hibisc": ["medical", "da93f7", "f4dcff", "VITAL RING"],
	"rope": ["hook", "b8a0fa", "ecdfff", "TETHER SNAP"],
	"glaze": ["reticle", "9cb9fe", "eef5ff", "ONE ROUND"],
	"greyy": ["electric", "8be9ff", "fff3d2", "ARC BREAK"],
	"snakek": ["shell", "eaba8d", "f5f2ac", "HOME RUN"],
	"chen": ["crosscut", "ff625c", "ffe3c5", "CHI XIAO"],
	"kaleido": ["prism", "9cf0d2", "f2dbff", "REFRACTION"],
	"folivo": ["aperture", "b3f8a6", "ffefc7", "STILL FRAME"],
	"makiri": ["cards", "ff797e", "ffe6aa", "LAST HAND"],
	"platinum": ["bowline", "dccfa3", "fff5d4", "PEGASUS RAIN"],
	"wayfarer": ["sonar", "63d0c4", "cefff1", "SUBMERGED SIGNAL"],
	"istina": ["page", "879cd9", "f5eacb", "ISTINA"],
	"fengxu": ["wind", "73c5a1", "e8f7c8", "FENGXU"],
	"yunji": ["airburst", "7ac5eb", "ecf9ff", "YUNJI"],
	"floating_engine": ["engine", "44b9ae", "a6fbe2", ""],
	"camera": ["scanner", "6dffcd", "d8fcff", "SHUTTER UNIT"],
	"yanyou": ["embers", "ff9d47", "ffe8ad", "LANTERN ASH"],
	"slug": ["slime", "b2d777", "ddedbb", ""],
	"soldier": ["baton", "ea6a59", "ffca9b", ""],
	"longmen_patrol": ["breach", "d2a065", "f6d9ab", ""],
	"longmen_crossbow": ["barbs", "dc9cc4", "ffdaec", ""],
	"longmen_guard": ["barricade", "a3b4d7", "dcecff", ""],
	"longmen_boss": ["mortar", "ff8852", "ffdc9b", ""],
	"neutral": ["neutral", "9ea9b8", "e1e8ee", "SIGNAL LOST"],
}
const SLOTS := [&"occupy", &"move", &"task_complete", &"tactic", &"command", &"kill"]
const PLAYER_KEYS := ["melan", "kroos", "fang", "hibisc", "rope", "glaze", "greyy", "snakek", "chen", "kaleido", "folivo", "makiri", "platinum", "wayfarer", "camera", "yanyou", "istina", "fengxu", "yunji"]
const FOLEY_DIR := "res://Assets/Presentation/Foley/"

static func profile(key: String) -> Array:
	return PROFILES.get(key, PROFILES["neutral"])

static func audio_path(key: String, slot: String) -> String:
	if key == "wayfarer" and slot == "command":
		return ""
	if key in PLAYER_KEYS and slot in SLOTS:
		return FOLEY_DIR + key + "_" + slot + ".wav"
	if slot == "kill":
		return FOLEY_DIR + "neutral_kill.wav"
	return ""
