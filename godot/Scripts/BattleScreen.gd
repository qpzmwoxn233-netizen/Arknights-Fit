extends Control
## 战斗界面

## 棋子外框：在角色朝向一侧画一个黄色箭头
## 箭头全部用固定像素尺寸，绝不随控件 size 缩放；描边是等距外扩而非整体放大
class UnitFrame extends PanelContainer:
	const ARROW_LEN := 9.0    # 三角全长：底边压住外框 1px，尖端向外伸 8px
	const ARROW_HALF := 9.0   # 三角半高
	const ARROW_EDGE := 2.0   # 描边等距外扩像素
	var facing := 1

	func _ready() -> void:
		resized.connect(queue_redraw)

	func set_facing(f: int) -> void:
		var s := 1 if f >= 0 else -1
		if s == facing:
			return
		facing = s
		queue_redraw()

	func _draw() -> void:
		# 布局尚未完成（size 为 0 / 过小）时不画，避免画出畸形小三角
		if size.x < ARROW_LEN + 4.0 or size.y < ARROW_HALF * 2.0 + ARROW_EDGE * 2.0:
			return
		var sgn := 1.0 if facing > 0 else -1.0
		var base_x := (size.x - 1.0) if facing > 0 else 1.0
		var mid_y := size.y * 0.5
		var tri := PackedVector2Array([
			Vector2(base_x, mid_y - ARROW_HALF),
			Vector2(base_x + ARROW_LEN * sgn, mid_y),
			Vector2(base_x, mid_y + ARROW_HALF),
		])
		# 描边：三个顶点各自沿「顶点→重心」方向外移固定像素，描边宽度恒定，
		# 不会像整体按比例放大那样在尖端堆出一大截黑三角
		var centroid := (tri[0] + tri[1] + tri[2]) / 3.0
		var outline := PackedVector2Array()
		for p in tri:
			var d := p - centroid
			outline.append(p + (d.normalized() if d.length() > 0.001 else Vector2(sgn, 0.0)) * ARROW_EDGE)
		draw_colored_polygon(outline, Color(0.06, 0.07, 0.09, 0.95))
		draw_colored_polygon(tri, Color("ebc874"))

## 敌方棋子上的「弧光单元」标记：格雷伊⑤的技能图标 + 当前会造成伤害
## 图标缺失（未放置 / 未导入）时退回亮青圆环占位，不报错
class ArcBadge extends Control:
	const ICON_PATH := "res://Assets/Icons/arc_static_discharge.png"
	var bonus := 0
	var tex: Texture2D = null

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)
		if tex == null and ResourceLoader.exists(ICON_PATH):
			tex = load(ICON_PATH)
		queue_redraw()

	func _draw() -> void:
		if size.x < 44.0 or size.y < 44.0:
			return
		var px := clampf(size.x * 0.42, 26.0, 34.0)
		var box := Rect2(Vector2(size.x - px - 3.0, 3.0), Vector2(px, px))
		var c := box.position + box.size * 0.5
		# 亮色底衬 + 光晕：深色棋盘上也要一眼看见
		draw_circle(c, px * 0.78, Color(0.42, 0.82, 1.0, 0.26))
		draw_circle(c, px * 0.62, Color(0.05, 0.09, 0.14, 0.94))
		draw_arc(c, px * 0.58, 0.0, TAU, 32, Color(0.62, 0.92, 1.0, 0.95), 2.0)
		if tex != null:
			draw_texture_rect(tex, box.grow(-5.0), false)
		else:
			draw_arc(c, px * 0.34, 0.0, TAU, 24, Color("11cfa9"), 2.5)
			draw_circle(c, px * 0.10, Color("11cfa9"))
		# 当前造成伤害 = 1 + bonus，画在图标右下角标
		var font := get_theme_default_font()
		var badge_size := App.font_px(App.FONT_DETAIL)
		var value := str(1 + bonus)
		var extent := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, badge_size)
		var radius := maxf(extent.x, extent.y) * 0.5 + 2.0
		var bc := Vector2(size.x - radius - 1, c.y + px * 0.48)
		draw_circle(bc, radius, Color(0.09, 0.06, 0.03, 0.96))
		draw_arc(bc, radius, 0.0, TAU, 24, Color("ebc874"), 2.0)
		draw_string(font, bc + Vector2(-extent.x * 0.5, font.get_ascent(badge_size) - extent.y * 0.5),
			value, HORIZONTAL_ALIGNMENT_LEFT, -1, badge_size, Color("f2d79a"))

const Glossary := preload("res://Scripts/UnitGlossary.gd")
const Archive := preload("res://Scripts/CodexText.gd")
const TaskBrief := preload("res://Scripts/TaskBrief.gd")

const CardFace := preload("res://Scripts/PlayingCard.gd")
const HandFan := preload("res://Scripts/HandFan.gd")
const TacticalMap := preload("res://Scripts/TacticalMap.gd")
const BattlePresentation := preload("res://Scripts/BattlePresentation.gd")
const FxStyle := preload("res://Scripts/BattleFxStyle.gd")
const LEVEL_BACKDROPS := {
	0: "res://Assets/Backgrounds/rhodes_training.png",
	1: "res://Assets/Backgrounds/chernobog.png",
	2: "res://Assets/Backgrounds/longmen_outer_ring.png",
	Game.Longspring.ID: Game.Longspring.BACKDROP,
}

var main: Control
var game: Game
var _longspring_map: Control
var longspring_vote := {}
var _hand_wrap: Control
## Optional read model and action endpoint used by an external authority.
## In this mode the renderer never calls a mutating Game method locally.
var _external_renderer := false
var action_sink: Callable = Callable()
const DanmakuOverlay := preload("res://Scripts/CoopDanmakuOverlay.gd")
var danmaku: DanmakuOverlay
var danmaku_space: Control
var danmaku_band: Control
var _coop_may_play := true
var _coop_may_stuck_pass := true
var _coop_settling := false
var _coop_ended := false
var _coop_may_deploy := true
var _viewer_seat := 0
var _setup_progress := ""

var topbar: Control
var top_left: HBoxContainer
var top_right: HFlowContainer
var board: VBoxContainer
var _board_scroll: ScrollContainer
var action_panel: VBoxContainer
var action_notes: HBoxContainer
var action_bar: HBoxContainer
var action_scroll: ScrollContainer
var hand_layer: Control
var hand_box: HandFan
var piles_box: Control
var inspector: VBoxContainer
var inspector_scroll: ScrollContainer
const RecruitArt := preload("res://Scripts/RecruitPortrait.gd")
const Settlement := preload("res://Scripts/RunSettlement.gd")
const LMD_ICON := "res://Assets/Currency/lmd.png"
const ORUNDUM_ICON := "res://Assets/Currency/orundum.png"
var settlement: Settlement
const Feedback := preload("res://Scripts/FeedbackLight.gd")
var _settlement_light_shown := false
var coop_trophy_reader: Callable
var lmd_value: Label
var orundum_value: Label
var log_panel: PanelContainer
var _log_dock: Control
var _log_surface: Control
var _log_toggle: Button
var _log_open := false
var _wide_log_open := true
var coop_return_caption := "确认回到原房间"
var coop_return_confirmed := false
var _keyword_toggle: Button
var keyword_panel: Control
var keyword_list: VBoxContainer
var shown_keywords := PackedStringArray()
var task_detail_layer: Control
var log_label: RichTextLabel
var log_scroll: ScrollContainer
var log_latest_button: Button
var _log_flush_queued := false
var _log_last_entry: Dictionary = {}
var _log_displayed := 0
var _log_follow_latest := true
var _log_read_offset := 0.0
var _log_unread := false
var map_info_layer: Control
var banner_layer: Control
var modal_layer: Control
var relic_layer: Control
var unit_layer: Control
var hint_label: Label
var end_btn: Button

var selected = null        # {"type":"char"/"enemy", "ref":...}
var shake_left := 0.0
var shake_amp := 0.0
var shake_clock := 0.0
var performance: BattlePresentation
var _fx_rooms: Dictionary = {}

var unit_nodes := {}
var banner_queue: Array = []
var banner_active := false
var _ability_tween: Tween
var _ability_paused_for_cut_in := false
var _ability_panel: Control
var _ability_actor: Dictionary = {}
var map_view: TacticalMap
var map_roster: HBoxContainer
var _map_roster_dock: HBoxContainer
var _teammate_locator: Button
var _teammate_actor_key := ""
var _teammate_seat_name := ""
var map_zoom_label: Label
var map_target_btn: Button
var map_backdrop: TextureRect
var _map_rooms: Array = []
var _map_board_number := -1
var _map_link_snapshot: Array = []
var _map_targets_signature := ""
var _map_target_cursor := 0

## Pass {"game": Game, "action_sink": Callable, "settlement": RunSettlement or null}.
## The caller updates that same Game and emits its changed signal after applying state.
func setup(m: Control, args: Dictionary) -> void:
	main = m
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_external_renderer = args.get("game") is Game
	game = args["game"] if _external_renderer else Game.new()
	if _external_renderer:
		_viewer_seat = int(args.get("your_slot", 0))
		var sink = args.get("action_sink")
		if sink is Callable:
			action_sink = sink
		settlement = args.get("settlement") as Settlement
	else:
		# 选关：老调用方传 {"level": 1} 即切尔诺伯格。
		_configure_solo_game(args)
		settlement = Settlement.new(Profiles.store, bool(args.get("official_run", false)))
		var profile_id := settlement.profile_id if settlement.eligible else Profiles.store.active_id()
		game.solo_nickname = Profiles.store.profile(profile_id).get("nick", "默认档案")
		game.run_ended.connect(settlement.finish)
	game.changed.connect(_on_changed)
	game.log_added.connect(_on_log)
	_build()
	game.presentation.connect(_receive_presentation)
	performance.combat_feedback.connect(_on_combat_feedback)
	Settings.changed.connect(_on_setting_changed)
	_refresh()
	# An injected Game is a read-only render model. Never run the solo CLI/demo
	# bootstrap against it, even if the caller happens to pass those arguments.
	if _external_renderer:
		_sync_external_log()
		return
	if args.get("demo", false):
		_demo_start(int(args.get("rounds", 0)))
	elif int(args.get("rounds", 0)) > 0:
		_fast_forward(int(args["rounds"]))
	if args.get("banner", false):
		_banner("【制式拔刀剑】", "玫兰莎 · 能力激活", App.GOLD, 8.0, true, game.solo_nickname, {"key":"melan"})
	if args.get("wheel", false) and game.final_battle_round() > 0:
		game.round = game.final_battle_round() - 1
		game.start_round()
		_refresh()
	# 调试：配合 --panel=relics 检查已装备、未装备和独立藏品的排版。
	if args.get("ownrelics", "") != "":
		var fronts := game.front_chars()
		var wearer := 0
		for key in String(args["ownrelics"]).split(",", false):
			var def := game._relic_def(key)
			if def.is_empty():
				continue
			var rr := game.make_relic(def)
			game.relics.append(rr)
			if rr.get("equip", false):
				if wearer < fronts.size():
					fronts[wearer]["equip"] = rr
					fronts[wearer]["upgrade"].append_array(game.craft_cards(rr["cd"]))
					game.refresh_char(fronts[wearer])
					wearer += 1
			else:
				rr["upgrade"].append_array(game.craft_cards({"count": 3}))
				game.refresh_relic(rr)
		_refresh()
	if args.get("panel", "") == "relics":
		_open_relics()
	# 调试：直接弹出「分配升级牌」弹窗，核对角色卡 + 藏品升级区两段的排版
	if args.get("upgrade", false):
		game.gain_upgrade_cards(3, "调试")
	if args.get("cmd2", false):
		var k2: Dictionary = game.char_by_key.get("kroos", {})
		if not k2.is_empty():
			k2["on_field"] = true
			if k2.get("pos", null) == null:
				k2["pos"] = {"y": 1, "x": 1}
			k2["upgrade"].append_array(game.craft_cards({"tokens": [{"v": "X"}, {"v": "X"}]}))
			game.refresh_char(k2)
			selected = {"type": "char", "ref": k2}
			game.use_command(k2, k2["def"]["abilities"][1])
			_refresh()
	if args.get("rig", false):
		game.discard = [{"id": "rig0", "rank": 6, "suit": "C"}]
		game.hand = [
			{"id": "rig1", "rank": 6, "suit": "D"},
			{"id": "rig2", "rank": 3, "suit": "H"},
			{"id": "rig3", "rank": 6, "suit": "S"},
		]
		_refresh()
	if args.get("wild", false):
		var fw: Dictionary = game.char_by_key.get("fang", {})
		if not fw.is_empty():
			fw["on_field"] = true
			if fw.get("pos", null) == null:
				fw["pos"] = {"y": 1, "x": 1}
			fw["upgrade"].append_array(game.craft_cards({"tokens": [{"v": "X"}, {"v": "X"}]}))
			game.refresh_char(fw)
			game.phase = "play"
			game.discard = [{"id": "w0", "rank": 3, "suit": "C"}]
			game.hand = [
				{"id": "w1", "rank": 5, "suit": "S"},
				{"id": "w2", "rank": 4, "suit": "D"},
				{"id": "w3", "rank": 2, "suit": "H"},
			]
			selected = {"type": "char", "ref": fw}
			game.use_command(fw, fw["def"]["abilities"][0])
			_refresh()
	if args.get("enemy", false):
		var en = game.enemies[0] if not game.enemies.is_empty() else null
		if en != null:
			en["upgrade"] = [{"id": 1, "rank": 4, "suit": "S"}, {"id": 2, "rank": 6, "suit": "H"}]
			en["str"] = -1
			selected = {"type": "enemy", "ref": en}
			_refresh()
	if args.get("dir", false):
		var dm: Dictionary = game.char_by_key.get("melan", {})
		if not dm.is_empty():
			dm["on_field"] = true
			if dm.get("pos", null) == null:
				dm["pos"] = {"y": 1, "x": 1}
			dm["upgrade"].append_array(game.craft_cards({"tokens": [{"v": "X"}, {"v": "X"}, {"v": "X"}]}))
			game.refresh_char(dm)
			game.phase = "dispatch"
			dm["flags"]["dispatching"] = true
			game.pending = {"type": "action", "char": dm}
			selected = {"type": "char", "ref": dm}
			game.do_action("tactic")
			game.choose_tactic("a4")
			for e in game.enemies:
				e["hp"] = 1
			game.choose_tactic_dir("front")
			if not args.get("keepup", false):
				while not game.pending_upgrades.is_empty():
					game.auto_assign_upgrades()
	if args.get("relic", false):
		var rm: Dictionary = game.char_by_key.get("melan", {})
		if not rm.is_empty():
			rm["on_field"] = true
			if rm.get("pos", null) == null:
				rm["pos"] = {"y": 1, "x": 1}
			var eq := game.make_relic(game._relic_def("r10"))
			rm["equip"] = eq
			rm["upgrade"].append_array(game.craft_cards(eq["cd"]))
			game.relics.append(eq)
			game.refresh_char(rm)
			game.phase = "dispatch"
			rm["flags"]["dispatching"] = true
			game.pending = {"type": "action", "char": rm}
			selected = {"type": "char", "ref": rm}
			_refresh()
			game.do_action("tactic")
	if args.get("chen", false) or args.get("kaleido", false) or args.get("chenkick", false) or args.get("chena5", false):
		if game.phase == "setup" and game.setup_choices.size() >= 2:
			var picks: Array = []
			for ch in game.setup_choices.slice(0, 2):
				picks.append(String(ch["key"]))
			game.begin_setup(picks)
		_refresh()
	if args.get("chen", false):
		var chen: Dictionary = game.char_by_key.get("chen", {})
		if not chen.is_empty():
			chen["on_field"] = true
			if chen.get("pos", null) == null:
				chen["pos"] = {"y": 1, "x": 1}
			chen["upgrade"].append_array(game.craft_cards({"tokens": [{"r": 3}, {"r": 3}]}))
			chen["upgrade"].append_array(game.craft_cards({"tokens": [{"r": 1}, {"r": 2}, {"r": 5}]}))
			chen["upgrade"].append_array(game.craft_cards({"tokens": [{"r": 4}]}))
			game.refresh_char(chen)
			selected = {"type": "char", "ref": chen}
			_refresh()
	if args.get("kaleido", false):
		var kal: Dictionary = game.char_by_key.get("kaleido", {})
		if not kal.is_empty():
			kal["on_field"] = true
			if kal.get("pos", null) == null:
				kal["pos"] = {"y": 1, "x": 1}
			kal["upgrade"].append_array(game.craft_cards({"tokens": [{"r": 1}]}))
			kal["upgrade"].append_array(game.craft_cards({"tokens": [{"r": 3}, {"r": 2}]}))
			kal["upgrade"].append_array(game.craft_cards({"tokens": [{"r": 6}, {"r": 6}]}))
			kal["upgrade"].append_array(game.craft_cards({"tokens": [{"r": 2}, {"r": 4}, {"r": 5}, {"r": 6}]}))
			game.refresh_char(kal)
			selected = {"type": "char", "ref": kal}
			_refresh()
	if args.get("chena5", false):
		var c5: Dictionary = game.char_by_key.get("chen", {})
		if not c5.is_empty():
			c5["on_field"] = true
			if c5.get("pos", null) == null:
				c5["pos"] = {"y": 1, "x": 1}
			c5["upgrade"].append_array(game.craft_cards({"tokens": [{"r": 3}, {"r": 3}]}))
			c5["upgrade"].append_array(game.craft_cards({"tokens": [{"r": 1}, {"r": 2}, {"r": 5}]}))
			c5["upgrade"].append_array(game.craft_cards({"tokens": [{"r": 3}, {"r": 4}]}))
			c5["upgrade"].append_array(game.craft_cards({"allOf": [
				{"tokens": [{"r": 1}, {"r": 2}, {"r": 3}, {"r": 4}, {"r": 5}, {"r": 6}]},
				{"count": 6, "color": "red"},
			]}))
			game.refresh_char(c5)
			game.phase = "play"
			selected = {"type": "char", "ref": c5}
			game.use_command(c5, c5["def"]["abilities"][4])
			_refresh()
	if args.get("chenkick", false):
		var ch2: Dictionary = game.char_by_key.get("chen", {})
		if not ch2.is_empty():
			ch2["on_field"] = true
			ch2["pos"] = {"y": 1, "x": 1}
			ch2["upgrade"].append_array(game.craft_cards({"tokens": [{"r": 1}]}))
			game.refresh_char(ch2)
			game.phase = "dispatch"
			ch2["flags"]["dispatching"] = true
			game.pending = {"type": "action", "char": ch2}
			selected = {"type": "char", "ref": ch2}
			var e0 = game.enemies[0] if not game.enemies.is_empty() else null
			if e0 != null:
				e0["pos"] = {"y": 1, "x": 2}
			game.do_action("tactic")
			game.choose_tactic("a3")
			_refresh()

	if args.get("multi", false):
		var fm: Dictionary = game.char_by_key.get("fang", {})
		if not fm.is_empty():
			fm["on_field"] = true
			if fm.get("pos", null) == null:
				fm["pos"] = {"y": 1, "x": 1}
			fm["upgrade"].append_array(game.craft_cards({"allOf": [
				{"tokens": [{"r": 1}, {"r": 2}, {"r": 3}, {"r": 4}, {"r": 5}, {"r": 6}]},
				{"count": 9},
			]}))
			game.refresh_char(fm)
			fm["dispatched"] = 2
			fm["flags"]["dispatching"] = true
			game.phase = "dispatch"
			game.pending = {"type": "action", "char": fm}
			selected = {"type": "char", "ref": fm}
			game.start_multi(fm, 2, ["attack", "move", "occupy"], "藏锋")
			_refresh()

	# 调试：给第一个敌人挂【弧光单元】/ 强制角色朝向，用于截图核对视觉
	if args.get("arcdebug", null) != null and not game.enemies.is_empty():
		game.enemies[0]["arc"] = {"bonus": int(args["arcdebug"])}
		_refresh()
	if args.get("face", null) != null:
		for cc in game.chars:
			if bool(cc.get("on_field", false)):
				cc["facing"] = int(args["face"])
		_refresh()
	if args.get("sel", "") != "":
		_select_by_key(String(args["sel"]))
	elif selected != null:
		_open_unit_details(selected["type"], selected["ref"])
	if args.has("fx-preview"):
		_preview_presentation(String(args["fx-preview"]))

## Submit a JSON-safe intent to the external authority. The sink receives one
## envelope: {"method": String, "args": Dictionary}. In external-renderer
## mode a missing sink still consumes the input, never falling back to local
## Game mutation.
func _configure_solo_game(args: Dictionary) -> void:
	if bool(args.get("official_run", false)) or args.get("cognition_unlocked") is Array:
		game.cognition_unlocked = Profiles.store.unlocked_operators(Profiles.store.active_id())
	game.set_level(int(args.get("level", 1)), int(args.get("map_seed", -1)), String(args.get("difficulty", "easy")))
	var roster_arg = args.get("roster", null)
	if roster_arg is Array and not roster_arg.is_empty() and (
		game.cognition_unlocked == null or Game.SquadRules.solo_valid(roster_arg, game.cognition_unlocked)):
		game.set_roster(roster_arg)

func _request_coop_action(method: String, args: Dictionary = {}) -> bool:
	if not _external_renderer:
		return false
	if action_sink.is_valid() and accepts_coop_action(method):
		action_sink.call({"method": method, "args": args.duplicate(true)})
	return true

func _dispatch_game_action(method: String, args: Dictionary, solo_action: Callable) -> void:
	if not _request_coop_action(method, args):
		solo_action.call()

func accepts_coop_action(method: String) -> bool:
	match method:
		"longspring_vote":
			return game.phase == "map" and longspring_vote.get("may_vote", false) and int(longspring_vote.get("mine", -1)) < 0
		"begin_setup":
			return game.phase == "setup" and _coop_may_deploy
		"leave_battle", "restart_battle":
			return (game.game_over or game.level_won) and not _coop_settling
	if _coop_settling:
		if not _settlement_reward_open():
			return false
		match _reward_kind():
			"equip": return method == "choose_equip_target"
			"retire": return method == "retire_front"
			"upgrade": return method in ["assign_upgrade", "assign_upgrade_to_relic", "auto_assign_upgrades"]
		return false
	if not _coop_may_play or game.phase in ["setup", "enemy", "over"] or coop_presentation_blocked():
		return false
	if method in ["play_card", "end_play_phase", "stuck_pass", "use_command", "leave_challenge_domain"]:
		return _normal_play_enabled()
	return true

func _reward_kind() -> String:
	return String(game.modal.get("type", "")) if game.modal != null else ("upgrade" if not game.pending_upgrades.is_empty() else "")

func _settlement_reward_open() -> bool:
	return _coop_settling and _coop_may_play and (_reward_kind() in ["equip", "retire"] or (_reward_kind() == "upgrade" and not game.pending_upgrades.is_empty()))

func apply_coop_controls(may_play: bool, may_deploy: bool, setup_progress := "",
		settling := false, may_stuck_pass := true, ended := false) -> void:
	if not _external_renderer:
		return
	_coop_may_play = may_play
	_coop_may_stuck_pass = may_stuck_pass
	_coop_settling = settling
	_coop_ended = ended
	_coop_may_deploy = may_deploy
	_setup_progress = setup_progress
	game.changed.emit()

func _can_play_card(card: Dictionary, as_suit = null) -> bool:
	if not _external_renderer:
		return game.can_play(card, as_suit)
	if game.discard.is_empty():
		return true
	var top: Dictionary = game.discard.back()
	var suit: String = as_suit if as_suit != null else card["suit"]
	return int(card["rank"]) == int(top["rank"]) or suit == _projected_suit(top)

func _projected_suit(top: Dictionary) -> String:
	var used_as = top.get("usedAs")
	return used_as if used_as is String and not used_as.is_empty() else top["suit"]

