class_name HandEval
extends RefCounted

## 7-card hand evaluation, ported from the original Velvet Hold'em
## `src/shared/handEvaluator.ts` (base-15 positional score encoding).

const CAT_NAMES: Array[String] = [
	"高牌", "一对", "两对", "三条", "顺子", "同花", "葫芦", "四条", "同花顺", "皇家同花顺",
]

const RANK_LABELS: Dictionary = {
	2: "2", 3: "3", 4: "4", 5: "5", 6: "6", 7: "7", 8: "8", 9: "9",
	10: "10", 11: "J", 12: "Q", 13: "K", 14: "A",
}

## Card encoding: suit * 13 + (rank - 2).  suit 0=黑桃 1=红心 2=方块 3=梅花
const SUIT_GLYPHS: Array[String] = ["♠", "♥", "♦", "♣"]
const SUIT_NAMES: Array[String] = ["黑桃", "红心", "方块", "梅花"]


static func make_card(suit: int, rank: int) -> int:
	return suit * 13 + (rank - 2)


static func rank_of(card: int) -> int:
	return (card % 13) + 2


static func suit_of(card: int) -> int:
	return card / 13


static func rank_label(rank: int) -> String:
	return RANK_LABELS.get(rank, "?")


static func card_label(card: int) -> String:
	return SUIT_GLYPHS[suit_of(card)] + RANK_LABELS[rank_of(card)]


static func cards_label(cards: Array) -> String:
	var parts: Array[String] = []
	for c in cards:
		parts.append(card_label(int(c)))
	return " ".join(parts)


static func _encode(category: int, tiebreakers: Array) -> int:
	var score := category * 759375  # 15^5
	for i in 5:
		var val := int(tiebreakers[i]) if i < tiebreakers.size() else 0
		score += val * int(pow(15, 4 - i))
	return score


## Evaluates exactly five cards. Returns {category, score, best}.
static func evaluate_five(cards: Array) -> Dictionary:
	var ranks: Array[int] = []
	var suits: Array[int] = []
	for c in cards:
		ranks.append(rank_of(int(c)))
		suits.append(suit_of(int(c)))
	ranks.sort()
	ranks.reverse()

	var is_flush := suits[0] == suits[1] and suits[1] == suits[2] and suits[2] == suits[3] and suits[3] == suits[4]

	var unique: Array[int] = []
	for r in ranks:
		if not unique.has(r):
			unique.append(r)

	var is_straight := false
	var straight_high := 0
	if unique.size() == 5:
		if unique[0] - unique[4] == 4:
			is_straight = true
			straight_high = unique[0]
		elif unique[0] == 14 and unique[1] == 5 and unique[2] == 4 and unique[3] == 3 and unique[4] == 2:
			is_straight = true
			straight_high = 5

	# rank -> count
	var counts: Dictionary = {}
	for r in ranks:
		counts[r] = int(counts.get(r, 0)) + 1

	# groups sorted by count desc, then rank desc
	var groups: Array = []
	for r in counts.keys():
		groups.append([int(r), int(counts[r])])
	groups.sort_custom(func(a, b):
		if a[1] != b[1]:
			return a[1] > b[1]
		return a[0] > b[0])

	var sorted_cards: Array[int] = []
	for c in cards:
		sorted_cards.append(int(c))

	if is_straight and is_flush:
		if straight_high == 14:
			return {"category": 9, "score": _encode(9, []), "best": sorted_cards}
		return {"category": 8, "score": _encode(8, [straight_high]), "best": sorted_cards}

	if groups[0][1] == 4:
		var quad: int = groups[0][0]
		var kicker: int = groups[1][0]
		return {"category": 7, "score": _encode(7, [quad, kicker]), "best": sorted_cards}

	if groups[0][1] == 3 and groups[1][1] == 2:
		return {"category": 6, "score": _encode(6, [groups[0][0], groups[1][0]]), "best": sorted_cards}

	if is_flush:
		return {"category": 5, "score": _encode(5, [ranks[0], ranks[1], ranks[2], ranks[3], ranks[4]]), "best": sorted_cards}

	if is_straight:
		return {"category": 4, "score": _encode(4, [straight_high]), "best": sorted_cards}

	if groups[0][1] == 3:
		var trip: int = groups[0][0]
		var kickers: Array[int] = [groups[1][0], groups[2][0]]
		kickers.sort()
		kickers.reverse()
		return {"category": 3, "score": _encode(3, [trip, kickers[0], kickers[1]]), "best": sorted_cards}

	if groups[0][1] == 2 and groups[1][1] == 2:
		var hi: int = max(groups[0][0], groups[1][0])
		var lo: int = min(groups[0][0], groups[1][0])
		return {"category": 2, "score": _encode(2, [hi, lo, groups[2][0]]), "best": sorted_cards}

	if groups[0][1] == 2:
		var pair: int = groups[0][0]
		var kickers: Array[int] = [groups[1][0], groups[2][0], groups[3][0]]
		kickers.sort()
		kickers.reverse()
		return {"category": 1, "score": _encode(1, [pair, kickers[0], kickers[1], kickers[2]]), "best": sorted_cards}

	return {"category": 0, "score": _encode(0, [ranks[0], ranks[1], ranks[2], ranks[3], ranks[4]]), "best": sorted_cards}


