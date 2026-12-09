extends Control
## Receives presentation snapshots only. Lives and owns its Effects players for one battle.
const Canvas := preload("res://Scripts/BattleFxCanvas.gd")
const CutIn := preload("res://Scripts/KillCutIn.gd")
const SAbility := preload("res://Scripts/SAbilityCutIn.gd")
const Style := preload("res://Scripts/BattleFxStyle.gd")
const ACTION := ["occupy", "move", "task_complete", "tactic", "command"]
const MAX_BOARD_EFFECTS := 28
const COALESCE_TIME := 0.042
const ROLE_KILL_DURATION := 3.00
signal combat_feedback(event: Dictionary)
const RESULT := ["hit", "blocked", "no_damage", "hp_loss", "debuff", "heal_result", "shield_gain"]

var canvas: Control
var cut_in: CutIn
var s_cut_in: SAbility
var activations: Array[Dictionary] = []
var action_player: AudioStreamPlayer
var kill_player: AudioStreamPlayer
var activation_player: AudioStreamPlayer
var _activation_sound_pending := false
var actions: Array[Dictionary] = []
var kills: Array[Dictionary] = []
var battle: Control
var elapsed := 0.0
var _last_board := -1
var _last_event_board := -1
var _last_event_number := 0
var _received_s_activations := {}
var _last_impact_sound := -1.0

func mount(host: Control, before: Control, modal: Control) -> void:
	battle = host
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	host.add_child(self)
	host.move_child(self, before.get_index())
	canvas = Canvas.new()
	add_child(canvas)
	canvas.project = host._fx_project
	cut_in = CutIn.new()
	host.add_child(cut_in)
	host.move_child(cut_in, modal.get_index())
	s_cut_in = SAbility.new()
	host.add_child(s_cut_in)
	host.move_child(s_cut_in, modal.get_index())
	action_player = Sfx.make_presentation_player(self)
	kill_player = Sfx.make_presentation_player(self)
	activation_player = Sfx.make_presentation_player(self)

func receive(event: Dictionary) -> void:
	sync_context()
	var number := int(event.get("number", 0))
	var event_board := int(event["board"])
	if number > 0:
		if event_board < _last_event_board or (event_board == _last_event_board and number <= _last_event_number):
			return
		_last_event_board = event_board
		_last_event_number = number
	var kind: String = event["kind"]
	if event_board != _last_board and not (battle.game.level_won and kind == "kill" and event.get("boss", false)):
		return
	if String(event.get("kind", "")) in RESULT:
		combat_feedback.emit(event)
		if elapsed - _last_impact_sound >= 0.085:
			if event.kind == "hit" or event.kind == "blocked":
				var breaks_guard: bool = event.kind == "hit" and int(event.get("shield_absorbed", 0)) > 0
				Sfx.play("guard_break" if breaks_guard else ("hit" if event.kind == "hit" else "shield"))
				_last_impact_sound = elapsed
	var actor: Dictionary = event["actor"]
	var target: Dictionary = event["target"]
	var skin: String = actor.get("skin", "neutral")
	if kind == "ability_banner":
		if battle.game.phase != "map":
			battle._on_ability(actor, event.ability_data, Game.credit_text(event.credit))
		return
	if kind == "s_activation":
		var activation_id := String(event.get("activation_id", ""))
		if not activation_id.is_empty():
			if _received_s_activations.has(activation_id):
				return
			_received_s_activations[activation_id] = true
		activations.append({"skin": skin, "unit": actor["name"], "name": event["ability_name"], "board": event["board"],
			"credit": event.get("credit", {}), "number": number})
		return
	var dest: Vector2i = event.get("cell", target.get("cell", actor.get("cell", Vector2i.ZERO)))
	var start: Vector2i = event.get("from", actor.get("cell", dest))
	if kind == "kill":
		_queue_kill(event)
		start = dest
	if battle.game.phase == "map" or event_board != _last_board:
		return
	var fx := {
		"kind": kind, "skin": skin, "board": event["board"], "a": start, "b": dest,
		"ar": battle._fx_offset(actor, start), "br": battle._fx_offset(target if not target.is_empty() else (actor if kind == "move" else {}), dest),
		"facing": event.get("direction", actor.get("facing", 1)), "hits": event.get("hits", 1), "cells": event.get("cells", []),
		"age": 0.0, "life": _lifespan(kind), "result": event,
	}
	if kind in RESULT:
		fx["label_anchor"] = battle._fx_offset(target if not target.is_empty() else actor, dest, true)
		# Same-frame hits at one target get separate short lanes, not duplicate coordinates.
		var nearby: Array = canvas.effects.filter(func(item): return item.kind in RESULT and item.b == dest and item.br == fx.br and item.age < 0.12)
		fx["lane"] = nearby.size() % 3
	if canvas.effects.size() >= MAX_BOARD_EFFECTS:
		canvas.effects.pop_front()
	canvas.effects.append(fx)
	if kind in ACTION and int(actor.get("uid", -1)) < 0 and skin in Style.PLAYER_KEYS:
		if kind == "tactic" or kind == "command":
			Sfx.play_char_kind(skin, kind)
		if actions.size() == 5:
			actions.pop_front()
		actions.append({"skin": skin, "slot": kind, "deadline": elapsed + 0.93, "board": event["board"]})