func _has_legal_play() -> bool:
	if not _external_renderer:
		return game.has_legal_play()
	if game.hand.any(func(card): return _can_play_card(card)):
		return true
	var fang = game.team_char("fang")
	return fang != null and fang.on_field and game.active(fang, "a1") and game.turn_flags.fangWild \
		and not game.turn_flags.fangWildUsed and game.hand.any(func(card): return _can_play_card(card, "C"))

func _normal_play_enabled() -> bool:
	if not _external_renderer:
		return game.phase == "play" and game.pending == null
	return _coop_may_play and not _coop_ended and game.phase == "play" and game.pending == null and game.modal == null \
		and game.pending_upgrades.is_empty() and not game.game_over and not game.level_won and not _coop_settling

func _can_stuck_pass() -> bool:
	return game.phase == "play" and game.pending == null and game.modal == null and game.pending_upgrades.is_empty() \
		and not game.hand.is_empty() and not _has_legal_play() \
		and (not _external_renderer or (_coop_may_stuck_pass and _normal_play_enabled()))

## 调试：直接带 2 名角色开局
func _demo_start(rounds: int = 0) -> void:
	var keys: Array = []
	for c in GameData.DATA["CHARACTERS"]:
		if not c.get("token", false):
			keys.append(c["key"])
		if keys.size() >= 2:
			break
	setup_picked = keys
	game.begin_setup(keys)
	for i in rounds:
		_auto_round()
	_refresh()

## 调试：立刻推演若干轮（不带动画）
func _fast_forward(rounds: int) -> void:
	setup_picked = []
	var keys: Array = []
	for c in game.setup_choices:
		keys.append(c["key"])
	game.begin_setup(keys)
	for i in rounds:
		_auto_round()
	_refresh()

func _auto_round() -> void:
	var guard := 0
	while game.phase != "over" and guard < 400:
		guard += 1
		if game.modal != null and game.modal.type == "thawTransfer":
			game.choose_thaw(game.modal.choices[0])
			continue
		match game.phase:
			"play":
				if game.pending == null and not game.pending_upgrades.is_empty():
					game.auto_assign_upgrades()
				elif game.pending != null:
					game.cancel()
				elif game.has_legal_play():
					var idx := -1
					for i in game.hand.size():
						if game.can_play(game.hand[i], ""):
							idx = i
							break
					if idx >= 0:
						game.play_card(idx, false)
					else:
						break
				else:
					game.end_play_phase()
			"dispatch":
				_auto_dispatch()
			"discard":
				game.discard_card(0)
			"enemy":
				game.enemy_step()
			_:
				break

func _auto_dispatch() -> void:
	var c = game.pending.get("char", null) if game.pending != null else null
	if c == null:
		game.end_dispatch_char()
		return
	var p: Dictionary = game.pending
	match String(p["type"]):
		"yunjiCells", "yunjiStep": game.choose_yunji_cell(p.targets[0].y, p.targets[0].x)
		"attackTarget": game.choose_attack_target(p["targets"][0]["uid"])
		"attackMulti":
			for e in p["targets"]:
				game.choose_attack_target(e["uid"])
			game.confirm_multi_attack()
		"moveTarget":
			var target: Dictionary = p["targets"][0]
			game.choose_move_target(target["y"], target["x"])
		"occupyTarget": game.choose_occupy_task(p["tasks"][0]["id"])
		"remoteOccupy": game.choose_remote_occupy(p["targets"][0]["pos"], p["targets"][0]["task"]["id"])
		"fangSupport": game.choose_fang_support(p["targets"][0]["key"])
		"assistPick": game.choose_assist_target(p["targets"][0]["key"])
		"cameraDiscard":
			for i in game.hand.size():
				if game.pick_camera_discard(i):
					break
		"snakekMode": game.choose_snakek_mode("damage")
		"action": pass
		_: game.cancel()
	if p["type"] != "action":
		return
	var acts: Array = game.available_actions(c)
	for want in ["attack", "occupy", "move", "skip"]:
		for a in acts:
			if a["kind"] == want and a["ok"]:
				game.do_action(want, {})
				return
	game.end_dispatch_char()

# ---------------------------------------------------------------- 布局

func _backdrop_path() -> String:
	return LEVEL_BACKDROPS.get(game.level_id, "")

func _add_level_backdrop(parent: Control, tint: Color) -> void:
	var path := _backdrop_path()
	if path.is_empty() or not ResourceLoader.exists(path, "Texture2D"):
		return
	map_backdrop = TextureRect.new()
	map_backdrop.name = "LevelBackdrop"
	map_backdrop.texture = load(path)
	if path == Game.Longspring.BACKDROP:
		map_backdrop.material = preload("res://Assets/Backgrounds/longspring_street.tres")
	map_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	map_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	map_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_backdrop.modulate = tint
	map_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(map_backdrop)

func _build() -> void:
	var continuous := _uses_continuous_map()
	if continuous:
		# Retain Longmen's fullscreen art behind the pannable map.
		_add_level_backdrop(self, Color(0.62, 0.67, 0.73, 0.44))
	# A Container can temporarily grow to a child's minimum size during a
	# snapshot. Moving that Container would bake the transient size into its
	# anchor offsets. This plain Control moves without measuring the HUD.
	_shake_layer = Control.new()
	_shake_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shake_layer)
	_shake_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 0)
	_shake_layer.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_box = root

	root.add_child(App.gradient_rule([App.GOLD, App.GOLD_DEEP, Color("222c35"), Color("263e3b")]))
	topbar = App.vgrad_panel(Color("293038"), Color("131920"), App.LINE2, 12)
	topbar.custom_minimum_size = Vector2(0, 64)
	root.add_child(topbar)
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 14)
	topbar.add_child(th)
	top_left = HBoxContainer.new()
	top_left.add_theme_constant_override("separation", 10)
	top_left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	th.add_child(top_left)
	_log_toggle = App.button("战报 ▸", 15)
	_log_toggle.name = "ToggleBattleLog"
	_log_toggle.accessibility_name = "展开战报"
	_log_toggle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_log_toggle.toggle_mode = true
	_log_toggle.toggled.connect(_toggle_battle_log)
	th.add_child(_log_toggle)
	if danmaku != null:
		danmaku_space = danmaku.reserve_entry(th)
	top_right = HFlowContainer.new()
	top_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_right.alignment = FlowContainer.ALIGNMENT_END
	top_right.add_theme_constant_override("h_separation", 10)
	top_right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	th.add_child(top_right)

	var mid := HBoxContainer.new()
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 0)
	root.add_child(mid)

	var board_wrap := MarginContainer.new()
	board_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board_wrap.add_theme_constant_override("margin_left", 10)
	board_wrap.add_theme_constant_override("margin_right", 8)
	board_wrap.add_theme_constant_override("margin_top", 10)
	board_wrap.add_theme_constant_override("margin_bottom", 6)
	if continuous:
		mid.add_child(board_wrap)
	else:
		_board_scroll = App.scroll()
		_board_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if danmaku != null:
			var map_column := VBoxContainer.new()
			map_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			mid.add_child(map_column)
			_build_map_roster_dock(map_column)
			_board_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
			map_column.add_child(_board_scroll)
		else:
			mid.add_child(_board_scroll)
		board_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_board_scroll.add_child(board_wrap)
	if not continuous:
		# Keep fixed-board art within the playable area so the hand tray never crops it.
		var tint := Color(1.0, 1.0, 1.0, 0.96) if game.level_id == 0 else Color(0.74, 0.79, 0.84, 0.86)
		_add_level_backdrop(board_wrap, tint)
	board = VBoxContainer.new()
	board.add_theme_constant_override("separation", 8)
	board_wrap.add_child(board)

	var side_panel := App.vgrad_panel(Color("222934"), Color("10151c"), App.LINE, 10)
	side_panel.custom_minimum_size = Vector2(336, 0)
	_log_dock = Control.new()
	_log_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(_log_dock)
	_log_surface = side_panel
	_log_dock.add_child(side_panel)
	side_panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	side_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	side_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	log_panel = PanelContainer.new()
	log_panel.add_theme_stylebox_override("panel", App.panel_style(0.5, App.LINE, 6))
	log_panel.custom_minimum_size = Vector2(0, 168)
	side_panel.add_child(log_panel)
	var lv := VBoxContainer.new()
	log_panel.add_child(lv)
	var wallet := HBoxContainer.new()
	wallet.name = "RunCurrency"
	wallet.add_theme_constant_override("separation", 10)
	lv.add_child(wallet)
	lmd_value = _currency_stat(wallet, LMD_ICON, "本局龙门币", "RunLmd", App.BLUE)
	orundum_value = _currency_stat(wallet, ORUNDUM_ICON, "合成玉 · 待结算", "RunOrundum", App.GOLD)
	if settlement != null and not settlement.binding_error.is_empty():
		var unbound := App.make_label("未绑定档案 · 本局合成玉无法入账", 12, App.ALERT)
		unbound.tooltip_text = settlement.binding_error
		lv.add_child(unbound)
	lv.add_child(App.deco_rule())
	var log_head := HBoxContainer.new()
	lv.add_child(log_head)
	log_head.add_child(App.make_label("战场记录", 13, App.TEXT))
	var log_spacer := Control.new()
	log_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_head.add_child(log_spacer)
	log_latest_button = App.button("回到最新", 12)
	log_latest_button.name = "LatestLog"
	log_latest_button.disabled = true
	log_latest_button.pressed.connect(_scroll_log_latest)
	log_head.add_child(log_latest_button)
	lv.add_child(App.deco_rule())
	var ls := App.scroll()
	ls.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ls.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lv.add_child(ls)
	log_label = App.make_rich("", 13)
	log_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ls.add_child(log_label)
	log_scroll = ls
	ls.get_v_scroll_bar().changed.connect(_restore_log_scroll)
	ls.get_v_scroll_bar().value_changed.connect(_remember_log_scroll)

	action_panel = VBoxContainer.new()
	action_panel.add_theme_constant_override("separation", 0)
	root.add_child(action_panel)
	action_notes = HBoxContainer.new()
	action_notes.alignment = BoxContainer.ALIGNMENT_CENTER
	action_panel.add_child(action_notes)

	action_scroll = App.scroll()
	action_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	action_scroll.follow_focus = true
	action_panel.add_child(action_scroll)
	action_bar = HBoxContainer.new()
	action_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	action_bar.add_theme_constant_override("separation", 8)
	action_bar.custom_minimum_size = Vector2(0, 54)
	action_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action_scroll.add_child(action_bar)

	var hand_wrap := App.vgrad_panel(Color("1f292d"), Color("11151c"), App.LINE2, 10)
	hand_wrap.custom_minimum_size = Vector2(0, 262)
	root.add_child(hand_wrap)
	_hand_wrap = hand_wrap
	hand_layer = Control.new()
	hand_layer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hand_wrap.add_child(hand_layer)
	hand_box = HandFan.new()
	hand_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hand_box.chosen.connect(_on_card_clicked)
	hand_layer.add_child(hand_box)

	hint_label = App.make_label("", 13, App.DIM)
	hint_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	hint_label.position = Vector2(-340, 8)
	hint_label.size = Vector2(330, 20)
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hand_layer.add_child(hint_label)

	end_btn = App.button("结束出牌", 16, true)
	end_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	end_btn.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	end_btn.grow_vertical = Control.GROW_DIRECTION_BEGIN
	end_btn.offset_right = -16
	end_btn.offset_bottom = -12
	end_btn.offset_left = -190
	end_btn.offset_top = -84 if App.touch_ui() else -64
	end_btn.custom_minimum_size = Vector2(160, 46)
	end_btn.pressed.connect(_on_end_pressed)
	hand_layer.add_child(end_btn)

	# 左下：抽牌堆 / 弃牌堆顶端（随时可看）
	piles_box = HBoxContainer.new()
	piles_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	piles_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	piles_box.offset_left = 16
	piles_box.offset_right = 16
	piles_box.offset_top = -8
	piles_box.offset_bottom = -8
	piles_box.add_theme_constant_override("separation", 12)
	piles_box.mouse_filter = Control.MOUSE_FILTER_PASS
	hand_layer.add_child(piles_box)

	banner_layer = Control.new()
	banner_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	banner_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(banner_layer)

	modal_layer = Control.new()
	modal_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_layer.visible = false
	add_child(modal_layer)

	# 「已有藏品」面板：独立一层，免得被 _refresh_modal 关掉
	relic_layer = Control.new()
	relic_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	relic_layer.visible = false
	add_child(relic_layer)

	unit_layer = Control.new()
	unit_layer.name = "UnitDetailsOverlay"
	unit_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	unit_layer.hide()
	add_child(unit_layer)

	task_detail_layer = Control.new()
	task_detail_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	task_detail_layer.hide()
	add_child(task_detail_layer)

	map_info_layer = Control.new()
	map_info_layer.name = "MapInfoOverlay"
	map_info_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map_info_layer.hide()
	add_child(map_info_layer)

	if game.level_id == Game.Longspring.ID:
		_longspring_map = preload("res://Scripts/LongspringMap.gd").new()
		add_child(_longspring_map)
		move_child(_longspring_map, modal_layer.get_index())
		_longspring_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_longspring_map.decided.connect(_longspring_option)
		_longspring_map.pause_requested.connect(func(): main.open_pause())
		_longspring_map.pressure_requested.connect(func():
			_open_map_info("敌情", Game.Longspring.forecast(game.longspring, game.difficulty)))
	performance = BattlePresentation.new()
	performance.mount(self, banner_layer, modal_layer)
	for layer in [modal_layer, relic_layer, unit_layer, task_detail_layer, map_info_layer]:
		layer.visibility_changed.connect(_refresh_hand_glow_block)
	get_viewport().size_changed.connect(_layout_battle_panels)
	_log_surface.minimum_size_changed.connect(_layout_battle_panels)
	_layout_battle_panels()
	set_process(true)

func place_coop_turn_bar(bar: Control, on_map: bool) -> void:
	var dock: Control = _longspring_map.timer_dock if on_map else root_box
	if bar.get_parent() == dock:
		return
	if bar.get_parent() == null:
		dock.add_child(bar)
	else:
		bar.reparent(dock, false)
	if not on_map:
		dock.move_child(bar, _hand_wrap.get_index())

func _compact_battle() -> bool:
	# canvas_items keeps a 1600-wide design space even in a 960px window.
	return get_viewport().size.x <= 1200 or OS.has_feature("mobile")

func _layout_battle_panels() -> void:
	var compact := _compact_battle()
	var width := maxf(336, _log_surface.get_combined_minimum_size().x)
	var open := _log_open if compact else _wide_log_open
	if map_view != null:
		map_view.folded_sidebar_width = width if not compact and not open else 0.0
	_log_dock.custom_minimum_size.x = width if not compact and open else 0.0
	_log_surface.offset_left = -maxf(width, minf(620, size.x * 0.64)) if compact else -width
	_log_surface.visible = open
	_log_toggle.set_pressed_no_signal(open)
	_log_toggle.text = "战报 ▾" if open else "战报 ▸"
	_log_toggle.accessibility_name = "收起战报" if open else "展开战报"
	if is_instance_valid(_keyword_toggle):
		_layout_unit_reader()

func _toggle_battle_log(open: bool) -> void:
	if _compact_battle():
		_log_open = open
	else:
		_wide_log_open = open
	_layout_battle_panels()
	if open:
		_restore_log_scroll.call_deferred()

# ---------------------------------------------------------------- 刷新

func _on_changed() -> void:
	_refresh()
	if _external_renderer:
		_sync_external_log()

func _sync_external_log() -> void:
	# Snapshots may populate logs directly, without replaying their sound effects.
	if not _log_flush_queued and game.logs.size() > 0 and not is_same(game.logs.back(), _log_last_entry):
		_log_flush_queued = true
		_flush_log.call_deferred()

func _log_markup(entry: Dictionary) -> String:
	var cls: String = entry.get("cls", "")
	var col := "#b9bdc4"
	match cls:
		"good": col = "#6fbf8f"
		"bad", "enemyAttack", "lose": col = "#ffb8ac"
		"dmg": col = "#e89d9b"
		"attack": col = "#ebc874"
		"draw", "play": col = "#aeb6c0"
		"dispatch": col = "#d0af62"
		"sys", "round", "wheel": col = "#bcc6d1"
		"win": col = "#f2d79a"
	var text := String(entry.get("text", "")).replace("
", " ")
	text = text.replace("[", "[lb]")
	if text.begins_with("【封线预告】"):
		return "[bgcolor=#451923][color=#fff0d6][b]▲ " + text + "[/b][/color][/bgcolor]
"
	if cls == "round":
		return "[color=#e4ca8e][b]" + text + "[/b][/color]\n"
	return "[color=" + col + "]" + App.num(text) + "[/color]
"

func _log_bottom() -> float:
	var bar := log_scroll.get_v_scroll_bar()
	return maxf(bar.min_value, bar.max_value - bar.page)

func _update_log_latest_button() -> void:
	log_latest_button.disabled = log_scroll.get_v_scroll_bar().value >= _log_bottom() - 2.0
	log_latest_button.text = "回到最新（新）" if _log_unread else "回到最新"

func _remember_log_scroll(value: float) -> void:
	var bottom := _log_bottom()
	# A growing viewport can temporarily clamp the bar even to zero during a hit.
	# Only a move away from our requested, clamped position changes reading intent.
	var expected := bottom if _log_follow_latest else minf(_log_read_offset, bottom)
	if not is_equal_approx(value, expected):
		_log_follow_latest = value >= bottom - 2.0
		_log_read_offset = value
		if _log_follow_latest:
			_log_unread = false
	_update_log_latest_button()

func _restore_log_scroll() -> void:
	var bottom := _log_bottom()
	log_scroll.get_v_scroll_bar().value = bottom if _log_follow_latest else minf(_log_read_offset, bottom)
	_update_log_latest_button()

func _scroll_log_latest() -> void:
	_log_follow_latest = true
	_log_unread = false
	_restore_log_scroll()

func _flush_log() -> void:
	_log_flush_queued = false
	if game.logs.is_empty():
		return
	var next := 0
	for i in range(game.logs.size() - 1, -1, -1):
		if is_same(game.logs[i], _log_last_entry):
			next = i + 1
			break
	var evicted := _log_displayed - next
	if not _log_follow_latest and evicted > 0:
		# An older paragraph may wrap onto several lines; offset, not line count, preserves the view.
		_log_read_offset = maxf(0.0, _log_read_offset - log_label.get_paragraph_offset(evicted))
	if next == 0:
		log_label.clear()
	else:
		for i in evicted:
			log_label.remove_paragraph(0, false)
	var batch := PackedStringArray()
	for i in range(next, game.logs.size()):
		batch.append(_log_markup(game.logs[i]))
	log_label.append_text("".join(batch))
	_log_displayed = game.logs.size()
	_log_last_entry = game.logs.back()
	if not _log_follow_latest and not batch.is_empty():
		_log_unread = true
	_restore_log_scroll()

func _on_log(entry: Dictionary) -> void:
	if log_label == null:
		return
	if not _log_flush_queued:
		_log_flush_queued = true
		_flush_log.call_deferred()
	var cls: String = entry.get("cls", "")
	var ckey := String(entry.get("key", ""))
	var deploy := cls == "good" and String(entry.get("text", "")).begins_with("【招募】")
	_play_log_audio(cls, ckey, deploy)

func _receive_presentation(event: Dictionary) -> void:
	if event.get("kind") == "battle_log_audio":
		var cls: String = event["audio_class"]
		_play_log_audio(cls, event["operator_key"], cls == "good")
	else:
		performance.receive(event)

func _play_log_audio(cls: String, ckey: String, deploy: bool) -> void:
	if game.char_by_key.has(ckey):
		ckey = _definition_key(game.char_by_key[ckey])
	match cls:
		"attack": Sfx.play("attack")
		"good":
			# 招募登场：播该角色的部署语音
			if ckey != "" and deploy:
				Sfx.play_char_kind(ckey, "deploy")
		"draw": Sfx.play("draw")
		"round": Sfx.play("turn")
		"wheel": Sfx.play("skill")
		"win": Sfx.play("win")
		"lose": Sfx.play("lose")

func _on_combat_feedback(event: Dictionary) -> void:
	if event.kind != "hit":
		return
	if event.get("damage_voice", false):
		Sfx.play_char_kind(event.actor.get("skin", ""), "damage")
	if game.phase == "map":
		return
	var lethal := int(event.get("remaining", 1)) == 0
	var guard_broken := int(event.get("shield_absorbed", 0)) > 0
	_shake(5.0 if lethal else (3.6 if guard_broken else 1.8), 0.15 if lethal else (0.11 if guard_broken else 0.07))

func _currency_stat(wallet: HBoxContainer, path: String, caption: String, id: String, ink: Color) -> Label:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wallet.add_child(row)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(32, 32)
	icon.texture = App.avatar_texture(path)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(icon)
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 0)
	row.add_child(text)
	text.add_child(App.make_label(caption, 12, App.DIM))
	var amount := App.make_label("0", 18, ink)
	amount.name = id
	text.add_child(amount)
	return amount

func _refresh() -> void:
	performance.sync_context()
	if is_instance_valid(_longspring_map):
		_longspring_map.sync(game.longspring, _external_renderer, longspring_vote, game.difficulty)
		if map_backdrop != null:
			map_backdrop.visible = not _longspring_map.visible
		if game.phase == "map":
			if root_box.visible:
				_close_unit_details()
				close_task_detail()
				_close_relics()
				_close_map_info()
				_clear_banners()
			root_box.hide()
			_close_modal()
			return
		root_box.show()
	lmd_value.text = str(game.run_lmd)
	orundum_value.text = str(game.run_orundum)
	_refresh_top()
	_refresh_board()
	_refresh_actions()
	_refresh_hand()
	_refresh_piles()
	_refresh_inspector()
	_refresh_modal()
	if _external_renderer and task_detail_layer.visible:
		var r = game.room_of(task_detail_layer.get_meta("room_pos"))
		var prior: Dictionary = task_detail_layer.get_meta("task")
		var current: Array = r.tasks.filter(func(t): return t.id == prior.id) if r != null else []
		if current.is_empty() or modal_layer.visible:
			close_task_detail()
		elif prior != current[0]:
			_open_task_detail(r, current[0])
	if game.phase == "enemy" and not _external_renderer:
		_pump_enemy()

func _longspring_option(option: int, decision: int) -> void:
	if _external_renderer:
		_request_coop_action("longspring_vote", {"option": option, "decision": decision})
	elif decision == game.longspring.decision:
		game.resolve_longspring_option(option)