static func _combinations5(cards: Array) -> Array:
	## All 5-card combos from up to 7 cards, as arrays of card ids.
	var out: Array = []
	var n := cards.size()
	if n < 5:
		return out
	for a in range(0, n - 4):
		for b in range(a + 1, n - 3):
			for c in range(b + 1, n - 2):
				for d in range(c + 1, n - 1):
					for e in range(d + 1, n):
						out.append([cards[a], cards[b], cards[c], cards[d], cards[e]])
	return out


## Fast 7-card score used by the bots' Monte-Carlo equity estimate.
## Same base-15 encoding as evaluate_five so scores are directly comparable.
static func score7(cards: Array) -> int:
	var rank_counts := PackedInt32Array()
	rank_counts.resize(15)
	var suit_counts := PackedInt32Array()
	suit_counts.resize(4)
	var suit_masks := PackedInt32Array()
	suit_masks.resize(4)
	var rank_mask := 0
	for c in cards:
		var r := rank_of(int(c))
		var s := suit_of(int(c))
		rank_counts[r] += 1
		suit_counts[s] += 1
		rank_mask |= 1 << (r - 2)
		suit_masks[s] |= 1 << (r - 2)

	# straight flush
	for s in 4:
		if suit_counts[s] >= 5:
			var sf := _straight_high(suit_masks[s])
			if sf > 0:
				return _encode(9 if sf == 14 else 8, [sf] if sf != 14 else [])

	# quads
	for r in range(14, 1, -1):
		if rank_counts[r] == 4:
			var kicker := 0
			for k in range(14, 1, -1):
				if k != r and rank_counts[k] > 0:
					kicker = k
					break
			return _encode(7, [r, kicker])

	# full house
	var trip := 0
	var pair := 0
	for r in range(14, 1, -1):
		if rank_counts[r] >= 3:
			if trip == 0:
				trip = r
			elif pair == 0:
				pair = r
		elif rank_counts[r] == 2 and pair == 0:
			pair = r
	if trip > 0 and pair > 0:
		return _encode(6, [trip, pair])

	# flush
	for s in 4:
		if suit_counts[s] >= 5:
			var top: Array[int] = []
			for r in range(14, 1, -1):
				if suit_masks[s] & (1 << (r - 2)):
					top.append(r)
					if top.size() == 5:
						break
			return _encode(5, top)

	# straight
	var sh := _straight_high(rank_mask)
	if sh > 0:
		return _encode(4, [sh])

	if trip > 0:
		var kickers: Array[int] = []
		for r in range(14, 1, -1):
			if r != trip and rank_counts[r] > 0:
				kickers.append(r)
				if kickers.size() == 2:
					break
		return _encode(3, [trip, kickers[0], kickers[1]])

	if pair > 0:
		var second := 0
		for r in range(14, 1, -1):
			if r != pair and rank_counts[r] >= 2:
				second = r
				break
		if second > 0:
			var third := 0
			for r in range(14, 1, -1):
				if r != pair and r != second and rank_counts[r] > 0:
					third = r
					break
			return _encode(2, [maxi(pair, second), mini(pair, second), third])
		var pk: Array[int] = []
		for r in range(14, 1, -1):
			if r != pair and rank_counts[r] > 0:
				pk.append(r)
				if pk.size() == 3:
					break
		return _encode(1, [pair, pk[0], pk[1], pk[2]])

	var high: Array[int] = []
	for r in range(14, 1, -1):
		if rank_counts[r] > 0:
			high.append(r)
			if high.size() == 5:
				break
	return _encode(0, high)


static func _straight_high(mask: int) -> int:
	for high in range(14, 5, -1):
		var need := 0
		for k in 5:
			need |= 1 << (high - k - 2)
		if (mask & need) == need:
			return high
	var wheel := (1 << 12) | 1 | 2 | 4 | 8
	if (mask & wheel) == wheel:
		return 5
	return 0


## Best five of 5-7 cards. Returns {category, category_name, score, best, best_ids}.
static func evaluate(cards: Array) -> Dictionary:
	if cards.size() < 5:
		return {"category": -1, "category_name": "", "score": -1, "best": []}
	if cards.size() == 5:
		var r := evaluate_five(cards)
		r["category_name"] = CAT_NAMES[r["category"]]
		return r

	var best: Dictionary = {"category": -1, "score": -1, "best": []}
	for combo in _combinations5(cards):
		var ev := evaluate_five(combo)
		if ev["score"] > best["score"]:
			best = ev
	best["category_name"] = CAT_NAMES[best["category"]]
	return best


## Fast comparison score for 5-7 cards (no dict allocation beyond evaluate()).
static func score_of(cards: Array) -> int:
	return evaluate(cards)["score"]
