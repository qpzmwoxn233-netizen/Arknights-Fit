extends RefCounted
## The single tuning table for run earnings and settlement. No RNG or account I/O.
const PER_KILL := {"easy": Vector2i(100, 10), "normal": Vector2i(150, 15), "hard": Vector2i(200, 20)}
const VICTORY_PERCENT := 100
const DEFEAT_PERCENT := 30

static func payout_percent(won: bool) -> int:
	return VICTORY_PERCENT if won else DEFEAT_PERCENT

static func payout(earned: int, won: bool) -> int:
	return earned * payout_percent(won) / 100 # Integer division: floor once on total run earnings.