func _refresh_top() -> void:
	_clear(top_left)
	_clear(top_right)

	var mark := Control.new()
	mark.custom_minimum_size = Vector2(28, 28)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mark.resized.connect(mark.queue_redraw)
	mark.draw.connect(func():
		var cc := mark.size * 0.5
		var pts := PackedVector2Array([cc + Vector2(0, -12), cc + Vector2(12, 0), cc + Vector2(0, 12), cc + Vector2(-12, 0), cc + Vector2(0, -12)])
		mark.draw_polyline(pts, App.GOLD_DIM, 1.0, true)
		mark.draw_colored_polygon(PackedVector2Array([cc + Vector2(0, -6), cc + Vector2(6, 0), cc + Vector2(0, 6), cc + Vector2(-6, 0)]), App.GOLD)
	)
	top_left.add_child(mark)
	var heading := VBoxContainer.new()
	heading.add_theme_constant_override("separation", 0)
	top_left.add_child(heading)
	heading.add_child(App.head("无际纷争 · 拟合", 23, App.TEXT))
	if game.level_id == 0:
		heading.add_child(App.latin("TACTICAL SIMULATION  //  0471", 11, App.GOLD_DIM))
	else:
		var caption := "难度" if game.longspring.is_empty() else game.battlefield_name()
		var mode := App.make_label(caption + " · " + Game.DIFFICULTY_NAMES[game.difficulty], 11, App.GOLD_DIM)
		mode.name = "BattleDifficulty"
		heading.add_child(mode)

	# 已有藏品：随时可查本局持有的藏品与升级区
	var relic_btn := App.button("◆ 已有藏品 " + str(game.relics.size()), 13)
	relic_btn.tooltip_text = "查看本局藏品、激活状态与装备角色"
	relic_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	relic_btn.pressed.connect(_open_relics)
	top_right.add_child(relic_btn)

	# 核心 HP
	var hp_p := PanelContainer.new()
	hp_p.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	top_right.add_child(hp_p)
	var hp_v := VBoxContainer.new()
	hp_v.add_theme_constant_override("separation", 2)
	hp_p.add_child(hp_v)
	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 8)
	hp_v.add_child(hp_row)
	hp_row.add_child(App.make_label("核心 HP", 12, App.DIM))
	var bar := ProgressBar.new()
	bar.min_value = 0
	bar.max_value = game.core_max
	bar.value = game.core_hp
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(100, 10)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fill_colors := [Color("89373f"), App.ALERT, Color("e27371")] if game.core_hp <= 6 else [App.GOLD_DEEP, App.GOLD_DIM, App.GOLD_HOT]
	bar.add_theme_stylebox_override("fill", App.gradient_box(fill_colors))
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("0b111b")
	bar.add_theme_stylebox_override("background", bg)
	hp_row.add_child(bar)
	hp_row.add_child(App.make_label(str(game.core_hp), 18, App.BLUE_NUM))
	hp_row.add_child(App.make_label("/ " + str(game.core_max), 13, App.DIM2))

	top_right.add_child(_stat("前线", str(game.frontline_roles().filter(_belongs_to_viewer).size()) + "/" + str(game.frontline_limit())))
	top_right.add_child(_stat("轮次", str(game.round)))
	var progress_text := "%d/%d" % [game.dispatch_progress, Game.DISPATCH_PROGRESS_TARGET]
	var progress_rule := "打出调度牌且没有任何单位被调度时，获得 1 层。达到 %d 层清零并抽 1 张调度牌。可跨轮累积。" % Game.DISPATCH_PROGRESS_TARGET
	var progress := _detail_stat("调度进度", progress_text, App.CYAN, "当前进度：%s

%s" % [progress_text, progress_rule])
	progress.name = "DispatchProgress"
	top_right.add_child(progress)
	var phase_name := {"setup": "准备", "draw": "抽牌", "play": "出牌", "dispatch": "调度", "discard": "弃牌", "enemy": "敌方", "over": "结束"}.get(game.phase, game.phase)
	top_right.add_child(_stat("阶段", phase_name))
	var wheel_txt := "—"
	var wheel_col := App.DIM
	var tw: Array = game.LEVEL.get("timeWheel", [])
	if game.in_challenge:
		wheel_txt = ("已通关" if game.level_won else "终局战" if not game.game_over else "已结束") if game.LEVEL.get("continuousMap", false) else "挑战领域"
		wheel_col = Color("d0af62")
	elif game.LEVEL.get("continuousMap", false):
		for w in tw:
			var at := int(w["round"])
			if game.wheel_fired.has(at):
				continue
			wheel_txt = "T%d %s · 余%d轮" % [at, w["name"], maxi(0, at - game.round)]
			wheel_col = App.RED if at - game.round <= 2 else App.GOLD
			break
	elif not tw.is_empty():
		var wr := int(tw[0].get("round", 10))
		if game.round >= wr:
			wheel_txt = "T" + str(wr) + " 已过"
		else:
			wheel_txt = "T" + str(wr)
			wheel_col = App.RED if game.round >= wr - 2 else App.DIM
	var schedule := PackedStringArray()
	for w in tw:
		var at := int(w["round"])
		var when := "已触发" if game.wheel_fired.has(at) else "还剩 %d 轮" % maxi(0, at - game.round)
		schedule.append("T%d %s · %s\n%s" % [at, w["name"], when, w["desc"]])
	var wheel_detail := "本关无时间之轮" if schedule.is_empty() else "

".join(schedule)
	if game.longspring.is_empty():
		var wheel_stat := _detail_stat("时间之轮", wheel_txt, wheel_col, wheel_detail)
		wheel_stat.name = "TimeWheelDetails"
		top_right.add_child(wheel_stat)
	else:
		var description := "节点内每经过完整一轮消耗 1 格。时之砂耗尽后，完成当前节点即可进入枯泉闸。"
		if game.in_challenge:
			description = Game.Longspring.BOSS_RULE
		elif int(game.longspring.active) > 0:
			var node: Dictionary = game.longspring.nodes[game.longspring.active]
			description = Game.Longspring.TEMPLATES[node.template].goal + "\n\n" + description
			if _external_renderer:
				var goal_status := _longspring_goal_progress(node)
				top_right.add_child(_detail_stat("节点目标", goal_status, App.GOLD, description + "\n\n" + goal_status))
		description += "\n\n" + Game.Longspring.forecast(game.longspring, game.difficulty)
		var balance: int = game.longspring.balance
		var tier: Dictionary = Game.Longspring.PRESSURE[game.longspring.pressure_stage]
		var sand := _detail_stat("时之砂", "%d · %s" % [balance, tier.name], App.GOLD, description)
		sand.name = "LongspringSandDetails"
		top_right.add_child(sand)
	var pause_btn := App.button("暂停", 15)
	pause_btn.name = "PauseBattle"
	pause_btn.custom_minimum_size = Vector2(56, 40)
	pause_btn.pressed.connect(func(): App.main.open_pause())
	top_right.add_child(pause_btn)

func _longspring_goal_progress(node: Dictionary) -> String:
	var goals: Dictionary = node.get("goals", {})
	var complete := PackedStringArray()
	var waiting := PackedStringArray()
	for slot in game.coop_slots:
		if goals.get(slot, false):
			complete.append(str(slot))
		else:
			waiting.append(str(slot))
	if waiting.is_empty():
		return "全席达标 · 待结算"
	if complete.is_empty():
		return "等待席位 " + "、".join(waiting)
	return "达标 %s · 等待 %s" % ["、".join(complete), "、".join(waiting)]

func _detail_stat(title: String, value: String, color: Color, description: String) -> Button:
	var button := App.button(title + " ›
" + value, 12)
	button.add_theme_color_override("font_color", color)
	button.custom_minimum_size.y = 44.0
	button.tooltip_text = description
	button.pressed.connect(_open_map_info.bind(title, description))
	return button

func _open_map_info(title: String, description: String) -> void:
	hand_box.cancel_grab()
	_clear(map_info_layer)
	var panel := _info_overlay_panel(map_info_layer, _close_map_info)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)
	content.add_child(App.title(title, 24, App.TEXT))
	content.add_child(App.deco_rule())
	var scroll := App.scroll()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(minf(700.0, size.x * 0.82), minf(420.0, size.y * 0.56))
	content.add_child(scroll)
	var text := App.make_rich(App.num(description), 17)
	text.name = "MapInfoText"
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(text)
	var close := App.button("返回长泉镇" if game.phase == "map" else "返回战场", 16, true)
	close.custom_minimum_size.y = 46.0
	close.pressed.connect(_close_map_info)
	content.add_child(close)

func _close_map_info() -> void:
	map_info_layer.hide()

func _stat(k: String, v: String, col: Color = App.TEXT) -> Control:
	var v2 := VBoxContainer.new()
	v2.add_theme_constant_override("separation", 0)
	v2.custom_minimum_size = Vector2(64, 0)
	var kl := App.body_label(k, 12, App.SECONDARY_TEXT)
	kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v2.add_child(kl)
	var vl := App.body_label(v, 17, App.value_color(v, col))
	if v.is_valid_int() or v.contains("/"):
		vl.add_theme_font_override("font", App.NUMERIC_FONT)
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v2.add_child(vl)
	return v2

func _clear(node: Node) -> void:
	# 立刻脱离父节点（不再参与布局计算），延迟释放（避免在子节点自己的信号回调里把它 free 掉）
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()

func _uses_continuous_map() -> bool:
	return bool(game.LEVEL.get("continuousMap", false)) or (_external_renderer and game.coop_seats > 1)

func _belongs_to_viewer(c: Dictionary) -> bool:
	return _viewer_seat == 0 or int(c.get("seat", 0)) == _viewer_seat

func _definition_key(c: Dictionary) -> String:
	return String(c.get("def_key", c["def"]["key"]))

func _cell_for(pos: Dictionary) -> Vector2i:
	return Vector2i(int(pos["x"]), int(pos["y"]))

func _map_targets() -> Array:
	var p: Dictionary = game.pending if game.pending != null else {}
	match p.get("type", ""):
		"moveTarget", "yunjiCells", "yunjiStep", "enginePlace", "coopTeleport", "attackTarget", "attackMulti", "chenKick", "chenA5Attack", "remoteOccupy", "assistPick", "fangSupport":
			return p["targets"]
		"tacticEnemy": return game.enemies
		"chainPick": return p["enemies"]
		"shieldPick":
			return game.front_chars().filter(func(c): return _belongs_to_viewer(c) and c["key"] != p.get("exclude", ""))
		"occupyTarget": return [p["char"]["pos"]]
	return []

func _target_cells() -> Dictionary:
	var cells := {}
	for item in _map_targets():
		var pos = item.get("pos", item)
		if pos != null:
			cells[game.pos_name(pos)] = int(pos["y"])
	return cells

## 已选但尚未结算的格（云迹⑤两次选点之间）。Game 已把它们从 targets 里移除，
## 所以棋盘必须单独读一次 picked，否则选中只表现为「格子从可选集合里消失」。
func _selected_cells() -> Dictionary:
	var cells := {}
	var p: Dictionary = game.pending if game.pending != null else {}
	if String(p.get("type", "")) != "yunjiCells":
		return cells
	for pos in p.get("picked", []):
		if pos is Dictionary:
			cells[game.pos_name(pos)] = true
	return cells

func _build_map_roster_dock(parent: Container = null) -> void:
	var dock := HBoxContainer.new()
	_map_roster_dock = dock
	dock.add_theme_constant_override("separation", 8)
	var host := board if parent == null else parent
	host.add_child(dock)
	host.move_child(dock, 0)
	var dock_title := App.make_label("干员定位", 13, App.GOLD_DIM)
	dock_title.name = "LocatorTitle"
	dock_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dock.add_child(dock_title)
	map_roster = HBoxContainer.new()
	map_roster.add_theme_constant_override("separation", 5)
	var dock_scroll := App.scroll()
	dock_scroll.name = "LocatorScroll"
	dock_scroll.follow_focus = true
	dock_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dock_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dock_scroll.add_child(map_roster)
	dock.add_child(dock_scroll)
	if danmaku != null:
		dock_scroll.size_flags_stretch_ratio = 2.0
		danmaku_band = Control.new()
		danmaku_band.name = "BattleDanmakuBand"
		danmaku_band.custom_minimum_size = Vector2(160, 58)
		danmaku_band.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		danmaku_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dock.add_child(danmaku_band)

func _build_continuous_board() -> void:
	_build_map_roster_dock()
	var controls := HBoxContainer.new()
	controls.name = "MapControls"
	controls.tooltip_text = "拖动 · 双指缩放" if App.touch_ui() else "滚轮缩放 · 左键拖动"
	controls.add_theme_constant_override("separation", 4)
	controls.size_flags_horizontal = Control.SIZE_SHRINK_END
	_map_roster_dock.add_child(controls)
	var zoom_out := App.button("−", 16)
	zoom_out.name = "ZoomOut"
	zoom_out.custom_minimum_size = Vector2(38, 38)
	zoom_out.tooltip_text = "缩小地图"
	controls.add_child(zoom_out)
	map_zoom_label = App.make_label("100%", 12, App.GOLD)
	map_zoom_label.custom_minimum_size.x = 38
	map_zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls.add_child(map_zoom_label)
	var zoom_in := App.button("＋", 16)
	zoom_in.name = "ZoomIn"
	zoom_in.custom_minimum_size = Vector2(38, 38)
	zoom_in.tooltip_text = "放大地图"
	controls.add_child(zoom_in)
	map_target_btn = App.button("定位", 12)
	map_target_btn.name = "NextMapTarget"
	map_target_btn.tooltip_text = "循环定位所有可选目标，不代替选择"
	map_target_btn.pressed.connect(_focus_next_map_target)
	controls.add_child(map_target_btn)
	var fit := App.button("全图", 12, true)
	fit.name = "FitTacticalMap"
	controls.add_child(fit)
	var viewport_frame := PanelContainer.new()
	viewport_frame.add_theme_stylebox_override("panel", App.panel_style(0.24, App.LINE2, 3))
	viewport_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board.add_child(viewport_frame)
	map_view = TacticalMap.new()
	map_view.zoom_changed.connect(func(factor): map_zoom_label.text = "%d%%" % roundi(factor * 100.0))
	map_view.blocks_input = func():
		return _local_menu_open() or _presentation_modal_open()
	map_view.blocks_wheel_at = func(point: Vector2):
		return _compact_battle() and _log_surface.visible and _log_surface.get_global_rect().has_point(point)
	viewport_frame.add_child(map_view)
	fit.pressed.connect(map_view.fit_board)
	zoom_in.pressed.connect(func(): map_view.step_zoom(1))
	zoom_out.pressed.connect(func(): map_view.step_zoom(-1))

func _focus_next_map_target() -> void:
	var cells := _target_cells().keys()
	if cells.is_empty():
		return
	var parts: PackedStringArray = String(cells[_map_target_cursor % cells.size()]).split("-")
	_map_target_cursor += 1
	map_view.center_on(Vector2i(int(parts[1]), int(parts[0])))

## Focus the current map position without selecting a target or sending an intent.
func focus_character(key: String) -> void:
	var unit: Dictionary = game.char_by_key.get(key, {})
	if unit.is_empty() or not unit.get("on_field", false) or unit.get("pos") == null:
		return
	var cell := _cell_for(unit["pos"])
	if map_view != null:
		map_view.center_on(cell)
	elif _external_renderer:
		if is_instance_valid(_board_scroll) and unit_nodes.has("c:" + key):
			_board_scroll.ensure_control_visible(unit_nodes["c:" + key])
		_flash_locator_outline(_fx_rooms.get(cell))
		_flash_locator_outline(unit_nodes.get("c:" + key))
	else:
		return
	Sfx.play_char_kind(_definition_key(unit), "select")

func _flash_locator_outline(target: Control) -> void:
	if not is_instance_valid(target):
		return
	var prior := target.get_node_or_null("MapLocateOutline")
	if prior != null:
		target.remove_child(prior)
		prior.queue_free()
	var outline := ReferenceRect.new()
	outline.name = "MapLocateOutline"
	outline.editor_only = false
	outline.border_color = Feedback.FOCUS
	outline.border_width = 2.0
	outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outline.z_index = 1
	target.add_child(outline)
	outline.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fade := outline.create_tween()
	fade.tween_interval(0.5)
	fade.tween_property(outline, "modulate:a", 0.0, 0.4)
	fade.tween_callback(outline.queue_free)

## The snapshot supplies the acting teammate's on-field unit.
## Pass empty strings to clear the locator.
func set_coop_teammate(actor_key: String, seat_name: String) -> void:
	if not _external_renderer or (_teammate_actor_key == actor_key and _teammate_seat_name == seat_name):
		return
	_teammate_actor_key = actor_key
	_teammate_seat_name = seat_name
	_refresh_teammate_locator()

func _map_locator_button(id: String, c: Dictionary, title: String, emphasized: bool) -> Button:
	# Keep the same control during snapshots so horizontal drags and keyboard focus survive.
	var button := map_roster.get_node_or_null(NodePath(id)) as Button
	if button == null:
		button = App.TouchButton.new()
		button.in_map = true
		button.name = id
		button.custom_minimum_size = Vector2(64, 64)
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.add_theme_constant_override("icon_max_width", 56)
		button.pressed.connect(func(): focus_character(button.get_meta("unit_key")))
		map_roster.add_child(button)
	if button.get_meta("unit_key", "") != c.key:
		button.set_meta("unit_key", c.key)
		button.icon = App.avatar_texture(c.def.get("avatar", ""))
	if not button.has_meta("emphasized") or button.get_meta("emphasized") != emphasized:
		button.set_meta("emphasized", emphasized)
		var frame := StyleBoxFlat.new()
		frame.bg_color = App.PANEL
		frame.border_color = App.GOLD if emphasized else App.LINE2
		frame.set_border_width_all(3 if emphasized else 1)
		for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
			frame.set_content_margin(side, 4)
		button.add_theme_stylebox_override("normal", frame)
		var hover := frame.duplicate() as StyleBoxFlat
		hover.border_color = App.CYAN
		hover.set_border_width_all(3)
		button.add_theme_stylebox_override("hover", hover)
		button.add_theme_stylebox_override("pressed", hover)
	var seat := int(c.get("seat", 0))
	var identity := "%s · %s" % [title, game.pos_name(c.pos)]
	if seat > 0:
		identity = "席位 %d · %s" % [seat, identity]
	button.accessibility_name = "定位 " + identity
	button.tooltip_text = button.accessibility_name
	return button

func _refresh_teammate_locator() -> void:
	if not _external_renderer:
		return
	var c: Dictionary = game.char_by_key.get(_teammate_actor_key, {})
	var visible_actor: bool = not _teammate_seat_name.is_empty() and bool(c.get("on_field", false)) and c.get("pos") != null
	if visible_actor:
		if _map_roster_dock == null:
			_build_map_roster_dock()
		var title := "%s · %s" % [_teammate_seat_name, _field_unit_label(c)]
		_teammate_locator = _map_locator_button("LocateTeammate", c, title, true)
		map_roster.move_child(_teammate_locator, 0)
	elif is_instance_valid(_teammate_locator):
		map_roster.remove_child(_teammate_locator)
		_teammate_locator.queue_free()
		_teammate_locator = null
	if _map_roster_dock != null and not _uses_continuous_map():
		_map_roster_dock.visible = visible_actor or danmaku_band != null
		_map_roster_dock.get_node("LocatorTitle").visible = visible_actor
		map_roster.get_parent().visible = visible_actor

func _refresh_map_roster() -> void:
	var fronts := game.front_chars().filter(_belongs_to_viewer)
	var active_keys := {}
	var actor = game.pending.get("char") if game.pending != null else null
	for c in fronts:
		var key := String(c["key"])
		active_keys[key] = true
		_map_locator_button(("Locate_" + key).validate_node_name(), c, _field_unit_label(c), actor != null and actor["key"] == key)
	for button in map_roster.get_children():
		if button != _teammate_locator and not active_keys.has(button.get_meta("unit_key")):
			map_roster.remove_child(button)
			button.queue_free()
	_refresh_teammate_locator()

func _room_warning(r: Dictionary, warnings: Array) -> Dictionary:
	var pos := {"y": int(r["y"]), "x": int(r["x"])}
	for w in warnings:
		if w["cells"].has(pos):
			return w
	return {}

func _refresh_continuous_board() -> void:
	if map_view == null:
		_build_continuous_board()
	var links := game.map_links()
	var changed_domain := _map_board_number != game.presentation_board
	var board_changed := changed_domain or links != _map_link_snapshot or (not _external_renderer and not is_same(_map_rooms, game.rooms))
	map_view.clear_rooms()
	if board_changed:
		_map_rooms = game.rooms
		_map_board_number = game.presentation_board
		_map_link_snapshot = links
		map_view.configure(game.rooms, links, changed_domain)
	_refresh_map_roster()
	var targets := _target_cells()
	var picked := _selected_cells()
	var sig := str([targets.keys(), picked.keys()])
	if sig != _map_targets_signature:
		_map_targets_signature = sig
		_map_target_cursor = 0
	map_target_btn.visible = not targets.is_empty()
	map_target_btn.text = "定位目标 %d" % targets.size()
	var warnings := game.enemy_warnings()
	for r in game.rooms:
		var tile := _room_node(r, targets.has(game.pos_name(r)), _room_warning(r, warnings), picked.has(game.pos_name(r)))
		tile.name = "Room_%d_%d" % [r["y"], r["x"]]
		map_view.add_room(_cell_for(r), tile)
		_fx_rooms[_cell_for(r)] = tile
	if changed_domain and (not game.in_challenge or _viewer_seat > 0) and not game.landing_pos.is_empty():
		map_view.center_on(_cell_for(game.landing_pos))
	elif changed_domain:
		map_view.fit_board()
	else:
		map_view.layout_rooms()

func _refresh_board() -> void:
	unit_nodes.clear()
	if _uses_continuous_map():
		_fx_rooms.clear()
		_refresh_continuous_board()
		return
	var viewed_cell := Vector2i.ZERO
	var fraction := 0.0
	var scroll_before := _board_scroll.scroll_vertical
	if scroll_before > 0 and game.presentation_board == _map_board_number:
		var mid := _board_scroll.get_global_rect().get_center().y
		for cell: Vector2i in _fx_rooms:
			var old: Rect2 = _fx_rooms[cell].get_global_rect()
			if mid < old.end.y and mid >= old.position.y - board.get_theme_constant("separation"):
				viewed_cell = cell
				fraction = (mid - old.position.y) / old.size.y
				break
	_map_board_number = game.presentation_board
	_fx_rooms.clear()
	for child in board.get_children():
		if child != _map_roster_dock:
			board.remove_child(child)
			child.queue_free()
	_refresh_teammate_locator()
	# 训练室与切尔诺伯格保留原战场排布。
	var warnings := game.enemy_warnings()
	var picked := _selected_cells()
	var ys: Array = []
	for r in game.rooms:
		var y := int(r["y"])
		if not ys.has(y):
			ys.append(y)
	ys.sort()
	board.tooltip_text = "楼层通道 · 两端可跨层" if ys.size() > 1 else ""
	for y in ys:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		board.add_child(row)
		for r in game.rooms:
			if int(r["y"]) != int(y):
				continue
			var tile := _room_node(r, false, _room_warning(r, warnings), picked.has(game.pos_name(r)))
			tile.name = "Room_%d_%d" % [r["y"], r["x"]]
			row.add_child(tile)
			_fx_rooms[_cell_for(r)] = tile
	if _fx_rooms.has(viewed_cell) and not get_tree().process_frame.is_connected(_restore_board_scroll):
		get_tree().process_frame.connect(_restore_board_scroll.bind(viewed_cell, fraction, scroll_before, _map_board_number), CONNECT_ONE_SHOT)

func _restore_board_scroll(cell: Vector2i, fraction: float, scroll_before: int, board_number: int) -> void:
	if board_number != _map_board_number or _board_scroll.scroll_vertical != scroll_before:
		return
	var tile: Control = _fx_rooms.get(cell)
	if is_instance_valid(tile) and tile.is_inside_tree():
		var rect := tile.get_global_rect()
		_board_scroll.scroll_vertical += roundi(rect.position.y + rect.size.y * fraction - _board_scroll.get_global_rect().get_center().y)


# Resolve per-frame world coordinates; never retain a unit or room node in a presentation event.
func _fx_project(cell: Vector2i, ratio: Vector2) -> Variant:
	var room_node: Control = _fx_rooms.get(cell)
	if not is_instance_valid(room_node) or not room_node.is_visible_in_tree():
		return null
	return room_node.get_global_transform_with_canvas() * (room_node.size * ratio)

func _fx_offset(unit: Dictionary, cell: Vector2i, top_edge := false) -> Vector2:
	if unit.is_empty():
		return Vector2(0.50, 0.59)
	var enemy: bool = int(unit["uid"]) >= 0
	var room_node: Control = _fx_rooms.get(cell)
	var uid := ("e:" + str(unit["uid"])) if enemy else ("c:" + String(unit["key"]))
	var node: Control = unit_nodes.get(uid)
	if is_instance_valid(node) and node.is_visible_in_tree() and is_instance_valid(room_node) and room_node.is_ancestor_of(node) and room_node.size.x > 1.0 and room_node.size.y > 1.0:
		var center := node.get_global_transform_with_canvas() * (node.size * 0.5)
		var ratio := (room_node.get_global_transform_with_canvas().affine_inverse() * center) / room_node.size
		# Room panels are swapped synchronously; child positions aren't reliable until Containers sort.
		if node.size.x >= 16 and node.size.y >= 16 and ratio.x > 0.04 and ratio.x < 0.96 and ratio.y > 0.33 and ratio.y < 0.93:
			if top_edge:
				var top := node.get_global_transform_with_canvas() * Vector2(node.size.x * 0.5, 0.0)
				return (room_node.get_global_transform_with_canvas().affine_inverse() * top) / room_node.size
			return ratio
	return Vector2(0.69 if enemy else 0.30, 0.51 if top_edge else 0.72)

func _fx_viewport_rect() -> Rect2:
	var region: Control = map_view if is_instance_valid(map_view) else _board_scroll
	# Both overlays are children of BattleScreen, not of the zoomed or shaken board.
	var to_local := get_global_transform_with_canvas().affine_inverse() * region.get_global_transform_with_canvas()
	return to_local * Rect2(Vector2.ZERO, region.size)

## Developer preview always uses a synthetic snapshot: no card/target state is committed.
func _preview_presentation(spec: String) -> void:
	var parts := spec.split(":", false)
	if parts.is_empty():
		return
	var key := parts[0]
	var kind := parts[1] if parts.size() > 1 else "attack"
	var def: Dictionary = {}
	for d in GameData.DATA["CHARACTERS"] + GameData.DATA["ENEMIES"].values():
		if d["key"] == key:
			def = d
			break
	if def.is_empty() or not FxStyle.PROFILES.has(key):
		push_warning("未知演出预览单位：" + key)
		return
	var rooms: Array = game.rooms.filter(func(r): return not r.get("locked", false))
	if rooms.is_empty():
		return
	await get_tree().process_frame
	var a := _cell_for(rooms[0])
	var b := _cell_for(rooms[mini(1, rooms.size() - 1)])
	if map_view != null:
		map_view.center_on(b)
	if kind == "all":
		for slot in ["attack", "move", "occupy", "task_complete", "tactic", "command", "kill", "multi"]:
			_preview_frame(def, String(slot), a, b)
			await get_tree().create_timer(1.04, false).timeout
	else:
		_preview_frame(def, kind, a, b)

func _preview_frame(def: Dictionary, kind: String, a: Vector2i, b: Vector2i) -> void:
	var key: String = def["key"]
	var actor := {"key": key, "skin": key, "name": def["name"], "uid": -1, "facing": 1, "cell": a}
	var target := {"key": "slug", "skin": "slug", "name": "源石虫", "uid": -2, "facing": -1, "cell": b}
	var event := {"actor": actor, "target": target, "kind": "kill" if kind == "multi" else kind,
		"board": game.presentation_board, "cell": b, "from": a, "hits": 3, "cause": "damage", "cells": [a, b]}
	performance.receive(event)
	if kind == "multi":
		for count in range(2):
			var next := event.duplicate(true)
			next["target"]["uid"] -= count + 1
			performance.receive(next)

## 双箭头是地图通道记号（同时配文字图例，不单靠颜色传达）。
func _floor_marker(ink: Color) -> Control:
	var icon := Control.new()
	icon.custom_minimum_size = Vector2(19, 20)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.resized.connect(icon.queue_redraw)
	icon.draw.connect(func():
		var c := (icon.size * 0.5).floor() + Vector2(0.5, 0.5)
		icon.draw_rect(Rect2(c - Vector2(8, 9), Vector2(16, 18)), Color(ink, 0.35), false)
		icon.draw_line(c + Vector2(0, -5), c + Vector2(0, 5), ink, 1.0)
		for d in [-1, 1]:
			var tip := c + Vector2(0, 6 * d)
			icon.draw_polyline(PackedVector2Array([tip + Vector2(-3, -3 * d), tip, tip + Vector2(3, -3 * d)]), ink, 1.0, true)
	)
	return icon

func _bind_board_click(control: Control, action: Callable) -> void:
	var tactical := _uses_continuous_map()
	if tactical:
		control.set_meta("map_hit", true)
		if action.is_valid():
			control.set_meta("map_action", action)
		control.gui_input.connect(func(ev):
			if map_view.begin_board_input(control, ev, action):
				control.accept_event())
	elif action.is_valid():
		# 静态棋盘也不应该在手指按下准备滑过时就选中单位或任务。
		App.bind_tap(control, action, false)

func _room_node(r: Dictionary, has_target: bool = false, warning: Dictionary = {}, selected: bool = false) -> Control:
	var tactical := _uses_continuous_map()
	var locked: bool = r.get("locked", false)
	var stairs := game.has_floor_passage(r)
	var recruit: bool = r.get("recruit", false)
	var move_ok := false
	var pick_type: String = game.pending.get("type", "") if game.pending != null else ""
	if pick_type in ["moveTarget", "yunjiCells", "yunjiStep", "enginePlace", "coopTeleport"]:
		move_ok = game.pending["targets"].has({"y": int(r["y"]), "x": int(r["x"])})

	var top := Color("242e38")
	var bottom := Color("11171f")
	var border := App.LINE2
	var accent := Color.TRANSPARENT
	if locked:
		top = Color("1b2028")
		bottom = Color("0d1117")
		border = App.LINE
	elif stairs or recruit:
		top = Color("33362e")
		border = Color(App.GOLD_DEEP, 0.67)
		accent = Color(App.GOLD_DIM, 0.66)
	if has_target and not move_ok:
		border = App.CYAN
	if not warning.is_empty():
		top = Color("482932")
		bottom = Color("211720")
		border = App.RED
		accent = App.RED
	if move_ok:
		top = Color("284840")
		bottom = Color("102520")
		border = App.CYAN
		accent = App.CYAN
	# 云迹⑤已选：警示红同色系，并加粗边框与角标，不只靠颜色区分。
	if selected:
		top = Color("4a2028")
		bottom = Color("22141a")
		border = App.RED
		accent = App.RED
	if map_backdrop != null and warning.is_empty() and not move_ok:
		top.a = 0.86 if tactical else 0.52
		bottom.a = 0.77 if tactical else 0.43
	var p := App.vgrad_panel(top, bottom, border, 10, 24, accent)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.emboss = 0.04
	p.marks_ruler = false
	p.marks_reg = not tactical
	if stairs:
		p.tooltip_text = "楼层通道：可移行到相邻楼层的同列房间"
	if selected:
		p.line_w = 3.0
		p.tooltip_text = "已选为云迹⑤的攻击中心，凑满两格后结算"
	if move_ok:
		p.line_w = 2.0
		p.hot = Color("8bf3df")
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var y := int(r["y"])
		var x := int(r["x"])
		_bind_board_click(p, func():
			if pick_type in ["yunjiCells", "yunjiStep"]:
				_dispatch_game_action("choose_yunji_cell", {"y": y, "x": x}, game.choose_yunji_cell.bind(y, x))
			elif pick_type == "coopTeleport":
				_request_coop_action("choose_coop_teleport", {"y": y, "x": x})
			elif pick_type == "enginePlace":
				_choose_engine_cell(y, x)
			else:
				_dispatch_game_action("choose_move_target", {"y": y, "x": x}, game.choose_move_target.bind(y, x)))

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5 if tactical else 8)
	p.add_child(v)

	# 房间头
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	v.add_child(head)
	var no := App.index_label(_map_room_label(r), "", 14, App.GOLD if stairs or recruit or move_ok else App.DIM)
	head.add_child(no)
	var dest_name: String = {"enginePlace":"引擎落点", "coopTeleport":"传送落点"}.get(pick_type, "移行目标")
	var rname := App.head(dest_name if move_ok else ("领域" if r.get("challenge", false) else String(r["name"])), 15, App.TEXT if not locked else App.DIM)
	rname.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rname.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(rname)
	if not warning.is_empty():
		if warning.get("air", false):
			v.add_child(_hazard_tag("空袭落点", "全员 %d × %d" % [warning.base,warning.hits], 14))
		else:
			v.add_child(_hazard_tag("清场预警", "基础 %d / 至多 %d 区" % [warning["base"], warning["maxTargets"]] + _aftermath_hint(warning), 14))
	if selected:
		# 已选格除了红，还给出形状与文字双通道，色觉障碍也能分辨。
		var picked_tag := App.vgrad_panel(Color("4a2028"), Color("22141a"), App.RED, 4, 0)
		picked_tag.emboss = 0.0
		picked_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var picked_text := App.body_label("■ 云迹⑤ 已选攻击中心", 14, Color("f0aab6"))
		picked_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		picked_tag.add_child(picked_text)
		_ignore_children(picked_tag)
		v.add_child(picked_tag)
	if stairs:
		head.add_child(_floor_marker(App.CYAN if move_ok else App.GOLD))

	# 任务格（放大）
	var overview_targets: Array[Control] = []
	var task_panels: Array[Control] = []
	var task_detail_buttons: Array[Control] = []
	for t in r.get("tasks", []):
		var tp := PanelContainer.new()
		var done: bool = t["done"]
		var tcol := App.LINE2
		if done:
			tcol = App.GREEN
		elif t.get("frozen", false):
			tcol = App.DIM2
		elif t.get("guardLocked", false):
			tcol = App.RED
		elif int(t["progress"]) > 0:
			tcol = App.GOLD_DIM
		tp.add_theme_stylebox_override("panel", App.panel_style(0.55, tcol, 6))
		tp.custom_minimum_size = Vector2(0, 60)
		tp.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		v.add_child(tp)
		task_panels.append(tp)
		tp.mouse_filter = Control.MOUSE_FILTER_STOP
		tp.tooltip_text = "点击详情查看需求与奖励" if App.touch_ui() else "右击查看详情"
		if tactical:
			tp.set_meta("map_hit", true)
		var task_pos := {"y": int(r["y"]), "x": int(r["x"])}
		var can_occupy := game.can_choose_occupy(task_pos, String(t["id"]))
		if can_occupy:
			var tsb := App.panel_style(0.75, App.GOLD, 6)
			tsb.set_border_width_all(2)
			tp.add_theme_stylebox_override("panel", tsb)
		tp.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tp.gui_input.connect(func(ev):
			if not ev is InputEventMouseButton or not ev.pressed:
				return
			if ev.button_index == MOUSE_BUTTON_RIGHT:
				tp.accept_event()
				_open_task_detail(r, t)
		)
		if can_occupy:
			var task_id := String(t["id"])
			_bind_board_click(tp, func():
				if game.pending != null and game.pending["type"] == "remoteOccupy":
					_dispatch_game_action("choose_remote_occupy", {"y": task_pos["y"], "x": task_pos["x"], "task_id": task_id},
						game.choose_remote_occupy.bind(task_pos, task_id))
				else:
					_dispatch_game_action("choose_occupy_task", {"task_id": task_id}, game.choose_occupy_task.bind(task_id))
			)
			if tactical:
				tp.set_meta("map_caption", t["name"])
				overview_targets.append(tp)
		elif tactical and not move_ok:
			_bind_board_click(tp, Callable())

		var tv := VBoxContainer.new()
		tv.add_theme_constant_override("separation", 5)
		tp.add_child(tv)
		var tr := BoxContainer.new()
		tr.add_theme_constant_override("separation", 4)
		tv.add_child(tr)
		var task_name := App.make_label(("✓ " if done else "") + String(t["name"]), 15 if tactical else 17, App.GREEN if done else App.TEXT)
		task_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		task_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tr.add_child(task_name)
		var progress_actions := HBoxContainer.new()
		progress_actions.add_theme_constant_override("separation", 4)
		tr.add_child(progress_actions)
		var progress := App.make_label("%d / %d" % [t.progress, t.need], 16 if tactical else 18, App.BLUE_NUM)
		var infinite := bool(t.get("infinite", false))
		if infinite:
			var cycle := HFlowContainer.new()
			cycle.add_theme_constant_override("h_separation", 10)
			tv.add_child(cycle)
			cycle.add_child(App.make_label("可重复 · 第 %d 次" % (int(t.completed) + 1), 16, App.TEXT))
			cycle.add_child(progress)
		else:
			progress_actions.add_child(progress)
		var detail_btn := App.button("详情", 13, false, tactical)
		detail_btn.name = "TaskDetails"
		detail_btn.custom_minimum_size = Vector2(44, 30)
		detail_btn.tooltip_text = "查看任务需求与奖励"
		progress_actions.add_child(detail_btn)
		var arrange := func():
			var name_space := tr.size.x - progress_actions.get_combined_minimum_size().x - tr.get_theme_constant("separation")
			tr.vertical = name_space < task_name.get_theme_font_size("font_size") * mini(6, task_name.text.length())
		tr.resized.connect(arrange)
		progress_actions.minimum_size_changed.connect(arrange)
		task_detail_buttons.append(detail_btn)
		if tactical:
			_bind_board_click(detail_btn, func(): _open_task_detail(r, t))
		else:
			detail_btn.pressed.connect(func(): _open_task_detail(r, t))
		if tactical:
			var status := PackedStringArray()
			if t.get("frozen", false): status.append("已冻结")
			elif t.get("guardLocked", false): status.append("守卫未击败")
			if not infinite:
				var limit := int(t.get("limit", 1))
				status.append("剩 %d / %d 次" % [limit - int(t["completed"]), limit])
			if not status.is_empty():
				var status_label := App.make_label(" · ".join(status), 12, App.DIM if not done else App.GREEN)
				status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				tv.add_child(status_label)
		# 进度条
		var pb := ProgressBar.new()
		pb.min_value = 0
		pb.max_value = maxi(1, int(t["need"]))
		pb.value = int(t["progress"])
		pb.show_percentage = false
		pb.custom_minimum_size = Vector2(0, 8)
		var fg := StyleBoxFlat.new()
		fg.bg_color = App.GREEN if done else App.GOLD
		fg.set_corner_radius_all(4)
		var bg2 := StyleBoxFlat.new()
		bg2.bg_color = Color(1, 1, 1, 0.07)
		bg2.set_corner_radius_all(4)
		pb.add_theme_stylebox_override("fill", fg)
		pb.add_theme_stylebox_override("background", bg2)
		tv.add_child(pb)
		_ignore_children(tp)

	if locked:
		var lockl := App.make_label("封锁", 13, App.DIM2)
		lockl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(lockl)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(spacer)

	var cell := _cell_for(r)
	var allies := game.chars.filter(func(c): return c.on_field and c.get("pos") != null and _cell_for(c["pos"]) == cell)
	var enemies := game.enemies.filter(func(e): return e.get("pos") != null and _cell_for(e["pos"]) == cell)
	var crowded := tactical and allies.size() + enemies.size() > 3
	var units := HFlowContainer.new()
	units.alignment = FlowContainer.ALIGNMENT_CENTER
	units.add_theme_constant_override("h_separation", 5)
	units.add_theme_constant_override("v_separation", 4)
	v.add_child(units)
	for c in allies:
		units.add_child(_char_node(c, crowded))
	for e in enemies:
		units.add_child(_enemy_node(e, crowded))
	if tactical:
		if has_target and not move_ok and (not _external_renderer or _coop_may_play):
			for unit in _map_targets():
				if not unit.has("def") or unit.get("pos") == null or _cell_for(unit.pos) != cell:
					continue
				var enemy: bool = unit.has("uid")
				var id := "e:" + str(unit.uid) if enemy else "c:" + String(unit.key)
				var node: Control = unit_nodes[id]
				var caption: String = unit.def.name
				if enemy:
					caption += " #%d" % unit.uid
				if pick_type == "attackMulti" and game.pending.picked.has(unit.uid):
					caption = "✓ " + caption
				node.set_meta("map_caption", caption)
				overview_targets.append(node)
		var summary := _room_summary(r, allies, enemies, has_target or move_ok, warning, selected)
		for target in overview_targets:
			var choice := _map_short(target.get_meta("map_caption"), 36, App.CYAN)
			choice.name = "Overview_" + str(target.get_instance_id())
			choice.mouse_filter = Control.MOUSE_FILTER_STOP
			choice.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			_bind_board_click(choice, target.get_meta("map_action"))
			summary.add_child(choice)
		p.add_child(summary)
		p.set_meta("detail", v)
		p.set_meta("summary", summary)
		if not move_ok:
			p.mouse_filter = Control.MOUSE_FILTER_STOP
			_bind_board_click(p, func():
				if not summary.visible:
					return
				if overview_targets.size() == 1 and (not _external_renderer or _coop_may_play):
					overview_targets[0].get_meta("map_action").call()
				elif overview_targets.size() > 1:
					_open_overview_choices(r, overview_targets)
				else:
					var lines := PackedStringArray()
					for ally in allies:
						lines.append("干员 · " + _field_unit_label(ally))
					for enemy in enemies:
						lines.append("敌人 · %s　HP %d/%d" % [enemy.def.name, enemy.hp, enemy.maxHp])
					for task in r.tasks:
						lines.append("任务 · %s　%d/%d" % [task.name, task.progress, task.need])
					_open_map_info("%s　%s" % [_map_room_label(r), r.name], "\n".join(lines) if not lines.is_empty() else "当前没有单位或任务。"))
			p.gui_input.connect(func(ev):
				if summary.visible and ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT and not r["tasks"].is_empty():
					p.accept_event()
					_open_task_detail(r, r["tasks"][0]))

	if move_ok:
		_ignore_children(p)
		for task in task_panels:
			task.mouse_filter = Control.MOUSE_FILTER_PASS
	for detail_btn in task_detail_buttons:
		detail_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

