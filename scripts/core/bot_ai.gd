class_name BotAI
extends RefCounted

## "陪练" opponents. Personalities mirror the original BOT_PERSONALITY_PROFILES:
## equity estimate (Monte Carlo) + pot odds + personality temper.

const PROFILES := {
	"gto_pro": {"label": "GTO 均衡大师", "looseness": 0.0, "aggression": 0.03, "bluff": 0.11, "discipline": 0.96},
	"tag": {"label": "紧凶牌手", "looseness": -0.05, "aggression": 0.07, "bluff": 0.09, "discipline": 0.88},
	"lag": {"label": "松凶压迫", "looseness": 0.06, "aggression": 0.10, "bluff": 0.15, "discipline": 0.78},
	"balanced": {"label": "稳健均衡", "looseness": 0.0, "aggression": 0.02, "bluff": 0.10, "discipline": 0.90},
	"calling_station": {"label": "抓鸡跟注站", "looseness": 0.08, "aggression": -0.07, "bluff": 0.04, "discipline": 0.68},
}

const NAMES := [
	{"name": "陈默", "personality": "gto_pro"},
	{"name": "林澈", "personality": "tag"},
	{"name": "周屿", "personality": "lag"},
	{"name": "苏砚", "personality": "balanced"},
	{"name": "陆沉", "personality": "calling_station"},
	{"name": "沈舟", "personality": "gto_pro"},
	{"name": "顾言", "personality": "tag"},
	{"name": "许嘉", "personality": "lag"},
]


static func profile(name: String) -> Dictionary:
	return PROFILES.get(name, PROFILES["balanced"])


## Chen-style preflop strength, normalised to 0..1.
static func preflop_strength(hole: Array) -> float:
	if hole.size() < 2:
		return 0.2
	var r1 := HandEval.rank_of(int(hole[0]))
	var r2 := HandEval.rank_of(int(hole[1]))
	var high := maxi(r1, r2)
	var low := mini(r1, r2)
	var suited := HandEval.suit_of(int(hole[0])) == HandEval.suit_of(int(hole[1]))
	var gap := high - low

	var score := 0.0
	match high:
		14: score = 10.0
		13: score = 8.0
		12: score = 7.0
		11: score = 6.0
		_: score = float(high) / 2.0
	if gap == 0:
		score = maxf(score * 2.0, 5.0)
	if suited:
		score += 2.0
	if gap > 0:
		if gap == 1:
			score -= 1.0
		elif gap == 2:
			score -= 2.0
		elif gap == 3:
			score -= 4.0
		else:
			score -= 5.0
	if gap <= 1 and high < 12:
		score += 1.0
	return clampf(score / 20.0, 0.02, 1.0)


static func _remaining_deck(known: Array) -> Array:
	var deck: Array = []
	for i in 52:
		if not known.has(i):
			deck.append(i)
	return deck


## Monte-Carlo equity versus `opponents` random hands. 0..1.
static func estimate_equity(hole: Array, board: Array, opponents: int, rng: RandomNumberGenerator, iterations: int = 140) -> float:
	if hole.size() < 2:
		return 0.2
	var opp := clampi(opponents, 1, 5)
	var known: Array = hole.duplicate()
	known.append_array(board)
	var deck := _remaining_deck(known)
	var deck_size := deck.size()
	var my_cards: Array = hole.duplicate()
	var wins := 0.0
	var iters := iterations

	for _i in iters:
		# partial Fisher-Yates: draw only what we need
		var need: int = (5 - board.size()) + opp * 2
		var drawn: Array = []
		for k in need:
			var j := rng.randi_range(k, deck_size - 1)
			var tmp = deck[k]
			deck[k] = deck[j]
			deck[j] = tmp
			drawn.append(deck[k])
		var full_board: Array = board.duplicate()
		var cursor := 0
		while full_board.size() < 5:
			full_board.append(drawn[cursor])
			cursor += 1
		var mine := HandEval.score7(my_cards + full_board)
		var best_other := -1
		for o in opp:
			var oh := [drawn[cursor], drawn[cursor + 1]]
			cursor += 2
			best_other = maxi(best_other, HandEval.score7(oh + full_board))
		if mine > best_other:
			wins += 1.0
		elif mine == best_other:
			wins += 0.5
	return wins / float(iters)