func _lifespan(kind: String) -> float:
	var base: float = {"move": 0.39, "attack": 0.45, "kill": 0.33, "task_complete": 0.53, "command": 0.56,
		"barrage": 0.52, "warning": 0.50, "pulse": 0.46, "engine_out": 0.40, "hit": 0.44, "blocked": 0.40, "no_damage": 0.40, "hp_loss": 0.44, "debuff": 0.45}.get(kind, 0.39)
	return base * (0.66 if Settings.value("fast_mode") else 1.0)

func _queue_kill(event: Dictionary) -> void:
	var actor: Dictionary = event["actor"]
	var target: Dictionary = event["target"]
	var key: String = actor.get("key", "neutral")
	var board_id: int = event["board"]
	var group: Dictionary = kills.back() if not kills.is_empty() else cut_in.cue
	var cause_id := int(event.get("kill_group", 0))
	var credit: Dictionary = event.get("credit", {})
	if cause_id > 0 and group.get("kill_group") == cause_id and group["key"] == key and group["board"] == board_id and group["credit"] == credit:
		group["count"] += 1
		group["boss"] = group["boss"] or bool(event.get("boss", false))
		return
	# Keep the source instance for grouping. The card uses the credited operator.
	var owner_key: String = credit.get("owner", key)
	# A client may receive the event without the off-field owner's live unit.
	var owner_def: Dictionary = Game.SquadRules.by_key().get(owner_key.get_file(), {}) if owner_key != key else {}
	var cue := {"key": key, "skin": owner_def.get("key", actor.get("skin", "neutral")), "name": owner_def.get("name", actor.get("name", "")), "facing": actor.get("facing", 1),
		"sound_skin": actor.get("skin", "neutral"), "enemy": target.get("name", ""), "board": board_id, "cause": event.get("cause", ""), "count": 1, "at": elapsed,
		"boss": bool(event.get("boss", false)), "credit": credit, "kill_group": cause_id, "number": event.get("number", 0)}
	kills.append(cue)

func sync_context() -> void:
	var board_id: int = battle.game.presentation_board
	if _last_board != board_id:
		_last_board = board_id
		action_player.stop()
		activations = activations.filter(func(c): return c["board"] == board_id)
		if s_cut_in.is_active() and s_cut_in.cue.get("board", board_id) != board_id:
			s_cut_in.clear()
			_activation_sound_pending = false
			activation_player.stop()
		# A real victorious kill may itself return to the main field. Preserve only that cue across boards.
		var winning: bool = battle.game.level_won
		kills = kills.filter(func(c): return c["board"] == board_id or (winning and c["boss"]))
		if not cut_in.cue.is_empty() and cut_in.cue["board"] != board_id and not (winning and cut_in.cue["boss"]):
			cut_in.cue = {}
			cut_in.queue_redraw()
			kill_player.stop()
	if battle.game.phase == "map":
		# Longspring keeps its tactical board number until the next encounter.
		# Cut-ins own their screen-space timelines. Room effects end at the map.
		canvas.effects.clear()
		canvas.hide()
		actions.clear()
		action_player.stop()