func _open_overview_choices(room: Dictionary, targets: Array[Control]) -> void:
	_clear(map_info_layer)
	var panel := _info_overlay_panel(map_info_layer, _close_map_info)
	var box := VBoxContainer.new()
	panel.add_child(box)
	box.add_child(App.head("%s · 选择目标" % _map_room_label(room), 20, App.GOLD))
	var scroll := App.scroll()
	scroll.custom_minimum_size = Vector2(minf(520, size.x * 0.8), minf(330, size.y * 0.45))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for target in targets:
		var button := App.button(target.get_meta("map_caption"), 16)
		list.add_child(button)
		var action: Callable = target.get_meta("map_action")
		button.pressed.connect(func():
			_close_map_info()
			if is_instance_valid(target) and target.is_inside_tree():
				action.call())
	var close := App.button("返回地图", 15)
	close.pressed.connect(_close_map_info)
	box.add_child(close)
	# A new snapshot may replace targets or hand over control while this chooser is open.
	game.changed.connect(_close_map_info, CONNECT_ONE_SHOT)
	map_info_layer.visibility_changed.connect(func():
		if game.changed.is_connected(_close_map_info):
			game.changed.disconnect(_close_map_info), CONNECT_ONE_SHOT)

func _hazard_tag(title: String, detail: String, font_size: int) -> Control:
	var panel := App.vgrad_panel(App.WARN_PLATE, Color("26151e"), Color("dfaa7f"), 4, 0)
	panel.emboss = 0.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	panel.add_child(col)
	var head := App.body_label("▲ !  " + title, font_size, App.WARN_INK)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(head)
	if not detail.is_empty():
		var caption := App.body_label(detail, 12, App.WARN_INK)
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(caption)
	_ignore_children(panel)
	return panel

func _map_room_label(r: Dictionary) -> String:
	if _viewer_seat > 0 and r.has("region"):
		return "%s · %s" % [String.chr(65 + int(r.region)), game.pos_name(r)]
	return game.pos_name(r)

func _room_summary(r: Dictionary, allies: Array, enemies: Array, has_target: bool, warning: Dictionary, selected: bool = false) -> Control:
	var summary := VBoxContainer.new()
	summary.alignment = BoxContainer.ALIGNMENT_CENTER
	summary.add_theme_constant_override("separation", 2)
	summary.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var number := App.title(_map_room_label(r), 48 if _viewer_seat > 0 else 63, App.RED if selected else (Color("d3fff4") if has_target else App.TEXT))
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	summary.add_child(number)
	var units := PackedStringArray()
	if not allies.is_empty(): units.append("友%d" % allies.size())
	if not enemies.is_empty():
		var alerted := enemies.any(func(e): return e.get("alerted", true))
		units.append(("!敌%d" if alerted else "◇敌%d") % enemies.size())
	var jobs := 0
	var frozen := false
	for t in r["tasks"]:
		if t.get("frozen", false):
			frozen = true
		else:
			jobs += maxi(0, int(t.get("limit", 1)) - int(t.get("completed", 0)))
	if not units.is_empty():
		summary.add_child(_map_short("　".join(units), 39, App.TEXT))
	if not warning.is_empty():
		summary.add_child(_hazard_tag("清场", "", 36))
	if selected:
		summary.add_child(_map_short("■ 已选", 37, App.RED))
	elif has_target:
		summary.add_child(_map_short("◆ 目标", 37, Color("d3fff4")))
	elif jobs > 0 or frozen:
		summary.add_child(_map_short("任%d" % jobs if jobs > 0 else "冻结", 37, App.GOLD_HOT))
	elif units.is_empty():
		summary.add_child(_map_short(String(r["name"]), 28, App.SECONDARY_TEXT))
	_ignore_children(summary)
	return summary

func _map_short(text: String, font_size: int, ink: Color) -> Label:
	var label := App.title(text, font_size, ink)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return label

## 让容器本身接收点击：子孙一律不拦截鼠标事件
func _ignore_children(n: Node) -> void:
	for ch in n.get_children():
		if ch is Control:
			(ch as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ignore_children(ch)

func _field_unit_label(c: Dictionary, short: bool = false) -> String:
	if game.is_floating_engine(c):
		return ("引擎" if short else "浮游引擎") + " #%d" % c["serial"]
	if not game.is_camera(c):
		return c["def"]["name"]
	var parts := String(c["key"]).split("_")
	var index := 1 if parts.size() == 1 else int(parts[1])
	return ("小车" if short else "摄影小车") + " %d" % index

func _choose_engine_cell(y: int, x: int) -> bool:
	if _external_renderer and (game.modal != null or not game.pending["targets"].has({"y": y, "x": x})):
		return false
	return _request_coop_action("choose_engine_cell", {"y": y, "x": x}) or game.choose_engine_cell(y, x)

func _char_node(c: Dictionary, crowded: bool = false) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	var compact := _uses_continuous_map()
	var portrait := 35 if crowded else (54 if compact else 76)
	var width := 54 if crowded else (78 if compact else 84)
	v.custom_minimum_size = Vector2(width, 0)
	var accent: Color = Color("6adccc") if game.is_floating_engine(c) else App.SUIT_COLOR.get(c["def"]["suit"], App.DIM)
	var holder := UnitFrame.new()
	var frame := _unit_frame(accent)
	if _viewer_seat > 0 and _belongs_to_viewer(c):
		frame.border_color = Color("409aff")
		frame.set_border_width_all(4)
	holder.add_theme_stylebox_override("panel", frame)
	holder.custom_minimum_size = Vector2(portrait, portrait)
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	holder.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.set_facing(int(c.get("facing", 1)))
	_bind_board_click(holder, func():
		var pt: String = String(game.pending.get("type", "")) if game.pending != null else ""
		if pt in ["yunjiCells", "yunjiStep"] and game.pending.targets.has(c.pos):
			_dispatch_game_action("choose_yunji_cell", {"y": c.pos.y, "x": c.pos.x}, game.choose_yunji_cell.bind(c.pos.y, c.pos.x))
			return
		if pt == "enginePlace" and _choose_engine_cell(int(c["pos"]["y"]), int(c["pos"]["x"])):
			return
		var key := String(c["key"])
		if pt == "shieldPick" and _belongs_to_viewer(c) and key != game.pending.get("exclude", ""):
			_dispatch_game_action("choose_shield_char", {"char_key": key}, game.choose_shield_char.bind(key))
			return
		if pt == "assistPick" and game.pending["targets"].has(c):
			_dispatch_game_action("choose_assist_target", {"char_key": key}, game.choose_assist_target.bind(key))
			return
		if pt == "fangSupport" and game.pending["targets"].has(c):
			_dispatch_game_action("choose_fang_support", {"char_key": key}, game.choose_fang_support.bind(key))
			return
		Sfx.play_char_kind(_definition_key(c), "select")
		_open_unit_details("char", c)
	)
	v.add_child(holder)
	unit_nodes["c:" + String(c["key"])] = holder
	var pic := TextureRect.new()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var tex: Texture2D = App.avatar_texture(c["def"].get("avatar", ""))
	if tex != null:
		pic.texture = tex
	holder.add_child(pic)

	var engine := game.is_floating_engine(c)
	var caption := "引擎 #%d" % c["serial"] if engine else _field_unit_label(c, true)
	var name := App.make_label(caption, 14, App.TEXT)
	App.use_head(name, 14)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(name)
	var info := RichTextLabel.new()
	info.bbcode_enabled = true
	info.fit_content = true
	info.scroll_active = false
	info.custom_minimum_size = Vector2(width, 0)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	App.set_font_role(info, App.FONT_DETAIL)
	var bits: Array = []
	if engine:
		bits.append("[color=#6adccc]受损 %d/3[/color]" % c["engine_age"])
	else:
		bits.append("[color=#ebc874]攻 " + str(game.atk_of(c)) + "[/color]")
		bits.append("[color=#aeb6c0]距 " + str(int(c["stats"]["range"])) + "[/color]")
	if int(c["shield"]) > 0:
		bits.append("[color=#6fbf8f]盾 " + str(int(c["shield"])) + "[/color]")
	if game.str_of(c) != 0:
		bits.append("[color=#bd2d48]力 " + str(game.str_of(c)) + "[/color]")
	info.text = " ".join(bits)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if crowded:
		info.hide()
	v.add_child(info)
	return v

func _unit_frame(accent: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.082, 0.098, 0.122, 1)
	sb.border_color = accent
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(2)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 2)
	return sb

