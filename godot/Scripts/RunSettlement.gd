extends RefCounted
## A battle controller owns this one binding. Never resolves the target from the active profile on finish/retry.
const Economy := preload("res://Scripts/RunEconomy.gd")
const Store := preload("res://Scripts/ProfileStore.gd")
var run_id: String
var profile_id: String
var eligible: bool
var binding_error := ""
var _store: Store
var outcome: Dictionary = {}
var result: Dictionary = {}
var solo_game: WeakRef
var _trophy := {}

func _init(store: Store, official: bool) -> void:
	_store = store
	eligible = official
	run_id = Store.new_id()
	if not eligible:
		return
	var binding := store.ensure_active()
	if binding.ok:
		profile_id = binding.id
	else:
		binding_error = binding.error

func finish(earned: int, won: bool) -> void:
	if not outcome.is_empty():
		return
	outcome = {"earned": earned, "percent": Economy.payout_percent(won), "payout": Economy.payout(earned, won)}
	if won and eligible and solo_game != null and not profile_id.is_empty():
		var game = solo_game.get_ref()
		if game != null and game.play_mode == "solo" and Store.Trophies.amount(game.level_id, game.difficulty) > 0:
			_trophy = Store.Trophies.snapshot(game, run_id, 0, profile_id)
	if not profile_id.is_empty():
		retry()

func retry() -> void:
	if profile_id.is_empty() or outcome.is_empty() or result.get("ok", false):
		return
	result = _store.settle(run_id, profile_id, outcome.payout, _trophy)

func solo_trophy_summary() -> Dictionary:
	return _store.local_trophy_summary(profile_id, run_id, 0)