func _process(dt: float) -> void:
	if battle == null:
		return
	elapsed += dt
	sync_context()
	var board_id := _last_board
	for i in range(canvas.effects.size() - 1, -1, -1):
		var fx: Dictionary = canvas.effects[i]
		fx["age"] += dt
		if fx["age"] >= fx["life"] or fx["board"] != board_id:
			canvas.effects.remove_at(i)
	if not canvas.effects.is_empty() or canvas.visible:
		var bounds: Rect2 = battle._fx_viewport_rect()
		position = bounds.position
		size = bounds.size
		canvas.visible = not canvas.effects.is_empty()
		canvas.current_board = board_id
		canvas.map_scale = battle.map_view.zoom_factor if battle.map_view != null else 1.0
		canvas.reduced = not Settings.value("shake")
		canvas.queue_redraw()
	if s_cut_in.is_active() or not activations.is_empty():
		var viewport_local: Rect2 = battle.get_global_transform_with_canvas().affine_inverse() * battle.get_viewport_rect()
		s_cut_in.set_band(Rect2(Vector2.ZERO, battle.size).intersection(viewport_local))
	var was_blocked := _s_overlaps_kill(cut_in.cue)
	_tick_activations(dt)
	var blocked := _s_overlaps_kill(cut_in.cue)
	cut_in.visible = not blocked
	if not blocked:
		_tick_kills(0.0 if was_blocked else dt)
	if activation_player.playing:
		activation_player.volume_db = -15.0 if kill_player.playing or battle.game.game_over else -6.0
	if not action_player.playing:
		while not actions.is_empty():
			var cue: Dictionary = actions.pop_front()
			if cue["deadline"] >= elapsed and cue["board"] == board_id:
				Sfx.play_presentation(action_player, cue["skin"], cue["slot"], -14.0 if kill_player.playing else -10.5)
				break

func _s_overlaps_kill(cue: Dictionary) -> bool:
	if not s_cut_in.visible or not s_cut_in.is_active() or s_cut_in.self_modulate.a <= 0.0 or cue.is_empty():
		return false
	var rect := cut_in.get_transform() * cut_in.card_rect(cue)
	return s_cut_in.get_rect().intersects(rect.grow(2.0))

func _tick_activations(dt: float) -> void:
	if battle._presentation_modal_open():
		s_cut_in.hide()
		# Don't leave a delayed sound behind a modal, or replay on resume.
		activation_player.stop()
		return
	if s_cut_in.is_active():
		if s_cut_in.visible:
			s_cut_in.advance(dt)
		else:
			s_cut_in.show()
		if _activation_sound_pending and s_cut_in.self_modulate.a > 0.0:
			_activation_sound_pending = false
			Sfx.play_presentation(activation_player, "", "s_activation", -6.0)
	if not s_cut_in.is_active() and not activations.is_empty():
		# A kill from the same snapshot may still be waiting for its coalescing window.
		if not kills.is_empty() and int(kills[0].get("number", 0)) < int(activations[0].get("number", 0)):
			return
		s_cut_in.begin(activations.pop_front(), not Settings.value("shake"), Settings.value("fast_mode"))
		_activation_sound_pending = true

func _tick_kills(dt: float) -> void:
	if not cut_in.cue.is_empty():
		cut_in.age += dt
		if cut_in.age >= cut_in.duration:
			cut_in.cue = {}
		cut_in.queue_redraw()
	if not activations.is_empty() and not kills.is_empty():
		if int(activations[0].get("number", 0)) < int(kills[0].get("number", 0)):
			return
	if cut_in.cue.is_empty() and not kills.is_empty() and elapsed - float(kills[0]["at"]) >= COALESCE_TIME and not _s_overlaps_kill(kills[0]):
		var cue: Dictionary = kills.pop_front()
		cut_in.cue = cue
		cut_in.age = 0.0
		cut_in.reduced = not Settings.value("shake")
		var fast: bool = Settings.value("fast_mode")
		cut_in.duration = (0.38 if fast else 0.47) if cue["name"].is_empty() else ROLE_KILL_DURATION
		var db := -15.0 if cue["boss"] else -10.0
		if action_player.playing:
			action_player.volume_db = minf(action_player.volume_db, -14.0)
		if Sfx.play_presentation(kill_player, cue["sound_skin"], "kill", db) and fast:
			kill_player.pitch_scale = 1.20
		cut_in.queue_redraw()