func _enemy_node(e: Dictionary, crowded: bool = false) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	var compact := _uses_continuous_map()
	var portrait := 35 if crowded else (54 if compact else 76)
	var width := 54 if crowded else (78 if compact else 84)
	v.custom_minimum_size = Vector2(width, 0)
	var holder := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.125, 0.082, 0.09, 1)
	sb.border_color = App.RED
	sb.set_border_width_all(2)
	if _uses_continuous_map() and _map_targets().has(e):
		sb.border_color = App.CYAN
		holder.tooltip_text = "可选目标"
	if game.pending != null and game.pending["type"] == "attackMulti" and game.pending["targets"].has(e):
		var picked: bool = game.pending["picked"].has(int(e["uid"]))
		sb.border_color = App.GOLD if picked else App.CYAN
		sb.set_border_width_all(4 if picked else 2)
		holder.tooltip_text = "已选中 · 再次点击取消" if picked else "点击选择此攻击目标"
	sb.set_corner_radius_all(2)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 2)
	holder.add_theme_stylebox_override("panel", sb)
	holder.custom_minimum_size = Vector2(portrait, portrait)
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	holder.mouse_filter = Control.MOUSE_FILTER_STOP
	_bind_board_click(holder, func():
		var pt: String = String(game.pending.get("type", "")) if game.pending != null else ""
		if pt in ["yunjiCells", "yunjiStep"] and game.pending.targets.has(e.pos):
			_dispatch_game_action("choose_yunji_cell", {"y": e.pos.y, "x": e.pos.x}, game.choose_yunji_cell.bind(e.pos.y, e.pos.x))
			return
		if pt == "enginePlace" and _choose_engine_cell(int(e["pos"]["y"]), int(e["pos"]["x"])):
			return
		var uid := int(e["uid"])
		var args := {"enemy_uid": uid}
		if pt in ["attackTarget", "attackMulti"] and game.pending["targets"].has(e):
			_dispatch_game_action("choose_attack_target", args, game.choose_attack_target.bind(uid))
			return
		if pt == "tacticEnemy":
			_dispatch_game_action("choose_tactic_enemy", args, game.choose_tactic_enemy.bind(uid))
			return
		if pt == "chainPick":
			_dispatch_game_action("choose_chain_enemy", args, game.choose_chain_enemy.bind(uid))
			return
		if pt == "chenKick":
			_dispatch_game_action("choose_chen_kick", args, game.choose_chen_kick.bind(uid))
			return
		if pt == "chenA5Attack":
			_dispatch_game_action("choose_chen_a5_attack", args, game.choose_chen_a5_attack.bind(uid))
			return
		_open_unit_details("enemy", e)
	)
	v.add_child(holder)
	unit_nodes["e:" + str(e["uid"])] = holder
	var pic := TextureRect.new()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var path := "res://Assets/Enemies/" + String(e["key"]) + ".png"
	if ResourceLoader.exists(path):
		pic.texture = load(path)
	holder.add_child(pic)
	# 【弧光单元】：技能图标 + 当前伤害，贴在棋子右上角（每次 _refresh 重建都会重新读取 bonus）
	var arc = e.get("arc", null)
	if arc != null:
		var badge := ArcBadge.new()
		badge.bonus = int(arc.get("bonus", 0))
		holder.add_child(badge)

	var title := "灰闸" if compact and e["key"] == "longmen_boss" else String(e["def"]["name"])
	if String(e.get("spawnTag","")).ends_with("node_target"):
		title = "目标 · " + title
	var caption_bg := StyleBoxFlat.new()
	caption_bg.bg_color = Color("141a22")
	caption_bg.set_corner_radius_all(2)
	var nm := App.make_label(title, 12, Color("ffb8b7") if e.get("alerted", true) else Color("d0d5dc"))
	nm.add_theme_stylebox_override("normal", caption_bg)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if compact:
		holder.tooltip_text = holder.tooltip_text + ("\n" if not holder.tooltip_text.is_empty() else "") + String(e["def"]["name"])
	v.add_child(nm)
	var hp := ProgressBar.new()
	hp.min_value = 0
	hp.max_value = int(e["maxHp"])
	hp.value = int(e["hp"])
	hp.show_percentage = false
	hp.custom_minimum_size = Vector2(portrait, 7)
	var fg := StyleBoxFlat.new()
	fg.bg_color = App.RED
	fg.set_corner_radius_all(2)
	var bgs := StyleBoxFlat.new()
	bgs.bg_color = Color(0, 0, 0, 0.5)
	bgs.set_corner_radius_all(2)
	hp.add_theme_stylebox_override("fill", fg)
	hp.add_theme_stylebox_override("background", bgs)
	v.add_child(hp)
	var info := RichTextLabel.new()
	info.bbcode_enabled = true
	info.fit_content = true
	info.scroll_active = false
	info.custom_minimum_size = Vector2(width, 0)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	App.set_font_role(info, App.FONT_DETAIL)
	info.add_theme_stylebox_override("normal", caption_bg)
	var bits: Array = ["[color=#ffc6bd]攻 " + str(game.enemy_attack_value(e)) + "[/color]"]
	if int(e["shield"]) > 0:
		bits.append("[color=#6fbf8f]盾 " + str(int(e["shield"])) + "[/color]")
	info.text = "  ".join(bits)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(info)
	if game.LEVEL.get("dormantStart", false):
		var status := App.make_label("! 警戒" if e.get("alerted", true) else "◇ 未警戒", 12, App.RED if e.get("alerted", true) else App.DIM)
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(status)
	return v

# ---------------------------------------------------------------- 行动条

func _refresh_actions() -> void:
	_clear(action_notes)
	_clear(action_bar)
	_populate_actions()
	action_notes.visible = action_notes.get_child_count() > 0
	action_scroll.visible = not action_notes.visible or action_bar.get_child_count() > 0

func _populate_actions() -> void:
	var p = game.pending
	if game.phase == "over":
		return
	var warnings := game.enemy_warnings()
	if not warnings.is_empty():
		var w: Dictionary = warnings[0]
		var caption := "下个敌方回合清场 · 基础 %d · 至多 %d 个房间" % [w.base,w.maxTargets] + _aftermath_hint(w)
		if w.get("air", false):
			caption = "下次空袭 · %s · 格内全员 %d × %d" % [game.pos_name(w.cells[0]),w.base,w.hits]
		var warn := _hazard_tag(caption, "", 14)
		warn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var warning_row := action_notes if p != null else action_bar
		warning_row.add_child(warn)
		if p == null and game.phase == "play" and (not _external_renderer or _coop_may_play):
			action_bar.add_child(_hint_text("可移出标记房间躲避"))
			if _has_legal_play() or game.hand.is_empty():
				return
	if game.phase == "enemy":
		action_bar.add_child(_hint_text("敌方回合…"))
		return
	if _external_renderer and not _coop_may_play:
		return
	if game.phase == "discard":
		action_bar.add_child(_hint_text("弃牌阶段：点击手牌弃置，直至剩 %d 张" % Game.HAND_LIMIT))
		return
	if p == null:
		if game.phase == "play":
			var stuck := _can_stuck_pass()
			if stuck:
				var ending := "本席出牌" if _external_renderer else "出牌阶段"
				action_bar.add_child(_hint_text("首张为 %s，弃置后结束%s" % [Game.card_text(game.hand[0]), ending]))
			elif _normal_play_enabled() and game.modal == null and game.pending_upgrades.is_empty() and not game.hand.is_empty():
				if game.hand.any(func(card): return _can_play_card(card)):
					action_bar.add_child(_hint_text("点击调度区里高亮的牌来打出 —— 点数或花色需与弃牌堆顶相同；点击单位头像，打开详情后可发动统领"))
				elif _has_legal_play():
					action_bar.add_child(_hint_text("可点芬的头像发动统领，选择一张手牌当作 ♣ 打出"))
			# 关卡 0 的挑战领域里没有任何任务：给一个主动返回主地图的出口，否则进去就出不来
			if (not _external_renderer or _normal_play_enabled()) and game.in_challenge and bool(game.LEVEL.get("allowLeaveChallenge", false)):
				var lb := App.button("离开挑战领域", 15, true)
				lb.pressed.connect(func(): _dispatch_game_action("leave_challenge_domain", {"why": "主动返回"}, game.leave_challenge_domain.bind("主动返回")))
				action_bar.add_child(lb)
			if stuck:
				var pb := App.button("弃首张并结束本席出牌" if _external_renderer else "弃首张并结束出牌", 15)
				pb.name = "StuckPass"
				pb.pressed.connect(_on_stuck_pass_pressed)
				action_bar.add_child(pb)
		return

	var c = p.get("char", null)
	var type: String = p.get("type", "")
	if type == "action":
		var title := App.make_label(String(p.get("assist_title", "调度")) + "：" + _field_unit_label(c), 16, App.GOLD)
		action_notes.add_child(title)
		for a in game.available_actions(c):
			var b := App.button(a["name"], 15, a["key"] == "tactic")
			b.disabled = not a["ok"]
			var kind: String = a["kind"]
			b.name = "Action_" + kind
			b.pressed.connect(func(): _dispatch_game_action("do_action", {"kind": kind, "extra": {}}, game.do_action.bind(kind)))
			action_bar.add_child(b)
		return
	if type == "attackTarget":
		if p.get("after", "") == "greyy_a4":
			action_notes.add_child(_hint_text("静电场：点击下一名要攻击的同层敌人（剩余 %d 名）" % p.targets.size()))
			return
		action_notes.add_child(_hint_text("矫捷身手：选择追加攻击的目标" if p.get("after", "") == "kroos_a3" else "选择攻击目标（点击敌人）"))
	elif type == "attackMulti":
		var count: int = p["picked"].size()
		var ability := "逐光矢雨" if _definition_key(c) == "platinum" else "照烛"
		action_notes.add_child(_hint_text("%s：点击高亮敌人勾选／取消 · 已选 %d 名" % [ability, count]))
		var confirm := App.button("确认攻击", 15, true)
		confirm.disabled = count == 0
		confirm.pressed.connect(func(): _dispatch_game_action("confirm_multi_attack", {}, game.confirm_multi_attack), CONNECT_DEFERRED)
		action_bar.add_child(confirm)
	elif type == "fangSupport":
		action_notes.add_child(_hint_text("支援号令：将 " + Game.card_text(p["card"]) + " 放入另一名角色的升级区"))
		for target in p["targets"]:
			var target_key := String(target["key"])
			var tb := App.button(target["def"]["name"], 15, true)
			tb.pressed.connect(func(): _dispatch_game_action("choose_fang_support", {"char_key": target_key}, game.choose_fang_support.bind(target_key)))
			action_bar.add_child(tb)
		return
	elif type == "remoteOccupy":
		var sequence: bool = p.has("remainingRooms")
		var prompt := "半璀璨加工：选择 %s 的高亮任务" % game.pos_name(p["origin"]) if sequence else "电流互感：点击受伤敌人距离 1 以内高亮的任务"
		action_notes.add_child(_hint_text(prompt))
		var skip := App.button("跳过此格" if sequence else "跳过", 15)
		skip.disabled = game.modal != null
		skip.pressed.connect(func(): _dispatch_game_action("skip_choice", {}, game.skip_choice))
		action_bar.add_child(skip)
		return
	elif type == "cameraDiscard":
		action_notes.add_child(_hint_text("改良镜头：弃置一张高亮调度牌（每轮每种花色限一次）"))
	elif type == "assistPick":
		action_notes.add_child(_hint_text(String(p["ability"]["name"]) + ("：选择要传送到的队友" if c.def_key == "fengxu" and p.ability.key == "a2" else "：选择要操控的单位")))
		for target in p["targets"]:
			var id: String = target["key"]
			var button := App.button(_field_unit_label(target) + " · " + game.pos_name(target["pos"]), 14, true)
			button.pressed.connect(func(): _dispatch_game_action("choose_assist_target", {"char_key": id}, game.choose_assist_target.bind(id)))
			action_bar.add_child(button)
	elif type == "wildPick":
		action_notes.add_child(_hint_text("前进者长枪：点击调度区的一张牌，将它当作♣打出（打不出去会撤销发动）"))
		var cb := App.button("取消统领", 15)
		cb.pressed.connect(func(): _dispatch_game_action("cancel", {}, game.cancel))
		action_bar.add_child(cb)
	elif type == "platinumPay":
		action_notes.add_child(_hint_text("掷棋在局：选择升级区的一张 5（CD 是 1，不消耗调度）"))
		for card in p["cards"]:
			var id = card["id"]
			var pay := App.button("弃置 " + Game.card_text(card), 15, true)
			pay.pressed.connect(func(): _dispatch_game_action("choose_platinum_payment", {"card_id": id}, game.choose_platinum_payment.bind(id)), CONNECT_DEFERRED)
			action_bar.add_child(pay)
	elif type == "coopTeleport":
		var who := _field_unit_label(c) if c != null else "占领者"
		action_notes.add_child(_hint_text("%s · 选择高亮模块传送，取消可保留使用次数" % who))
	elif type in ["yunjiCells", "yunjiStep"]:
		action_notes.add_child(_hint_text("选择第 %d 个不同的攻击格" % (p.picked.size() + 1) if type == "yunjiCells" else "掠空飞翎 · 点击高亮格继续移动，或取消停留"))
	elif type == "enginePlace":
		var engines := game.floating_engine_profile()
		action_notes.add_child(_hint_text("拍岸：点击距离 3 以内的青色房间 · 引擎 %d/%d" % [engines["count"], engines["cap"]]))
	elif type == "moveTarget":
		var passage := " · 双箭头标记楼层通道" if game.has_floor_passage(c["pos"]) else ""
		action_notes.add_child(_hint_text(String(c["def"]["name"]) + " · 点击青色房间移行" + passage))
	elif type == "occupyTarget":
		action_notes.add_child(_hint_text("选择要占领的任务（点击房间里的任务格）"))
	elif type == "tacticPick":
		action_notes.add_child(_hint_text("选择战术"))
		for ab in p.get("tactics", []):
			var tb := App.button(RuleText.ability_name(ab), 15, true)
			_style_ability_button(tb, ab)
			var key: String = ab["key"]
			tb.name = "Tactic_" + key
			tb.pressed.connect(func(): _dispatch_game_action("choose_tactic", {"ability_key": key}, game.choose_tactic.bind(key)))
			action_bar.add_child(tb)
	elif type == "tacticDir":
		action_notes.add_child(_hint_text("选择方向"))
		var fb := App.button("向右" if c.def_key == "fengxu" else "向前", 15, true)
		fb.name = "TacticFront"
		fb.pressed.connect(func(): _dispatch_game_action("choose_tactic_dir", {"direction": "front"}, game.choose_tactic_dir.bind("front")))
		action_bar.add_child(fb)
		var bb := App.button("向左" if c.def_key == "fengxu" else "向后", 15, true)
		bb.pressed.connect(func(): _dispatch_game_action("choose_tactic_dir", {"direction": "back"}, game.choose_tactic_dir.bind("back")))
		action_bar.add_child(bb)
	elif type == "tacticEnemy":
		action_notes.add_child(_hint_text("选择要标记的敌人（弧光单元）"))
	elif type == "chainPick":
		action_notes.add_child(_hint_text("电流源石权杖：点击距离 3 以内的另一名敌人，或跳过"))
		var sk := App.button("跳过", 15)
		sk.pressed.connect(func(): _dispatch_game_action("skip_choice", {}, game.skip_choice))
		action_bar.add_child(sk)
	elif type == "shieldPick":
		# ①棒球接力 与 ⑤甲板棒球双人联合赛 都走 shieldPick，按引擎给的 tag/amount 动态显示
		var amt := int(game.pending.get("amount", 2))
		var tg := String(game.pending.get("tag", "棒球接力"))
		action_notes.add_child(_hint_text(tg + "：点击一名我方角色，令其获得 " + str(amt) + " 层防护"))
		var sk2 := App.button("跳过", 15)
		sk2.pressed.connect(func(): _dispatch_game_action("skip_choice", {}, game.skip_choice))
		action_bar.add_child(sk2)
	elif type == "chenKick":
		action_notes.add_child(_hint_text("鞘击：点击距离 1 以内的敌人，将其击退 1 格"))
	elif type == "chenA5":
		action_notes.add_child(_hint_text("赤霄·绝影：按任意顺序执行已激活的战术"))
		for abk in p.get("left", []):
			var mname := ""
			for a2 in c["def"]["abilities"]:
				if String(a2["key"]) == String(abk):
					mname = String(a2["name"])
					break
			var tb := App.button(mname, 15, true)
			var keyk: String = String(abk)
			tb.pressed.connect(func(): _dispatch_game_action("choose_chen_a5_run", {"ability_key": keyk}, game.choose_chen_a5_run.bind(keyk)))
			action_bar.add_child(tb)
		var eb0 := App.button("结束", 15)
		eb0.pressed.connect(func(): _dispatch_game_action("end_chen_a5", {}, game.end_chen_a5))
		action_bar.add_child(eb0)
	elif type == "chenA5Attack":
		action_notes.add_child(_hint_text("赤霄·绝影：点击敌人攻击一名，或结束"))
		var eb1 := App.button("结束", 15)
		eb1.pressed.connect(func(): _dispatch_game_action("skip_chen_a5_attack", {}, game.skip_chen_a5_attack))
		action_bar.add_child(eb1)
	elif type == "snakekMode":
		action_notes.add_child(_hint_text("蛇屠箱②：选择结算方式"))
		var d1 := App.button("造成伤害", 15, true)
		d1.pressed.connect(func(): _dispatch_game_action("choose_snakek_mode", {"mode": "damage"}, game.choose_snakek_mode.bind("damage")))
		action_bar.add_child(d1)
		var d2 := App.button("转为防护", 15, true)
		d2.pressed.connect(func(): _dispatch_game_action("choose_snakek_mode", {"mode": "shield"}, game.choose_snakek_mode.bind("shield")))
		action_bar.add_child(d2)

	if type == "chainPick" or type == "shieldPick" or type == "chenA5" or type == "chenA5Attack" or type == "chenKick":
		pass
	elif type != "action" and type != "wildPick" and p.get("after", "") != "forced_basic":
		var cb := App.button("取消", 15)
		cb.pressed.connect(func(): _dispatch_game_action("cancel", {}, game.cancel))
		action_bar.add_child(cb)

func _aftermath_hint(warning: Dictionary) -> String:
	var blast := int(warning.get("aftermath", 0))
	return " · 全员余震 %d" % blast if blast > 0 else ""

func _hint_text(t: String) -> Control:
	var l := App.make_label(t, 15, App.TEXT if game.pending != null else App.DIM)
	# Idle hints live in a horizontal scroller. Their natural width must be
	# known before the first sort, or a new label measures one glyph per line.
	if game.pending != null:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l

# ---------------------------------------------------------------- 手牌

func _refresh_piles() -> void:
	if piles_box == null:
		return
	for ch in piles_box.get_children():
		piles_box.remove_child(ch)
		ch.queue_free()

	var draw_col := VBoxContainer.new()
	draw_col.add_theme_constant_override("separation", 0)
	draw_col.add_child(App.make_label("抽牌堆", 11, App.DIM2))
	draw_col.add_child(App.make_label(str(game.draw_deck.size()), 20, App.TEXT))
	piles_box.add_child(draw_col)

	var dis_col := VBoxContainer.new()
	dis_col.add_theme_constant_override("separation", 4)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(63, 88)
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var top = game.discard.back() if not game.discard.is_empty() else null
	if _external_renderer and top != null:
		var suit := _projected_suit(top)
		if suit != top["suit"]:
			top = top.duplicate()
			top["suit"] = suit
	if top != null:
		var face := CardFace.new()
		face.card = top
		face.compact = true
		panel.add_child(face)
		var tip := "弃牌堆顶端：" + Game.card_text(top)
		if game.discard.size() > 1:
			var names: Array = []
			for i in range(maxi(0, game.discard.size() - 5), game.discard.size()):
				names.append(Game.card_text(game.discard[i]))
			names.reverse()
			tip += "\n最近：" + ", ".join(names)
		panel.tooltip_text = tip
	else:
		var empty := App.make_label("—", 24, App.DIM)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		panel.add_child(empty)
	dis_col.add_child(panel)
	dis_col.add_child(App.make_label("弃牌堆 " + str(game.discard.size()), 11, App.DIM2))
	piles_box.add_child(dis_col)

func _presentation_modal_open() -> bool:
	return modal_layer.visible or relic_layer.visible or unit_layer.visible or task_detail_layer.visible or map_info_layer.visible

## Presentation layers are below decision modals. Decorations and voluntary
## inspectors do not suspend a seat's decision clock.
func coop_presentation_blocked() -> bool:
	if modal_layer.visible:
		return false
	var decision_area := get_global_rect().intersection(get_viewport_rect())
	if game.phase == "discard" or (game.pending != null and game.pending.get("type") in ["wildPick", "cameraDiscard"]):
		decision_area = hand_layer.get_global_rect().intersection(decision_area)
	if not decision_area.has_area():
		return false
	for layer: Control in [banner_layer, performance.s_cut_in, performance.cut_in, performance]:
		if _presentation_covers(layer, decision_area):
			return true
	return false

func _presentation_covers(layer: Control, area: Rect2) -> bool:
	if not layer.is_visible_in_tree():
		return false
	if layer.mouse_filter == Control.MOUSE_FILTER_STOP and layer.get_global_rect().encloses(area):
		return true
	for child in layer.get_children():
		if child is Control and _presentation_covers(child, area):
			return true
	return false

func _refresh_hand_glow_block() -> void:
	hand_box.set_glow_blocked(_presentation_modal_open())