static func decide(state: Dictionary, pid: String, rng: RandomNumberGenerator) -> Dictionary:
	var act := PokerEngine.available_actions(state, pid)
	if act.is_empty():
		return {"action": "", "amount": 0}
	var p := PokerEngine.find_player(state, pid)
	if p.is_empty():
		return {"action": "", "amount": 0}

	var prof := profile(str(p.get("personality", "balanced")))
	var looseness: float = prof["looseness"]
	var aggression: float = prof["aggression"]
	var bluff: float = prof["bluff"]

	var community: Array = state["community"]
	var active := 0
	for other in state["players"]:
		if bool(other["in_hand"]) and not bool(other["folded"]) and str(other["id"]) != pid:
			active += 1
	var strength := 0.0
	var street := str(state["phase"])
	if street == "preflop":
		strength = preflop_strength(p["hole"])
	else:
		strength = estimate_equity(p["hole"], community, mini(active, 4), rng, 120)

	var to_call := int(act["to_call"])
	var pot := int(state["pot"])
	var chips := int(p["chips"])
	var can_raise := bool(act["can_raise"])
	var min_to := int(act["min_raise_to"])
	var max_to := int(act["max_raise_to"])

	var pot_odds := 0.0
	if to_call > 0:
		pot_odds = float(to_call) / float(pot + to_call)
	var commitment := float(to_call) / maxf(1.0, float(chips))
	var stack_bb := float(chips) / float(state["big_blind"])

	# --- strong hands: value raise
	if can_raise and strength > 0.66 - aggression * 0.5 and to_call <= chips:
		var target := _raise_size(pot, to_call, int(act["my_bet"]), min_to, max_to, strength, rng)
		if target > 0:
			return {"action": "raise", "amount": target}

	if not bool(act["can_check"]):
		# facing a bet
		var threshold := pot_odds * (1.0 + looseness) - 0.02
		if strength < threshold:
			# cheap look with a playable hand
			if commitment < 0.06 and strength > pot_odds * 0.8 and rng.randf() < 0.5:
				return {"action": "call", "amount": 0}
			return {"action": "fold", "amount": 0}
		if can_raise and strength > 0.80 and rng.randf() < 0.35 + aggression:
			var target2 := _raise_size(pot, to_call, int(act["my_bet"]), min_to, max_to, strength, rng)
			if target2 > 0:
				return {"action": "raise", "amount": target2}
		return {"action": "call", "amount": 0}

	# --- no bet to us: check, bet for value or bluff
	if can_raise and chips > 0:
		var value_bet := strength > 0.62 + aggression
		var bluff_ok := rng.randf() < bluff and active <= 2 and street != "preflop"
		if value_bet or bluff_ok:
			var frac := 0.55 if value_bet else 0.45
			var target3 := clampi(int(act["my_bet"]) + int(float(pot) * frac), min_to, max_to)
			if stack_bb < 8.0 and strength > 0.75:
				target3 = max_to
			return {"action": "raise", "amount": target3}
	return {"action": "check", "amount": 0}


static func _raise_size(pot: int, to_call: int, my_bet: int, min_to: int, max_to: int, strength: float, rng: RandomNumberGenerator) -> int:
	var base := pot + to_call
	var frac := 0.55 + rng.randf() * 0.35
	if strength > 0.85:
		frac += 0.3
	var target := my_bet + to_call + int(float(base) * frac)
	target = clampi(target, min_to, max_to)
	if target >= max_to - 1 and strength < 0.9 and rng.randf() < 0.5:
		target = maxi(min_to, max_to - int(float(max_to) * 0.15))
	return target