func _refresh_hand() -> void:
	hint_label.text = ""
	var read_only := _external_renderer and not _coop_may_play
	var discard := game.phase == "discard" and not read_only
	var can_end_phase := _normal_play_enabled() if _external_renderer else game.phase == "play"
	end_btn.visible = game.phase in ["play", "discard"] or (_external_renderer and game.phase == "dispatch")
	end_btn.text = "结束个人回合" if _external_renderer else "结束出牌"
	if discard:
		end_btn.text = "弃牌中…"
	end_btn.disabled = not can_end_phase
	if game.phase == "over" or game.hand.is_empty():
		hand_box.sync([], false)
		if game.phase != "over":
			hint_label.text = "调度区为空"
		return
	var pick_type: String = game.pending.get("type", "") if game.pending != null else ""
	var wild_pick := pick_type == "wildPick" and not read_only
	var camera_pick := pick_type == "cameraDiscard" and not read_only
	var normal_play := _normal_play_enabled()
	var usable := normal_play or wild_pick or camera_pick
	var stuck := _can_stuck_pass()
	var play_unblocked := game.phase == "play" and not game.game_over and not game.level_won
	var can_show_play := play_unblocked and game.modal == null and game.pending_upgrades.is_empty() and (game.pending == null or wild_pick)
	if _external_renderer:
		can_show_play = normal_play or wild_pick
	if discard:
		hint_label.text = "弃至 %d 张 · 还需弃 %d 张" % [Game.HAND_LIMIT, maxi(0, game.hand.size() - Game.HAND_LIMIT)]
	elif camera_pick:
		hint_label.text = "稀音 · 选择一张牌弃置"
	elif wild_pick:
		hint_label.text = "芬 · 选择一张牌当作 ♣ 打出"
	elif stuck:
		hint_label.text = "无牌可出 · 弃 1 张并结束%s" % ("本席出牌" if _external_renderer else "出牌阶段")
	elif usable and (not _external_renderer or _has_legal_play()):
		hint_label.text = "单击出牌 · 或向上拖出手牌区"
	var specs: Array = []
	for card in game.hand:
		var legal := game.can_camera_discard(card) if camera_pick else usable and _can_play_card(card, "C" if wild_pick else null)
		var mode := "discard" if discard or (camera_pick and legal) else ("ready" if legal else ("pass" if stuck else "disabled"))
		specs.append({"card": card, "mode": mode, "draggable": discard or legal or stuck, "glow": can_show_play and legal,
			"intent": pick_type if wild_pick or camera_pick else mode})
	hand_box.sync(specs, usable or discard)

func _on_card_clicked(i: int) -> void:
	if i < 0 or i >= game.hand.size():
		return
	if game.phase == "discard":
		var discard_id = game.hand[i].get("id")
		_dispatch_game_action("discard_card", {"card_id": discard_id}, game.discard_card.bind(i))
		return
	if game.pending != null and game.pending.get("type", "") == "cameraDiscard":
		var camera_id = game.hand[i].get("id")
		_dispatch_game_action("pick_camera_discard", {"card_id": camera_id}, game.pick_camera_discard.bind(i))
		return
	# 芬①统领：正在选一张牌当♣打出
	if game.pending != null and String(game.pending.get("type", "")) == "wildPick":
		if game.hand[i] == null:
			return
		if _external_renderer:
			_request_coop_action("pick_wild_card", {"card_id": game.hand[i].get("id")})
		elif not game.pick_wild_card(i):
			_banner("无法使用", "这张牌当♣也打不出去 · 已撤销统领发动", App.RED)
		return
	if not _normal_play_enabled():
		return
	if game.hand[i] == null:
		return
	if not _can_play_card(game.hand[i]):
		if _can_stuck_pass():
			var stuck_id = game.hand[i].get("id")
			_dispatch_game_action("stuck_pass", {"card_id": stuck_id}, game.stuck_pass.bind(i))
		else:
			_flash_hand()
		return
	var played_id = game.hand[i].get("id")
	_dispatch_game_action("play_card", {"card_id": played_id, "use_as_club": false}, game.play_card.bind(i))

func _flash_hand() -> void:
	_banner("无法打出", "点数或花色有一项与弃牌堆顶相同，就能接牌", App.RED)

func _on_end_pressed() -> void:
	if _external_renderer and not _normal_play_enabled():
		return
	_dispatch_game_action("end_play_phase", {}, game.end_play_phase)

func _on_stuck_pass_pressed() -> void:
	if not _can_stuck_pass():
		return
	var first_id = game.hand[0].get("id")
	_dispatch_game_action("stuck_pass", {"card_id": first_id}, game.stuck_pass.bind(0))

# ---------------------------------------------------------------- 详情面板

func _on_setting_changed(key: String) -> void:
	if key in ["shake", "shake_strength"] and (not Settings.value("shake") or Settings.value("shake_strength") == 0):
		shake_left = 0.0
		shake_amp = 0.0
		_shake_layer.position = Vector2.ZERO

func _open_unit_details(kind: String, unit: Dictionary) -> void:
	_close_unit_details()
	hand_box.cancel_grab()
	selected = {"type": kind, "ref": unit}
	if kind == "candidate":
		selected["source"] = _candidate_source()
	var panel := _info_overlay_panel(unit_layer, _close_unit_details)
	Feedback.pulse.call_deferred(panel, Feedback.FOCUS)
	_resize_unit_panel(panel)
	var resize := _resize_unit_panel.bind(panel)
	unit_layer.resized.connect(resize)
	panel.tree_exiting.connect(func(): unit_layer.resized.disconnect(resize))

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	panel.add_child(content)
	var head := HBoxContainer.new()
	content.add_child(head)
	var title := App.head("单位详情", 22, App.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_keyword_toggle = App.button("关键词", 15)
	_keyword_toggle.name = "ToggleUnitKeywords"
	_keyword_toggle.toggle_mode = true
	head.add_child(_keyword_toggle)
	_keyword_toggle.toggled.connect(func(_pressed): _layout_unit_reader())
	var close_btn := App.button("关闭", 15)
	close_btn.name = "CloseUnitDetails"
	head.add_child(close_btn)
	# 等模拟鼠标和原始触摸释放事件处理完，再移除控件。
	close_btn.pressed.connect(_close_unit_details, CONNECT_DEFERRED)
	close_btn.grab_focus()
	content.add_child(App.deco_rule())

	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 14)
	content.add_child(columns)
	inspector_scroll = App.scroll()
	inspector_scroll.name = "UnitInfoScroll"
	inspector_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	inspector_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inspector_scroll.size_flags_stretch_ratio = 2.1
	columns.add_child(inspector_scroll)
	inspector = VBoxContainer.new()
	inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inspector.add_theme_constant_override("separation", 6)
	inspector_scroll.add_child(inspector)

	keyword_panel = App.vgrad_panel(Color("30342e"), Color("121923"), App.LINE2, 8, 16, App.GOLD_DEEP)
	keyword_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(keyword_panel)
	var keyword_body := VBoxContainer.new()
	keyword_body.add_theme_constant_override("separation", 6)
	keyword_panel.add_child(keyword_body)
	keyword_body.add_child(App.head("关键词", 19, App.GOLD))
	keyword_body.add_child(App.gradient_rule([App.GOLD_DIM, Color(App.GOLD_DEEP, 0.15)], 1))
	var kw_scroll := App.scroll()
	kw_scroll.name = "UnitKeywordScroll"
	kw_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	kw_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	keyword_body.add_child(kw_scroll)
	keyword_list = VBoxContainer.new()
	keyword_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	keyword_list.add_theme_constant_override("separation", 7)
	kw_scroll.add_child(keyword_list)
	_layout_unit_reader()
	_refresh_inspector()

func _layout_unit_reader() -> void:
	var compact := _compact_battle()
	var reading_keywords := compact and _keyword_toggle.button_pressed
	_keyword_toggle.visible = compact
	_keyword_toggle.text = "返回正文" if reading_keywords else "关键词"
	inspector_scroll.visible = not reading_keywords
	keyword_panel.visible = not compact or reading_keywords

func _resize_unit_panel(panel: Control) -> void:
	var available := unit_layer.size - Vector2(48, 48)
	var limit := Vector2(1440, 790) if _compact_battle() else Vector2(1060, 660)
	panel.custom_minimum_size = available.min(limit).max(Vector2.ZERO)

func _close_unit_details() -> bool:
	if not unit_layer.visible:
		return false
	unit_layer.hide()
	_clear(unit_layer)
	selected = null
	inspector = null
	inspector_scroll = null
	keyword_panel = null
	keyword_list = null
	_keyword_toggle = null
	shown_keywords.clear()
	return true

func _refresh_inspector() -> void:
	if not unit_layer.visible:
		return
	var unit: Dictionary = selected["ref"]
	var candidate: bool = selected["type"] == "candidate"
	var friendly: bool = candidate or selected["type"] == "char"
	if _external_renderer:
		if friendly:
			unit = game.char_by_key.get(unit["key"], {})
		else:
			var uid: int = unit["uid"]
			var index := game.enemies.find_custom(func(enemy): return enemy["uid"] == uid)
			unit = game.enemies[index] if index >= 0 else {}
		selected["ref"] = unit
	if friendly and (not game.chars.has(unit) or (not candidate and not unit.get("on_field", false)) or (candidate and selected.source != _candidate_source())):
		_close_unit_details()
		return
	if not friendly and (not game.enemies.has(unit) or int(unit.get("hp", 0)) <= 0):
		_close_unit_details()
		return
	_clear(inspector)
	var extra: Array = []
	if friendly:
		_show_char_inspector(unit)
		if game.is_floating_engine(unit) or _definition_key(unit) == "wayfarer":
			extra.append("浮游引擎")
		var equip := game.equip_relic(unit)
		if not equip.is_empty():
			extra.append(equip.get("desc", []))
	else:
		_show_enemy_inspector(unit)
		if game.LEVEL.get("dormantStart", false):
			extra.append("警戒")
	_show_keywords(Glossary.collect(unit, extra))

func _style_ability_button(button: Button, ab: Dictionary) -> void:
	button.add_theme_font_override("font", App.ability_title_font())
	App.set_font_role(button, App.FONT_MAIN)
	if ab.get("key", "") == "a5":
		for item in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
			button.add_theme_color_override(item, RuleText.ABILITY_FIVE_COLOR)

func _command_button(c: Dictionary, ab: Dictionary, text: String) -> Button:
	var button := App.button(text, 13, true)
	_style_ability_button(button, ab)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.disabled = not _belongs_to_viewer(c) or (_external_renderer and not _normal_play_enabled()) or not game.can_use_command(c, ab)
	if button.disabled:
		button.modulate = Color(1, 1, 1, 0.42)
		button.tooltip_text = "需要在出牌阶段、能力已激活，并满足发动条件"
	if _definition_key(c) == "platinum" and ab["key"] == "a3":
		button.tooltip_text = "无限统领 · CD 1 · 支付一张 5 · 调度牌堆入升级区两张"
	if _belongs_to_viewer(c) and _definition_key(c) == "makiri" and ab["key"] == "a5":
		button.text += " · %d/%d" % [game.makiri_dispatches, game.used_tactic_types.size()]
	if not _belongs_to_viewer(c):
		button.tooltip_text = "由席位 %d 发动" % int(c.seat)
	button.pressed.connect(_use_unit_command.bind(c, ab), CONNECT_DEFERRED)
	return button

func _use_unit_command(c: Dictionary, ab: Dictionary) -> void:
	if unit_layer.visible and _belongs_to_viewer(c) and (not _external_renderer or _normal_play_enabled()) and game.can_use_command(c, ab):
		_close_unit_details()
		if _request_coop_action("use_command", {"char_key": String(c["key"]), "ability_key": String(ab["key"])}):
			return
		if game.use_command(c, ab):
			_refresh()

func _show_keywords(terms: PackedStringArray) -> void:
	if shown_keywords == terms and keyword_list.get_child_count() > 0:
		return
	shown_keywords = terms
	_clear(keyword_list)
	keyword_list.get_parent().scroll_vertical = 0
	if terms.is_empty():
		keyword_list.add_child(App.make_label("没有规则关键词", 13, App.DIM))
		return
	for term in terms:
		var block := App.vgrad_panel(Color("232d36"), Color("161d25"), App.LINE, 7)
		keyword_list.add_child(block)
		var lines := VBoxContainer.new()
		lines.add_theme_constant_override("separation", 3)
		block.add_child(lines)
		lines.add_child(App.make_label("◆ " + term, 15, App.GOLD))
		var desc := App.make_label(Glossary.TERMS[term], 13, App.TEXT)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lines.add_child(desc)

func _select_by_key(k: String) -> void:
	for c in game.chars:
		if c["key"] == k and c["on_field"]:
			_open_unit_details("char", c)
			return
	for e in game.enemies:
		if String(e["def"]["key"]) == k:
			_open_unit_details("enemy", e)
			return

func _show_char_inspector(c: Dictionary) -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	inspector.add_child(head)
	var pic := TextureRect.new()
	pic.custom_minimum_size = Vector2(64, 64)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var tex := App.avatar_texture(c["def"].get("avatar", ""))
	if tex != null:
		pic.texture = tex
	head.add_child(pic)
	var hv := VBoxContainer.new()
	head.add_child(hv)
	var title: String = c["def"]["name"]
	if _viewer_seat > 0:
		title += " · 席位 %d" % int(c["seat"])
	hv.add_child(App.make_label(title, 20, App.TEXT))
	var role := Game.summon_label(c["def"])
	if role.is_empty():
		role = c["def"]["cls"]
	var suit: String = c["def"].get("suit", "")
	var is_engine := game.is_floating_engine(c)
	hv.add_child(App.make_label(role + (" · 无花色" if is_engine else " · " + CardDB.SUIT_SYM.get(suit, "")), 13, App.SUIT_COLOR.get(suit, App.CYAN if is_engine else App.DIM)))
	if c.get("pos") != null:
		hv.add_child(App.make_label("位置 " + game.pos_name(c["pos"]) + ("" if is_engine else " · " + ("朝前" if int(c["facing"]) > 0 else "朝后")), 12, App.DIM))
	if _definition_key(c) == "greyy":
		for enemy in game.enemies:
			var mark = enemy.get("arc")
			if mark != null and int(mark.get("seat", 0)) == int(c.seat):
				inspector.add_child(App.make_label("弧光单元 · %s · 回合末伤害 %d" % [enemy.def.name, 1 + int(mark.get("bonus", 0))], 15, App.CYAN))
	if is_engine or _definition_key(c) == "wayfarer":
		var engines := game.floating_engine_profile(c.seat)
		inspector.add_child(App.make_label("引擎 %d/%d · 基础伤害 %d · 距离 %d" % [engines["count"], engines["cap"], engines["damage"], engines["range"]], 15, App.CYAN))
		if is_engine:
			inspector.add_child(App.make_label("实例 #%d · 受损 %d/3 · 剩余脉冲 %d 次" % [c["serial"], c["engine_age"], 3 - int(c["engine_age"])], 15, App.TEXT))
			Archive.add_body(inspector, "characters", _definition_key(c))
			if tex == null:
				inspector.add_child(App.make_label("当前版本未包含「座浅」图标", 13, App.DIM))
			return

	var stats := HFlowContainer.new()
	stats.add_theme_constant_override("h_separation", 12)
	inspector.add_child(stats)
	stats.add_child(_kv("攻击力", str(game.atk_of(c)), App.GOLD))
	stats.add_child(_kv("距离", str(int(c["stats"]["range"])), App.BLUE))
	stats.add_child(_kv("防护", str(int(c["shield"])), App.GREEN))
	stats.add_child(_kv("力量", str(game.str_of(c)), App.RED))

	inspector.add_child(HSeparator.new())
	var team := game.coop_team_state(c.seat)
	var equipment = c.get("equip")
	if equipment != null:
		var equipped := "已激活" if game.relic_active(equipment) else "未激活"
		var tactic := game.equip_tactic(c)
		if not tactic.is_empty():
			equipped += _remaining_text(c, tactic, team)
		inspector.add_child(App.make_label("装备 · %s · %s" % [equipment.name, equipped], 14, App.GOLD))
		var relic_body := VBoxContainer.new()
		inspector.add_child(relic_body)
		Archive.add_body(relic_body, "relics", equipment.key)

	var abilities := {}
	for ab in c.def.abilities:
		abilities[ab.key] = ab
	var key := _definition_key(c)
	for group in Archive.entry("characters", key).get("groups", []):
		if not abilities.has(group.key):
			continue
		var ab: Dictionary = abilities[group.key]
		var on := game.active(c, ab.key)
		var title_text := ""
		for run in group.title.runs:
			title_text += String(run.text)
		inspector.add_child(App.ability_title(title_text, 15, RuleText.ability_color(ab, App.TEXT if on else App.DIM)))
		var state := "已激活" if on else "未激活"
		if ab.get("unlimited", false) and on:
			state += " ×%d" % game.count_of(c, ab.key)
		var live := App.make_label("%s · 当前 CD %s%s" % [state, CardDB.text(game.ability_cd(c, ab)), _remaining_text(c, ab, team)], 13, App.BLUE if on else App.DIM)
		live.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		inspector.add_child(live)
		if ab.get("command", false) and selected.type == "char":
			inspector.add_child(_command_button(c, ab, "发动统领"))


	if not c["upgrade"].is_empty():
		inspector.add_child(App.make_label(game.upgrade_zone_label(c) + "（" + str(c["upgrade"].size()) + "）", 13, App.DIM))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 3)
		flow.add_theme_constant_override("v_separation", 3)
		inspector.add_child(flow)
		for card in c["upgrade"]:
			flow.add_child(_mini_card(card))

	inspector.add_child(HSeparator.new())
	if c.get("has_thaw", false):
		inspector.add_child(App.body_label("获得能力 · 解冻（X X X）　首次激活时将堆顶两张牌加入升级区，并传给另一名本队干员。", 15, App.CYAN))
	Archive.add_body(inspector, "characters", key)

func _remaining_text(c: Dictionary, ab: Dictionary, team: Dictionary) -> String:
	var uses: int
	if c.has("snapshot_uses"):
		uses = c.snapshot_uses.get(ab.key, -1)
	else:
		uses = preload("res://Scripts/AbilityUses.gd").remaining(game, c, ab, team)
	return " · 剩余 %d 次" % uses if uses >= 0 else ""

func _kv(k: String, v: String, col: Color) -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	var kl := App.body_label(k, 12, App.SECONDARY_TEXT)
	kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(kl)
	var vl := App.make_rich("[color=#" + col.to_html(false) + "]" + v + "[/color]", 17)
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(vl)
	return vb

func _mini_card(card: Dictionary) -> Control:
	var face := CardFace.new()
	face.card = card
	face.compact = true
	return face

func _show_enemy_inspector(e: Dictionary) -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	inspector.add_child(head)
	var pic := TextureRect.new()
	pic.custom_minimum_size = Vector2(64, 64)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var path := "res://Assets/Enemies/" + String(e["key"]) + ".png"
	if ResourceLoader.exists(path):
		pic.texture = load(path)
	head.add_child(pic)
	var hv := VBoxContainer.new()
	head.add_child(hv)
	var name_text := String(e.def.name)
	if String(e.get("spawnTag","")).ends_with("node_target"):
		name_text += " · 击败后完成集市节点"
	hv.add_child(App.make_label(name_text, 20, App.RED))
	hv.add_child(App.make_label("HP " + str(int(e["hp"])) + "/" + str(int(e["maxHp"])) + " · " + game.pos_name(e["pos"]), 12, App.DIM))
	var stats := HFlowContainer.new()
	stats.add_theme_constant_override("h_separation", 12)
	inspector.add_child(stats)
	var eff_atk := game.enemy_attack_value(e)
	stats.add_child(_kv("攻击力", str(eff_atk), App.RED))
	if int(e.get("str", 0)) != 0:
		stats.add_child(_kv("力量", str(int(e["str"])), App.GREEN if int(e["str"]) > 0 else App.DIM))
	stats.add_child(_kv("射程", str(game.enemy_range(e)), App.CYAN))
	stats.add_child(_kv("防护", str(int(e["shield"])), App.GREEN))
	stats.add_child(_kv("升级值", str(int(e["def"].get("upgrade", 0))), App.BLUE))
	if int(e.get("burn", 0)) > 0:
		stats.add_child(_kv("点燃", str(int(e["burn"])), App.GOLD))
	if int(e.get("vulnerable", 0)) > 0:
		stats.add_child(_kv("易伤", str(int(e["vulnerable"])), App.RED))
	inspector.add_child(HSeparator.new())
	if game.LEVEL.get("dormantStart", false):
		inspector.add_child(App.make_label("状态 · " + ("警戒" if e.get("alerted", true) else "未警戒"), 14, App.GOLD))
	var warning: Dictionary = e.get("warning", {})
	if not warning.is_empty():
		var cells := "、".join(warning["cells"].map(func(pos): return game.pos_name(pos)))
		var detail := "清场预告 · %s\n下个敌方回合结算，每个命中房间基础伤害 %d，至多命中 %d 个房间；离开标记区可躲避。" % [cells, warning["base"], warning["maxTargets"]]
		if warning.get("air", false):
			detail = "空袭落点 · %s\n下次敌方行动对格内全员造成 %d 次基础 %d 的伤害。击毁或移开可避开。" % [cells, warning.hits, warning.base]
		if int(warning.get("aftermath", 0)) > 0:
			detail += "\n重炮余震：清场后，标记格内所有我方单位各受 %d 点伤害。" % warning["aftermath"]
		inspector.add_child(App.make_rich(detail, 13))
	# 升级区：升级值够了就抽升级牌，这里把已到手的牌摊开
	var up_head := HBoxContainer.new()
	var up_lbl := App.make_label("升级区", 14, App.GOLD)
	App.use_head(up_lbl, 14)
	up_head.add_child(up_lbl)
	var up_n := (e.get("upgrade", []) as Array).size()
	up_head.add_child(App.make_label("  " + str(up_n) + " 张", 12, App.DIM2 if up_n == 0 else App.BLUE))
	inspector.add_child(up_head)
	if up_n == 0:
		inspector.add_child(App.make_label("（还没有升级牌）", 12, App.DIM2))
	else:
		var crow := HFlowContainer.new()
		crow.add_theme_constant_override("h_separation", 3)
		crow.add_theme_constant_override("v_separation", 3)
		inspector.add_child(crow)
		for card in e["upgrade"]:
			crow.add_child(_mini_card(card))
	var act_head := HBoxContainer.new()
	var act_lbl := App.make_label("激活能力", 14, App.GOLD)
	App.use_head(act_lbl, 14)
	act_head.add_child(act_lbl)
	inspector.add_child(act_head)
	inspector.add_child(App.make_label("行动表", 14, App.GOLD))
	for a in e["def"].get("actions", []):
		inspector.add_child(App.make_rich("[color=#e9e7e2]" + a["name"] + "[/color]  [color=#8d95a1]" + a["desc"] + "[/color]", 12))
	inspector.add_child(App.make_label("能力", 14, App.GOLD))
	for ab in e["def"].get("abilities", []):
		var on: bool = game.enemy_active(e, ab["key"])
		var h := HBoxContainer.new()
		h.add_child(App.ability_title(("✓ " if on else "· ") + String(ab["name"]), 13, App.TEXT if on else App.DIM2))
		h.add_child(App.make_label(CardDB.text(ab["cd"]), 12, App.BLUE if on else App.DIM2))
		inspector.add_child(h)
		inspector.add_child(App.make_rich("[color=#8d95a1]" + String(ab["desc"]) + "[/color]", 24))

# ---------------------------------------------------------------- 特效

func _banner(title: String, sub: String = "", col: Color = App.GOLD, hold: float = 0.85, ability: bool = false, credit := "", actor: Dictionary = {}) -> void:
	banner_queue.append({"title": title, "sub": sub, "col": col, "hold": hold, "ability": ability, "credit": credit, "actor": actor})
	if not banner_active:
		_banner_next()

func _banner_next() -> void:
	if banner_queue.is_empty():
		banner_active = false
		return
	banner_active = true
	var b: Dictionary = banner_queue.pop_front()
	var title: String = b["title"]
	var sub: String = b["sub"]
	var col: Color = b["col"]
	var hold: float = b["hold"]
	# Only generic action errors use the full centered holder.
	var holder := CenterContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_layer.add_child(holder)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	var panel := App.vgrad_panel(Color("26313d"), Color("141b24"), Color(col, 0.6), 10, 8)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(panel)
	panel.add_child(box)
	var resize_box := func():
		var view := (banner_layer.get_global_transform_with_canvas().affine_inverse() * banner_layer.get_viewport_rect()).intersection(Rect2(Vector2.ZERO, banner_layer.size))
		if b.ability:
			panel.custom_minimum_size.x = minf(clampf(view.size.x * 0.23, 300, 410), view.size.x - 16)
			holder.reset_size()
		else:
			holder.position = view.position
			holder.size = view.size
			panel.custom_minimum_size.x = maxf(1, minf(800, view.size.x - 48))
	resize_box.call()
	banner_layer.resized.connect(resize_box)
	var viewport := banner_layer.get_viewport()
	viewport.size_changed.connect(resize_box)
	holder.tree_exiting.connect(func():
		banner_layer.resized.disconnect(resize_box)
		viewport.size_changed.disconnect(resize_box))

	var line := App.ability_title(title, 34, col) if b["ability"] else App.make_label(title, 34, col)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.add_theme_constant_override("outline_size", 6)
	line.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	box.add_child(line)
	if sub != "":
		var s := App.make_label(sub, 15, Color(col.r, col.g, col.b, 0.85))
		s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		s.add_theme_constant_override("outline_size", 4)
		s.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		box.add_child(s)
	if not String(b.credit).is_empty():
		var signed_by := App.head(b.credit, App.FONT_MAIN, Color.WHITE)
		signed_by.name = "AbilityCredit"
		signed_by.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		signed_by.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		signed_by.add_theme_constant_override("outline_size", 6)
		signed_by.add_theme_color_override("font_outline_color", Color("10151f"))
		box.add_child(signed_by)

	_ignore_children(panel)
	panel.modulate.a = 0.0
	# 等一帧让布局算出横幅尺寸，缩放中心才是横幅真正的中心
	await get_tree().process_frame
	if not is_instance_valid(box) or not box.is_inside_tree():
		return
	panel.pivot_offset = panel.size * 0.5
	panel.modulate.a = 0.0
	panel.scale = Vector2(0.82, 0.82)
	var tw := create_tween()
	_ability_tween = tw
	_ability_panel = panel if b.ability else null
	_ability_actor = b.actor
	if b.ability:
		_place_ability_notice()
	_ability_paused_for_cut_in = false
	tw.set_parallel(true)
	tw.tween_property(panel, "modulate:a", 1.0, 0.16)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if Settings.value("fast_mode"):
		tw.set_speed_scale(2.5)
	tw.chain().tween_interval(hold)
	tw.chain().tween_property(panel, "modulate:a", 0.0, 0.35)
	tw.chain().tween_callback(holder.queue_free)
	tw.chain().tween_callback(_banner_next)

func _clear_banners() -> void:
	if _ability_tween != null:
		_ability_tween.kill()
	_ability_panel = null
	banner_queue.clear()
	banner_active = false
	_clear(banner_layer)

func _on_ability(actor: Dictionary, ab: Dictionary, credit: String) -> void:
	var col: Color = App.GOLD
	if ab.get("tactic", false):
		col = Color("d0af62")
	var title := RuleText.ability_name(ab) if ab.get("key", "") == "a5" else "【" + String(ab["name"]) + "】"
	_banner(title, String(actor.name) + " · 能力激活", RuleText.ability_color(ab, col), 0.85, true, credit, actor)

func _place_ability_notice() -> void:
	var holder := _ability_panel.get_parent() as Control
	var inverse := banner_layer.get_global_transform_with_canvas().affine_inverse()
	var visible_area := (inverse * get_viewport_rect()).intersection(Rect2(Vector2.ZERO, banner_layer.size))
	var region := _fx_viewport_rect().intersection(visible_area).grow(-4)
	var span := holder.size
	var anchor := region.get_center()
	var actor_key := "c:" + String(_ability_actor.get("key", ""))
	var source: Control = unit_nodes.get(actor_key)
	if not is_instance_valid(source) or not source.is_visible_in_tree():
		source = _fx_rooms.get(_ability_actor.get("cell", Vector2i.ZERO))
	if is_instance_valid(source):
		anchor = (inverse * source.get_global_transform_with_canvas() * (source.size * 0.5)).clamp(region.position, region.end)
	var protected: Array[Rect2] = []
	for node: Control in unit_nodes.values():
		if node.is_visible_in_tree():
			var unit_card := node.get_parent_control()
			protected.append(inverse * unit_card.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, unit_card.size))
	# Room selections include individual tasks and the compact overview targets.
	for item in _map_targets():
		var pos = item.get("pos", item)
		if pos != null and (not item.has("def") or (map_view != null and map_view._schematic)):
			var room: Control = _fx_rooms.get(_cell_for(pos))
			if is_instance_valid(room):
				protected.append(inverse * room.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, room.size))
	if _compact_battle() and _log_surface.visible:
		protected.append(inverse * _log_surface.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, _log_surface.size))
	var nearest := INF
	var best := Vector2.ZERO
	var limit := region.end - span
	if limit.x >= region.position.x and limit.y >= region.position.y:
		for y in [anchor.y - span.y - 30, anchor.y + 30, region.position.y, limit.y]:
			for x in [anchor.x - span.x * 0.5, anchor.x - span.x - 30, anchor.x + 30, region.position.x, limit.x]:
				var rect := Rect2(Vector2(x, y).clamp(region.position, limit), span)
				if protected.any(func(obstacle): return rect.grow(4).intersects(obstacle)):
					continue
				var distance := rect.get_center().distance_squared_to(anchor)
				if distance < nearest:
					nearest = distance
					best = rect.position
	# Dense overview or a clipped map: use the outer HUD margin away from the target grid.
	if nearest == INF:
		best = Vector2(visible_area.position.x + 6, region.end.y + 6)
		best = best.clamp(visible_area.position, (visible_area.end - span).max(visible_area.position))
	holder.position = best

func _shake(amp: float, dur: float) -> void:
	if not Settings.value("shake"):
		return
	var scale: float = float(Settings.value("shake_strength")) / 100.0
	shake_amp = maxf(shake_amp, minf(amp * scale, 6.0))
	shake_left = maxf(shake_left, minf(dur, 0.18))
	shake_dur = shake_left

func _process(delta: float) -> void:
	if _ability_tween != null and _ability_tween.is_valid() and is_instance_valid(_ability_panel):
		_place_ability_notice()
		var kill_card = performance.cut_in
		var overlaps_kill := false
		if kill_card.visible and not kill_card.cue.is_empty():
			var kill_rect: Rect2 = kill_card.get_global_transform() * kill_card.card_rect(kill_card.cue)
			overlaps_kill = kill_rect.intersects(_ability_panel.get_global_rect())
		if overlaps_kill or performance.s_cut_in.is_active() or not performance.activations.is_empty():
			if _ability_tween.is_running():
				_ability_tween.pause()
				_ability_paused_for_cut_in = true
				_ability_panel.get_parent().hide()
		elif _ability_paused_for_cut_in:
			_ability_paused_for_cut_in = false
			_ability_panel.get_parent().show()
			_ability_tween.play()
	if shake_left > 0.0:
		shake_left -= delta
		shake_clock += delta
		var k := clampf(shake_left / maxf(0.001, shake_dur), 0.0, 1.0)
		var a := shake_amp * k
		if _shake_layer != null:
			_shake_layer.position = Vector2(sin(shake_clock * 91.0) * a, sin(shake_clock * 127.0) * a * 0.72)
	else:
		shake_amp = 0.0
		if _shake_layer != null and _shake_layer.position != Vector2.ZERO:
			_shake_layer.position = Vector2.ZERO

# ---------------------------------------------------------------- 弹窗

## 只读任务面板用自己的遮罩，不覆盖、消费或取消当前的 Game.pending。
func _open_task_detail(r: Dictionary, task: Dictionary) -> void:
	_close_unit_details()
	hand_box.cancel_grab()
	_clear(task_detail_layer)
	task_detail_layer.show()
	task_detail_layer.set_meta("room_pos", {"y":r.y, "x":r.x})
	task_detail_layer.set_meta("task", task.duplicate(true))
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.05, 0.73)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	App.bind_tap(dim, close_task_detail)
	dim.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
			close_task_detail())
	task_detail_layer.add_child(dim)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	task_detail_layer.add_child(center)
	var panel := App.vgrad_panel(Color("293339"), Color("121923"), App.LINE2, 22, 26, App.GOLD)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.custom_minimum_size.x = 550
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	panel.add_child(col)
	col.add_child(App.index_label(game.pos_name(r), "OBJECTIVE", 12, App.GOLD_DIM))
	col.add_child(App.head(String(task["name"]), 25, App.TEXT))
	var repeat := TaskBrief.frequency(task)
	if r.get("locked", false):
		repeat += " · 房间当前封锁"
	col.add_child(App.make_label(String(r["name"]) + " · " + repeat, 13, App.DIM))
	col.add_child(App.deco_rule())
	col.add_child(App.head("需求", 17, App.GOLD))
	var requirement := TaskBrief.requirement(task)
	var reward_data = task.get("reward")
	var reward := TaskBrief.reward(reward_data)
	match task.get("coop_kind", ""):
		"module":
			var targets := game._coop_module_targets(int(task.region))
			if targets.is_empty():
				requirement += "\n当前地图没有其他合法模块，启动次数保留。"
			else:
				requirement += "\n可选落点：" + "、".join(targets.map(func(pos): return game.pos_name(pos)))
			reward = "执行占领的干员可传送到其他区域的模块，包括次数已用尽的模块。确认落点消耗出发模块 1 次，取消保留次数。"
		"contribution":
			var contributors := PackedStringArray()
			for seat in task.contributors:
				contributors.append("席位 %d" % int(seat))
			requirement += "\n每席限贡献 1 点。已贡献席位：" + ("、".join(contributors) if not contributors.is_empty() else "暂无")
			reward = "每个贡献席各获得 %d 张升级牌，自行分配至本队升级区。" % int(task.reward.n)
		_:
			if _viewer_seat > 0 and reward_data is Dictionary:
				if reward_data.get("t") == "challenge":
					reward = "全队进入挑战领域，各席在自己的区域部署。"
				elif reward_data.get("t") in ["upgrade", "draw", "ammo", "prepare", "recruit", "relic", "recruitAll", "relicAll", "logistics"]:
					reward += "\n奖励归完成本次占领的席位。"
	col.add_child(App.make_rich(requirement, 15))
	col.add_child(App.head("完成奖励", 17, App.GOLD))
	col.add_child(App.make_rich(reward, 15))
	var close := App.button("关闭", 14)
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	close.pressed.connect(close_task_detail, CONNECT_DEFERRED)
	col.add_child(close)

func close_task_detail() -> bool:
	if not is_instance_valid(task_detail_layer) or not task_detail_layer.visible:
		return false
	task_detail_layer.hide()
	_clear(task_detail_layer)
	return true

func _modal_root(w: float = 720, dim_alpha: float = 0.62) -> VBoxContainer:
	if dim_alpha >= 0.4 and (selected == null or selected.type != "candidate"):
		_close_unit_details()
	_clear(modal_layer)
	modal_layer.visible = true
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, dim_alpha)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE if dim_alpha < 0.4 else Control.MOUSE_FILTER_STOP
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_layer.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_layer.add_child(center)
	var panel := App.vgrad_panel(Color("293139"), Color("11151e"), App.LINE2, 16, 24, App.GOLD_DEEP)
	panel.custom_minimum_size = Vector2(minf(w, get_viewport_rect().size.x - 24), 0)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_child(App.fit_scroll(v, 64))
	return v

func _refresh_modal() -> void:
	if game.phase == "setup" and (_viewer_seat > 0 or not game.setup_choices.is_empty()):
		_modal_setup()
		return
	if _coop_settling:
		if _settlement_reward_open():
			match _reward_kind():
				"upgrade": _modal_upgrade()
				"thawTransfer": _modal_thaw(game.modal)
				"equip": _modal_equip(game.modal)
				"retire": _modal_retire(game.modal)
		else:
			_close_modal()
		return
	if not _external_renderer and not game.longspring.is_empty() and _reward_kind() == "upgrade" and not game.pending_upgrades.is_empty():
		_modal_upgrade()
		return
	if game.game_over or game.level_won:
		_modal_over()
		return
	if _external_renderer and not _coop_may_play:
		_close_modal()
		return
	if not game.pending_upgrades.is_empty() and (not _external_renderer or _reward_kind() == "upgrade"):
		_modal_upgrade()
		return
	var m = game.modal
	if m != null:
		match String(m.get("type", "")):
			"recruit": _modal_recruit(m)
			"retire": _modal_retire(m)
			"relic": _modal_relic(m)
			"equip": _modal_equip(m)
			"dispatchPick": _modal_dispatch_pick(m)
			"thawTransfer": _modal_thaw(m)
			"pickAll": _modal_pick_all(m)
			_: _close_modal()
		return
	_close_modal()

func _close_modal() -> void:
	_clear(modal_layer)
	modal_layer.visible = false

# ---------------------------------------------------------------- 已有藏品面板

# 数据契约由 Game 提供；用 has_method 兼容尚未落地的情况
func _relic_active(r: Dictionary) -> bool:
	if game.has_method("relic_active"):
		return bool(game.relic_active(r))
	return int(r.get("activations", 0)) > 0

## 可激活次数上限；-1 无限升级，-2 表示引擎未提供（不显示该字段）
func _relic_max(r: Dictionary) -> int:
	if game.has_method("relic_max_activations"):
		return int(game.relic_max_activations(r))
	return -2

## 单位详情和已有藏品共用同一层遮罩、关闭手势和面板样式。
func _info_overlay_panel(layer: Control, close: Callable) -> PanelContainer:
	layer.show()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.66)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	App.bind_tap(dim, close)
	dim.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
			close.call())
	layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(center)
	var panel := App.vgrad_panel(Color("303432"), Color("111722"), App.LINE2, 16, 24, App.GOLD_DIM)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(panel)
	return panel

func _open_relics() -> void:
	hand_box.cancel_grab()
	_clear(relic_layer)
	var panel := _info_overlay_panel(relic_layer, _close_relics)
	panel.custom_minimum_size = Vector2(760, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_child(v)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	v.add_child(head)
	head.add_child(App.make_label("已有藏品", 22, App.GOLD))
	head.add_child(App.make_label("本局持有 " + str(game.relics.size()) + " 件", 13, App.DIM))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	var close_btn := App.button("关闭", 13)
	close_btn.pressed.connect(_close_relics, CONNECT_DEFERRED)
	head.add_child(close_btn)
	v.add_child(HSeparator.new())

	if game.relics.is_empty():
		v.add_child(App.make_label("本局尚未获得任何藏品", 14, App.DIM))
		return
	var scroll := App.scroll()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 6)
	scroll.add_child(rows)
	for r in game.relics:
		rows.add_child(_relic_row(r))
	# 高度贴合内容，超过上限才出现滚动条，避免藏品少时留一大片空白
	scroll.custom_minimum_size = Vector2(0, clampf(rows.get_combined_minimum_size().y + 4, 0, 470))

func _relic_row(r: Dictionary) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", App.panel_style(0.85, App.LINE, 8))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	p.add_child(row)
	row.add_child(App.relic_icon(String(r.get("name", "")), int(r.get("no", 0)), 56))

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	row.add_child(col)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	col.add_child(title_row)
	title_row.add_child(App.make_label("◆" + str(int(r.get("no", 0))) + " " + String(r.get("name", "")), 16, App.TEXT))
	var on := _relic_active(r)
	var mx := _relic_max(r)
	var acts := int(r.get("activations", 0))
	var parts: Array = ["已激活" if on else "未激活"]
	if mx == -1:
		parts.append("无限升级")
	elif mx > 0:
		parts.append(str(acts) + "/" + str(mx))
	elif mx == 0:
		parts.append("无升级")
	elif acts > 0:
		parts.append("×" + str(acts))
	title_row.add_child(App.make_label(" · ".join(parts), 12, App.GREEN if on else App.DIM2))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(sp)
	if r.get("equip", false):
		var holder := game.relic_holder(r)
		var wearer := "未装备" if holder.is_empty() else String(holder["def"]["name"])
		title_row.add_child(App.make_label("装备角色：" + wearer, 13, App.GOLD_DIM))
		var zone_note := "装备后与持有者共用升级区" if holder.is_empty() else "与装备角色共用升级区"
		col.add_child(App.make_label(zone_note + " · CD " + CardDB.text(r.get("cd", null)), 12, App.DIM))
		return p

	var zone := game.relic_zone(r)
	var zone_row := HBoxContainer.new()
	zone_row.add_theme_constant_override("separation", 6)
	col.add_child(zone_row)
	zone_row.add_child(App.make_label("升级区（" + str(zone.size()) + "）", 12, App.DIM))
	if zone.is_empty():
		zone_row.add_child(App.make_label("空", 12, App.DIM2))
	else:
		var flow := HFlowContainer.new()
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		flow.add_theme_constant_override("h_separation", 3)
		flow.add_theme_constant_override("v_separation", 3)
		zone_row.add_child(flow)
		for card in zone:
			if card is Dictionary and card.has("suit") and card.has("rank"):
				flow.add_child(_mini_card(card))
	return p

func close_info_overlay() -> bool:
	if map_info_layer.visible:
		_close_map_info()
		return true
	if close_task_detail() or _close_unit_details():
		return true
	if relic_layer.visible:
		_close_relics()
		return true
	if _compact_battle() and _log_surface.visible and not modal_layer.visible:
		_log_toggle.button_pressed = false
		return true
	return false

func _close_relics() -> void:
	_clear(relic_layer)
	relic_layer.visible = false

func _modal_setup() -> void:
	if modal_layer.get_child_count() > 0 and modal_layer.has_meta("kind") and modal_layer.get_meta("kind") == "setup":
		pass
	else:
		modal_layer.set_meta("kind", "setup")
	var v := _modal_root(1120)
	modal_layer.set_meta("kind", "setup")
	if not _setup_progress.is_empty():
		var progress := App.make_label(_setup_progress, 15, App.CYAN)
		progress.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(progress)
	if _viewer_seat > 0 and not _coop_may_deploy:
		v.add_child(App.make_label("本席首发已确认，等待其他席位", 24, App.TEXT))
		return
	v.add_child(App.make_label("选择你的初始干员", 30, App.TEXT))
	var landing: Dictionary = game.room_of(game.landing_pos) if not game.landing_pos.is_empty() else game.recruit_room()
	var deploy := App.make_rich("[color=#8d95a1]从随机四名角色中选择 " + App.num("两名") + "，招募于 " + App.num(game.pos_name(landing)) + " " + String(landing["name"]) + "（招募位域）　已选 " + App.num(str(setup_picked.size()) + "/2") + "[/color]", 15)
	if game.map_seed >= 0:
		deploy.tooltip_text = "本局落点种子：%d" % game.map_seed
		deploy.mouse_filter = Control.MOUSE_FILTER_STOP
	v.add_child(deploy)

	var row := _choice_row(v)
	for c in game.setup_choices:
		row.add_child(_setup_card(c))

	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 12)
	v.add_child(btns)
	var go := App.button("开始挑战", 18, true)
	go.disabled = setup_picked.size() != 2 or (_external_renderer and not _coop_may_deploy)
	go.custom_minimum_size = Vector2(200, 48)
	go.pressed.connect(func():
		if _external_renderer and (not _coop_may_deploy or setup_picked.size() != 2):
			return
		var keys: Array = setup_picked.duplicate()
		if _request_coop_action("begin_setup", {"char_keys": keys}):
			return
		setup_picked.clear()
		if game.level_id == Game.Longspring.ID:
			# Keep the deployment button in the tree until the touch release is delivered.
			game.begin_setup.call_deferred(keys)
		else:
			game.begin_setup(keys)
	)
	btns.add_child(go)

var setup_picked: Array = []

func _setup_card(c: Dictionary) -> Control:
	var picked: bool = setup_picked.has(c["key"])
	var p := PanelContainer.new()
	var border := App.GOLD if picked else App.LINE2
	p.add_theme_stylebox_override("panel", App.panel_style(0.9, border, 10))
	p.custom_minimum_size = Vector2(248, 0)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	var key: String = c["key"]
	App.bind_tap(p, func():
		if _external_renderer and not _coop_may_deploy:
			return
		if setup_picked.has(key):
			setup_picked.erase(key)
		elif setup_picked.size() < 2:
			setup_picked.append(key)
		_refresh_modal(), false)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)

	var bar := ColorRect.new()
	bar.color = App.SUIT_COLOR.get(c["def"]["suit"], App.DIM)
	bar.custom_minimum_size = Vector2(0, 3)
	v.add_child(bar)

	v.add_child(RecruitArt.new(c["def"].get("avatar", ""), _definition_key(c), bar.color))
	v.add_child(preload("res://Scripts/TrophyBadge.gd").new(Profiles.store, _definition_key(c)))

	var nm := App.make_label(c["def"]["name"], 22, App.TEXT)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(nm)
	var cl := App.make_label(c["def"]["cls"] + " · " + CardDB.SUIT_SYM[c["def"]["suit"]], 12, App.DIM)
	cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(cl)
	for ab in c["def"]["abilities"]:
		var h := HBoxContainer.new()
		var tag := ""
		if ab.get("core", false):
			tag = "核心"
		elif ab.get("tactic", false):
			tag = "战术"
		v.add_child(App.ability_title(RuleText.ability_name(ab), 12, RuleText.ability_color(ab, App.GOLD if ab.get("core", false) else App.DIM)))
		h.add_child(App.make_label(tag + " " + CardDB.text(ab["cd"]), 11, App.DIM2))
		v.add_child(h)
	_ignore_children(p)
	_add_candidate_reader(v, c)
	return p

func _candidate_source() -> String:
	if game.game_over or game.level_won:
		return ""
	if game.phase == "setup":
		return "setup"
	return String(game.modal.type) if game.modal != null else ""

func _add_candidate_reader(box: VBoxContainer, c: Dictionary, caption := "能力详情") -> void:
	var reader := App.button(caption, 14)
	# TouchButton normally passes presses to the surrounding scroll pane. Here
	# its parent card would take that press as a deployment or allocation.
	reader.ready.connect(func(): reader.mouse_filter = Control.MOUSE_FILTER_STOP)
	reader.set_meta("instance_key", c.key)
	reader.pressed.connect(_open_unit_details.bind("candidate", c))
	box.add_child(reader)

func _modal_upgrade() -> void:
	var v := _modal_root(940, 0.3)
	modal_layer.set_meta("kind", "upgrade")
	v.add_child(App.make_label("分配升级牌", 30, App.TEXT))
	var cur = game.pending_upgrades[0]["card"]
	v.add_child(App.make_rich("[color=#8d95a1]剩余 " + App.num(str(game.pending_upgrades.size())) + " 张 · 当前待分配 [color=#d0af62]" + Game.card_text(cur) + "[/color] —— 点击角色卡将牌放入角色升级区；装备共用持有者的牌，不单独分配[/color]", 15))
	var source := String(game.pending_upgrades[0].get("source", ""))
	if not source.is_empty():
		v.add_child(App.make_label("来源 · " + source, 15, App.SECONDARY_TEXT))

	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 12)
	row.add_theme_constant_override("v_separation", 10)
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	v.add_child(row)
	for t in game.upgrade_targets():
		if t["kind"] == "char" and _belongs_to_viewer(game.char_by_key[t["key"]]):
			row.add_child(_upgrade_char_card(game.char_by_key[t["key"]], cur))

	# 非装备藏品的独立升级区（由引擎筛选可收牌的藏品）
	var relic_targets: Array = []
	for t in game.upgrade_targets():
		if String(t.get("kind", "")) == "relic":
			relic_targets.append(t)
	if not relic_targets.is_empty():
		v.add_child(App.make_label("或放进藏品的升级区", 14, App.DIM))
		var rrow := HFlowContainer.new()
		rrow.add_theme_constant_override("h_separation", 10)
		rrow.add_theme_constant_override("v_separation", 10)
		v.add_child(rrow)
		for t in relic_targets:
			rrow.add_child(_upgrade_relic_card(t, cur))

	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(btns)
	var all_btn := App.button("全部分配给随机角色", 15)
	all_btn.pressed.connect(_dispatch_game_action.bind("auto_assign_upgrades", {"card_id": cur["id"]}, game.auto_assign_upgrades))
	btns.add_child(all_btn)

func _upgrade_char_card(c: Dictionary, cur: Dictionary) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", App.panel_style(0.9, App.LINE2, 8))
	p.custom_minimum_size = Vector2(210, 0)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	var key: String = c["key"]
	App.bind_tap(p, _dispatch_game_action.bind("assign_upgrade", {"card_id": cur["id"], "char_key": key}, game.assign_upgrade.bind(key)), false)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	v.add_child(head)
	var pic := TextureRect.new()
	pic.custom_minimum_size = Vector2(44, 44)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var tex := App.avatar_texture(c["def"].get("avatar", ""))
	if tex != null:
		pic.texture = tex
	head.add_child(pic)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 0)
	head.add_child(hv)
	var shared: bool = c.get("joined_shared", false)
	hv.add_child(App.make_label("共享升级区" if shared else c["def"]["name"], 17, App.TEXT))
	var bits := "攻 " + str(game.atk_of(c)) + "  距 " + str(int(c["stats"]["range"])) + "  盾 " + str(int(c["shield"]))
	hv.add_child(App.make_label("全体前线角色 · 能力与装备独立" if shared else bits, 12, App.DIM))

	var zone := HFlowContainer.new()
	zone.add_theme_constant_override("h_separation", 2)
	zone.add_theme_constant_override("v_separation", 2)
	v.add_child(zone)
	zone.add_child(App.make_label(game.upgrade_zone_label(c), 11, App.DIM2))
	for card in c["upgrade"]:
		zone.add_child(_mini_card(card))
	if c["upgrade"].is_empty():
		zone.add_child(App.make_label("（空）", 11, App.DIM2))

	var eq = c.get("equip", null)
	if eq != null:
		var on := game.relic_active(eq)
		var with_card: Array = c["upgrade"].duplicate()
		with_card.append(cur)
		var would := not on and bool(CardDB.check(with_card, eq["cd"])["ok"])
		var status := "这张牌可激活" if would else ("已激活" if on else "未激活")
		v.add_child(App.make_label("◆ " + String(eq["name"]) + " · " + status, 12, App.GOLD if would or on else App.DIM))
		v.add_child(App.make_label("装备 CD " + CardDB.text(eq["cd"]), 11, App.DIM2))

	if shared:
		v.add_child(App.make_label("点击将牌放入共享区（只放一次）", 12, App.GOLD))
		_ignore_children(p)
		for member in game.team_chars(c.seat):
			if member.on_field and member.get("joined_shared", false):
				_add_candidate_reader(v, member, member.def.name + " · 能力详情")
		return p
	for ab in c["def"]["abilities"]:
		var on: bool = game.active(c, ab["key"])
		var would := false
		if not on:
			var test: Array = c["upgrade"].duplicate()
			test.append(cur)
			would = CardDB.check(test, game.ability_cd(c, ab))["ok"]
		var line := HBoxContainer.new()
		var col := App.TEXT
		var mark := "· "
		if on:
			mark = "✓ "
			col = App.TEXT
		elif would:
			mark = "★ "
			col = App.GOLD
		v.add_child(App.ability_title(mark + RuleText.ability_name(ab), 13, RuleText.ability_color(ab, col)))
		if would:
			line.add_child(App.make_label("这张牌可激活", 11, App.GOLD))
		line.add_child(App.make_label(CardDB.text(game.ability_cd(c, ab)), 11, App.BLUE if on else App.DIM2))
		v.add_child(line)
	_ignore_children(p)
	_add_candidate_reader(v, c)
	return p

func _relic_by_key(key: String):
	for x in game.relics:
		if String(x["key"]) == key:
			return x
	return null

## 升级牌 → 藏品升级区 的候选卡（装备类藏品靠这个点亮，否则永远「未激活」不生效）
func _upgrade_relic_card(t: Dictionary, cur: Dictionary) -> Control:
	var key := String(t.get("key", ""))
	var r = _relic_by_key(key)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", App.panel_style(0.9, App.LINE2, 8))
	p.custom_minimum_size = Vector2(200, 0)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	App.bind_tap(p, _dispatch_game_action.bind("assign_upgrade_to_relic", {"card_id": cur["id"], "relic_key": key},
		game.assign_upgrade_to_relic.bind(key)))
	if r == null:
		return p
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	v.add_child(App.make_label("◆" + str(int(r.get("no", 0))) + " " + String(r.get("name", "")), 15, App.GOLD))
	v.add_child(App.make_label("装备类藏品" if r.get("equip", false) else "藏品", 11, App.DIM2))
	var zone := game.relic_zone(r)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 2)
	flow.add_theme_constant_override("v_separation", 2)
	v.add_child(flow)
	flow.add_child(App.make_label("升级区", 11, App.DIM2))
	var shown := 0
	for card in zone:
		if card is Dictionary and card.has("suit") and card.has("rank"):
			flow.add_child(_mini_card(card))
			shown += 1
	if shown == 0:
		flow.add_child(App.make_label("（空）", 11, App.DIM2))
	var test: Array = zone.duplicate()
	test.append(cur)
	var would: bool = CardDB.check(test, r.get("cd", null))["ok"]
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	if would:
		line.add_child(App.make_label("★ 这张牌可激活", 11, App.GOLD))
	else:
		line.add_child(App.make_label("〖CD〗", 11, App.DIM2))
	line.add_child(App.make_label(CardDB.text(r.get("cd", null)), 11, App.GOLD if would else App.DIM2))
	v.add_child(line)
	return p

func _choice_card(avatar: String, title: String, sub: String, desc: Array, accent: Color, cb: Callable, candidate := {}) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", App.panel_style(0.9, App.LINE2, 8))
	p.custom_minimum_size = Vector2(240, 0)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	App.bind_tap(p, cb, candidate.is_empty())
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	p.add_child(v)
	var bar := ColorRect.new()
	bar.color = accent
	bar.custom_minimum_size = Vector2(0, 3)
	v.add_child(bar)
	if not candidate.is_empty():
		var recruit_key := _definition_key(candidate)
		v.add_child(RecruitArt.new(avatar, recruit_key, accent))
		v.add_child(preload("res://Scripts/TrophyBadge.gd").new(Profiles.store, recruit_key))
	elif not avatar.is_empty():
		var texture := App.avatar_texture(avatar)
		if texture != null:
			var pic := TextureRect.new()
			pic.custom_minimum_size = Vector2(0, 96)
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if texture is AtlasTexture else TextureRect.STRETCH_KEEP_ASPECT_COVERED
			pic.texture = texture
			v.add_child(pic)
	var t := App.make_label(title, 18, App.TEXT)
	App.use_head(t, 18)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var s := App.make_label(sub, 12, accent)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(s)
	for d in desc:
		var text := String(d)
		v.add_child(App.make_rich("[color=#c3c6cc]" + RuleText.mark(text) + "[/color]", 13))
	if not candidate.is_empty():
		_ignore_children(p)
		_add_candidate_reader(v, candidate)
	return p

func _choice_row(parent: VBoxContainer) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("h_separation", 10)
	row.add_theme_constant_override("v_separation", 10)
	parent.add_child(row)
	return row

func _modal_recruit(m: Dictionary) -> void:
	var v := _modal_root(760)
	v.add_child(App.make_label(m.get("title", "招募"), 28, App.TEXT))
	v.add_child(App.make_rich("[color=#8d95a1]选择一名候选角色加入前线[/color]", 14))
	var row := _choice_row(v)
	for key in m["choices"]:
		var c: Dictionary = game.char_by_key[key]
		row.add_child(_choice_card(c["def"].get("avatar", ""), c["def"]["name"], c["def"]["cls"] + " " + CardDB.SUIT_SYM[c["def"]["suit"]], [], App.SUIT_COLOR.get(c["def"]["suit"], App.DIM), func(): _dispatch_game_action("choose_recruit", {"char_key": key}, game.choose_recruit.bind(key)), c))

func _modal_retire(m: Dictionary) -> void:
	var v := _modal_root(800)
	v.add_child(App.make_label("前线上限已满", 28, App.TEXT))
	var recruit: Dictionary = game.char_by_key.get(m.get("pending", ""), {})
	var name_tag: String = recruit.get("def", {}).get("name", "新干员")
	var zone := "登场时重建自己的升级区。退场干员的个人升级牌留在原干员。"
	if game.shared_upgrade_enabled:
		zone = "登场后使用本队已有的共享升级区。"
	var hint := App.body_label("选择一名%s前线干员退至后备。%s%s" % [
		"本席" if game.play_mode == "coop" else "", name_tag, zone], 16, App.SECONDARY_TEXT)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(hint)
	var row := _choice_row(v)
	for key in m["fronts"]:
		var c: Dictionary = game.char_by_key[key]
		row.add_child(_choice_card(c["def"].get("avatar", ""), c["def"]["name"], "退至后备", [], App.DIM, func(): _dispatch_game_action("retire_front", {"char_key": key}, game.retire_front.bind(key)), c))

func _modal_relic(m: Dictionary) -> void:
	var v := _modal_root(820)
	v.add_child(App.make_label("选择一件藏品", 28, App.TEXT))
	var row := _choice_row(v)
	for key in m["choices"]:
		var r = null
		for x in GameData.DATA["RELICS"]:
			if x["key"] == key:
				r = x
				break
		if r == null:
			continue
		var desc: Array = r.get("desc", []).duplicate()
		if r.has("cd"):
			desc.insert(0, "激活：" + CardDB.text(r["cd"]))
		var card := _choice_card("", "◆" + str(r["no"]) + " " + String(r["name"]), "装备" if r.get("equip", false) else "藏品", desc, App.GOLD, func(): _dispatch_game_action("choose_relic", {"relic_key": key}, game.choose_relic.bind(key)))
		var vb := card.get_child(0)
		var ic := CenterContainer.new()
		ic.add_child(App.relic_icon(String(r["name"]), int(r["no"]), 88))
		vb.add_child(ic)
		vb.move_child(ic, 1)
		row.add_child(card)

func _modal_equip(m: Dictionary) -> void:
	var v := _modal_root(800)
	v.add_child(App.make_label("将「" + String(m["relic"]["name"]) + "」装备给谁？", 28, App.TEXT))
	v.add_child(App.make_label("装备与持有者共用升级区；若该角色已有装备，新装备将替换旧装备。", 14, App.DIM))
	var row := _choice_row(v)
	for key in m["fronts"]:
		var c: Dictionary = game.char_by_key[key]
		row.add_child(_choice_card(c["def"].get("avatar", ""), c["def"]["name"], c["def"]["cls"], [], App.GOLD, func(): _dispatch_game_action("choose_equip_target", {"char_key": key}, game.choose_equip_target.bind(key))))

func _modal_thaw(m: Dictionary) -> void:
	var v := _modal_root(760)
	v.add_child(App.make_label("解冻 · 选择一名本队干员获得能力", 23, App.TEXT))
	var row := _choice_row(v)
	for key in m.choices:
		var c: Dictionary = game.char_by_key[key]
		row.add_child(_choice_card(c.def.avatar, c.def.name, c.def.cls, [], App.GOLD, func(): _dispatch_game_action("choose_thaw", {"char_key": key}, game.choose_thaw.bind(key)), c))

func _modal_dispatch_pick(m: Dictionary) -> void:
	var v := _modal_root(760)
	v.add_child(App.make_label("桂花杯：墨黑", 28, App.TEXT))
	v.add_child(App.make_rich("[color=#8d95a1]调度一名其他 ♠ 角色（每回合最多 2 次）[/color]", 14))
	var row := _choice_row(v)
	for key in m["cands"]:
		var c: Dictionary = game.char_by_key[key]
		row.add_child(_choice_card(c["def"].get("avatar", ""), c["def"]["name"], c["def"]["cls"], [], App.GOLD, func(): _dispatch_game_action("choose_dispatch_pick", {"char_key": key}, game.choose_dispatch_pick.bind(key))))
	var row2 := HBoxContainer.new()
	row2.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row2)
	var sk := App.button("跳过", 15)
	sk.pressed.connect(func(): _dispatch_game_action("skip_dispatch_pick", {}, game.skip_dispatch_pick))
	row2.add_child(sk)

## 关卡 0「从所有 X 中选择」：全部候选摊开成可滚动的换行网格，玩家全权选择
func _modal_pick_all(m: Dictionary) -> void:
	var kind := String(m.get("kind", ""))
	var keys: Array = m.get("choices", [])
	var title := "招募"
	var sub := "从全部可招募角色中选择一名加入前线"
	if kind == "relic":
		title = "选择一件藏品"
		sub = "从全部尚未拥有的藏品中选择一个获得"
	elif kind == "enemy":
		title = "选择一名敌人"
		sub = "从全部敌人中选择一名生成到 " + game.pos_name(m.get("at", {"y": 1, "x": 1}))
	var v := _modal_root(1080)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	v.add_child(head)
	head.add_child(App.make_label(title, 28, App.TEXT))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	var cancel_tip := ""
	if game.longspring.get("mode") != "reward":
		var x := App.button("放弃 ✕", 15)
		x.pressed.connect(func(): _dispatch_game_action("cancel_modal", {}, game.cancel_modal))
		head.add_child(x)
		cancel_tip = " · 点右上角 ✕ 或按 ESC 放弃（本次奖励作废）"
	v.add_child(App.make_rich("[color=#8d95a1]" + sub + "　共 " + App.num(str(keys.size())) + " 项" + cancel_tip + "[/color]", 14))

	var scroll := App.scroll()
	scroll.custom_minimum_size = Vector2(0, 428)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 10)
	flow.add_theme_constant_override("v_separation", 10)
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(flow)
	for key in keys:
		var card := _pick_card(kind, String(key))
		if card != null:
			flow.add_child(card)

func _pick_card(kind: String, key: String) -> Control:
	var cb := func(): _dispatch_game_action("choose_pick_all", {"key": key}, game.choose_pick_all.bind(key))
	if kind == "char":
		var c: Dictionary = game.char_by_key.get(key, {})
		if c.is_empty():
			return null
		var def: Dictionary = c["def"]
		return _choice_card(String(def.get("avatar", "")), String(def["name"]),
			String(def["cls"]) + " " + String(CardDB.SUIT_SYM[def["suit"]]), [],
			App.SUIT_COLOR.get(def["suit"], App.DIM), cb, c)
	if kind == "relic":
		for r in GameData.DATA["RELICS"]:
			if String(r["key"]) != key:
				continue
			var card := _choice_card("", "◆" + str(r["no"]) + " " + String(r["name"]),
				"装备" if r.get("equip", false) else "藏品", [], App.GOLD, cb)
			var vb := card.get_child(0)
			var ic := CenterContainer.new()
			ic.add_child(App.relic_icon(String(r["name"]), int(r["no"]), 80))
			vb.add_child(ic)
			vb.move_child(ic, 1)
			return card
		return null
	var edef: Dictionary = GameData.DATA["ENEMIES"].get(key, {})
	if edef.is_empty():
		return null
	var ecard := _choice_card("", String(edef["name"]),
		"攻 " + str(int(edef["atk"])) + " · HP " + str(int(edef["hp"])), [], App.RED, cb)
	var evb := ecard.get_child(0)
	var eic := CenterContainer.new()
	var path := "res://Assets/Enemies/" + key + ".png"
	if ResourceLoader.exists(path):
		var pic := TextureRect.new()
		pic.custom_minimum_size = Vector2(112, 88)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.texture = load(path)
		eic.add_child(pic)
	evb.add_child(eic)
	evb.move_child(eic, 1)
	return ecard

func _modal_over() -> void:
	var v := _modal_root(710)
	v.add_child(App.latin("RHODES ISLAND  /  AFTER ACTION RECEIPT", 11, App.SECONDARY_TEXT))
	v.add_child(App.title("✓ 关卡完成" if game.level_won else "! 核心崩解", 35, App.GOLD if game.level_won else Color("ffc3b7")))
	var description := "核心 HP 归零。调整构筑，再来一次。"
	if game.level_won:
		description = "你在封港闸廊击败了封控指挥官「灰闸」。龙门外环的封锁解除。" if game.level_id == 2 else "你在挑战领域击败了整合运动士兵。切尔诺伯格暂时安静了下来。"
		if game.level_id == Game.Longspring.ID:
			description = "传奇战争幽灵已被击败。枯泉闸重新放水，长泉镇的井台恢复供水。"
	var result := App.body_label(description, 16, App.SECONDARY_TEXT)
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(result)
	var mode := "局域网合作 · %d 号席" % _viewer_seat if game.play_mode == "coop" else "单人挑战"
	var totals := HFlowContainer.new()
	totals.add_theme_constant_override("h_separation", 20)
	v.add_child(totals)
	for field in [mode, "第 %d 轮" % game.round, "本局龙门币 %d" % game.run_lmd]:
		totals.add_child(App.body_label(field, 16, App.TEXT))
	_add_settlement_summary(v)
	_add_trophy_summary(v)
	v.add_child(App.body_label("场上角色 %d　·　藏品 %d" % [game.front_chars().size(), game.relics.size()], 14, App.SECONDARY_TEXT))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var again := App.button(coop_return_caption if _external_renderer else "再玩一次", 16, true)
	again.disabled = _external_renderer and coop_return_confirmed
	again.pressed.connect(func():
		if _request_coop_action("restart_battle"):
			return
		App.goto("battle", {"level": game.level_id, "difficulty": game.difficulty, "roster": game.roster.duplicate(), "official_run": settlement != null and settlement.eligible})
	)
	row.add_child(again)
	var back := App.button(("关闭房间并返回主菜单" if _viewer_seat == 1 else "离开房间并返回主菜单") if _external_renderer else "返回主菜单", 16)
	back.pressed.connect(func():
		if not _request_coop_action("leave_battle"):
			App.goto("menu"))
	row.add_child(back)

func _add_settlement_summary(v: VBoxContainer) -> void:
	if settlement == null or settlement.outcome.is_empty():
		v.add_child(App.body_label("本局获得合成玉 %d" % game.run_orundum, 16, App.TEXT))
		var caption := "本局合成玉由房主档案结算。" if _viewer_seat > 1 else "暂无本局合成玉入账回执。"
		var note := App.body_label(caption, 16, App.SECONDARY_TEXT)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(note)
		return
	var outcome := settlement.outcome
	var result := settlement.result
	var paid := bool(result.get("ok", false))
	var receipt := App.vgrad_panel(Color("213442") if paid else Color("312831"), Color("131d29"), App.GOLD_DIM if paid else Color("a38386"), 14, 10)
	receipt.emboss = 0.0
	v.add_child(receipt)
	if paid and not _settlement_light_shown:
		_settlement_light_shown = true
		Feedback.pulse.call_deferred(receipt, Feedback.REWARD)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	receipt.add_child(box)
	box.add_child(App.body_label("战果回执  /  合成玉结算", 15, App.SECONDARY_TEXT))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var icon := TextureRect.new()
	icon.texture = App.avatar_texture(ORUNDUM_ICON)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(54, 54)
	icon.modulate.a = 1.0 if paid else 0.48
	row.add_child(icon)
	var stamp := App.title("✓ 实际入账 %d" % result.amount if paid else ("— 演示对局 · 不入账" if not settlement.eligible else "! 未入账"), 28, App.GOLD_HOT if paid else App.WARN_INK)
	stamp.name = "SettlementStamp"
	stamp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(stamp)
	var metrics := HBoxContainer.new()
	metrics.add_theme_constant_override("separation", 24)
	box.add_child(metrics)
	for field in [["本局获得合成玉", str(outcome.earned)], ["带出比例", "%d%%" % outcome.percent], ["应入账", str(outcome.payout)]]:
		var cell := VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		metrics.add_child(cell)
		cell.add_child(App.body_label(field[0], 14, App.SECONDARY_TEXT))
		cell.add_child(App.title(field[1], 21))
	var status := App.body_label("", 15, App.TEXT)
	status.name = "SettlementStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(status)
	if paid:
		var p := Profiles.store.profile(settlement.profile_id)
		status.text = "%s · 合成玉余额 %d" % [p.get("nick", "本机档案"), result.balance]
	elif not settlement.eligible:
		status.text = "调试或演示的战果不写入账号。"
	elif settlement.profile_id.is_empty():
		status.text = "开局未能绑定档案。" + settlement.binding_error
	else:
		status.text = String(result.get("error", "未知错误")) + " 返回或重开后不能重试本次结算。"
		var retry := App.button("重试入账", 16, true)
		retry.name = "RetrySettlement"
		retry.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		retry.pressed.connect(func():
			settlement.retry()
			_refresh_modal.call_deferred())
		box.add_child(retry)

func _add_trophy_summary(parent: VBoxContainer) -> void:
	var label := App.body_label("", 16, App.TEXT)
	label.name = "SettlementTrophies"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	if not game.level_won:
		label.text = "本局败北 · 奖杯 +0"
		return
	if settlement != null and not settlement.eligible:
		label.text = "演示对局 · 奖杯不入账"
		return
	var reader := coop_trophy_reader
	if game.play_mode == "solo" and settlement != null:
		reader = settlement.solo_trophy_summary
	var refresh := _update_trophy_summary.bind(label, reader)
	refresh.call()
	if reader.is_valid():
		# A guest's local commit can arrive after the final battle snapshot.
		var changed := Profiles.store.trophies_changed
		changed.connect(refresh)
		label.tree_exiting.connect(func(): changed.disconnect(refresh), CONNECT_ONE_SHOT)

func _update_trophy_summary(label: Label, reader: Callable) -> void:
	var receipt: Dictionary = reader.call() if reader.is_valid() else {}
	if receipt.is_empty():
		label.text = "干员奖杯 · 暂无本局本席的入账回执"
		return
	var entries := PackedStringArray()
	var definitions := Game.SquadRules.by_key()
	for key: String in receipt.operators:
		var operator_name: String = definitions.get(key, {}).get("name", key)
		entries.append("%s +%d" % [operator_name, receipt.each])
	var owner := String(receipt.nickname)
	if game.play_mode == "coop":
		owner = "%d 号席 · %s" % [_viewer_seat, owner]
	label.text = "干员奖杯 · %s\n%s" % [owner, "　".join(entries) if not entries.is_empty() else "本局无获杯干员"]

# ---------------------------------------------------------------- 输入 / 敌方回合

func _local_menu_open() -> bool:
	return get_tree().paused or (is_instance_valid(main) and is_instance_valid(main.get("pause_screen")))

func _unhandled_input(ev: InputEvent) -> void:
	if _local_menu_open() or (danmaku != null and danmaku.editing()):
		return
	if unit_layer.visible:
		return
	if ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.keycode == KEY_ESCAPE:
			if game.pending != null:
				_dispatch_game_action("cancel", {}, game.cancel)

## 全量选择弹窗的 ESC：必须在 Main.gd 的 ESC（打开暂停面板）之前拦下，
## 所以放在 _input（子节点先于父节点）而不是 _unhandled_input。
func _input(ev: InputEvent) -> void:
	if danmaku != null and danmaku.editing():
		return
	if _local_menu_open() or game == null:
		return
	if not (ev is InputEventKey) or not ev.pressed or ev.echo:
		return
	if ev.keycode == KEY_H:
		hand_box.cancel_grab()
		main.open_pause("rules")
		get_viewport().set_input_as_handled()
		return
	if ev.keycode != KEY_ESCAPE:
		return
	if close_info_overlay():
		get_viewport().set_input_as_handled()
		return
	if game.modal != null and String(game.modal.get("type", "")) == "pickAll" and game.longspring.get("mode") != "reward":
		_dispatch_game_action("cancel_modal", {}, game.cancel_modal)
		get_viewport().set_input_as_handled()
	elif game.pending != null and game.pending.get("type") == "coopTeleport":
		_request_coop_action("cancel")
		get_viewport().set_input_as_handled()

func _pump_enemy() -> void:
	if enemy_running or _external_renderer:
		return
	enemy_running = true
	while game.phase == "enemy":
		await get_tree().create_timer(0.15 if Settings.value("fast_mode") else 0.42, false).timeout
		if game.phase != "enemy":
			break
		if not game.longspring.is_empty() and _reward_kind() == "upgrade":
			continue
		game.enemy_step()
	enemy_running = false

var enemy_running := false
var root_box: Control = null
var _shake_layer: Control
var shake_dur := 0.2


