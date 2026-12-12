class_name PokerEngine
extends RefCounted

## No-Limit Texas Hold'em table engine.
## Faithful port of the original Velvet Hold'em `src/shared/pokerEngine.ts`:
## same blinds, same min-raise / short all-in reopening rules (TDA 47),
## same side-pot tiering, same showdown odd-chip ordering (clockwise from the dealer).

const STARTING_CHIPS := 2000
const DEFAULT_SMALL_BLIND := 10
const DEFAULT_BIG_BLIND := 20
const DEFAULT_TURN_TIMEOUT := 30.0
const MAX_SEATS := 8
const AUTO_NEXT_HAND_SEC := 6.0
const MAX_LOG := 160
const MAX_HISTORY := 30

const PHASES: Array[String] = ["waiting", "preflop", "flop", "turn", "river", "showdown"]
const STREET_LABELS: Dictionary = {
	"waiting": "等待开局",
	"preflop": "翻牌前",
	"flop": "翻牌圈",
	"turn": "转牌圈",
	"river": "河牌圈",
	"showdown": "摊牌结算",
}

const ACTION_LABELS: Dictionary = {
	"fold": "弃牌", "check": "让牌", "call": "跟注", "bet": "下注", "raise": "加注", "allin": "全下",
}


static func now_sec() -> float:
	return Time.get_unix_time_from_system()


# ---------------------------------------------------------------------------
# Table / players
# ---------------------------------------------------------------------------

static func create_table(opts: Dictionary = {}) -> Dictionary:
	var sb := int(opts.get("small_blind", DEFAULT_SMALL_BLIND))
	var bb := int(opts.get("big_blind", DEFAULT_BIG_BLIND))
	return {
		"room_id": str(opts.get("room_id", "VELVET")),
		"host_id": str(opts.get("host_id", "")),
		"phase": "waiting",
		"hand_number": 0,
		"small_blind": sb,
		"big_blind": bb,
		"starting_chips": int(opts.get("starting_chips", STARTING_CHIPS)),
		"table_mode": str(opts.get("table_mode", "cash")),   # cash | sns
		"allow_rebuy": bool(opts.get("allow_rebuy", true)),
		"dealer_seat": -1,
		"sb_seat": -1,
		"bb_seat": -1,
		"current_bet": 0,
		"last_full_bet": 0,
		"min_raise": bb,
		"raise_locked": [],
		"pot": 0,
		"deck": [],
		"community": [],
		"burned": [],
		"current_turn": "",
		"turn_deadline": 0.0,
		"turn_timeout": float(opts.get("turn_timeout", DEFAULT_TURN_TIMEOUT)),
		"players": [],
		"winners": [],
		"log": [],
		"history": [],
		"next_hand_at": 0.0,
		"all_in_runout": false,
		"last_action": {},
		"showdown_cards": {},
		# SNG (淘汰赛) settings
		"sns_level": 1,
		"sns_hands_since_raise": 0,
		"sns_rounds_per_player": int(opts.get("sns_rounds_per_player", 3)),
		"sns_raise_multiplier": float(opts.get("sns_raise_multiplier", 1.3)),
		# runtime stats
		"session_started": now_sec(),
	}


static func create_player(id: String, name: String, seat: int, is_bot: bool, opts: Dictionary = {}) -> Dictionary:
	return {
		"id": id,
		"name": name,
		"seat": seat,
		"is_bot": is_bot,
		"connected": true,
		"chips": int(opts.get("chips", STARTING_CHIPS)),
		"hole": [],
		"in_hand": false,
		"folded": false,
		"all_in": false,
		"revealed": false,
		"current_bet": 0,
		"total_contributed": 0,
		"acted": false,
		"last_action": "",
		"win_delta": 0,
		"personality": str(opts.get("personality", "balanced")),
		"hands_played": 0,
		"hands_won": 0,
		"vpip": 0,
		"afk_strikes": 0,
		"timeouts": 0,
	}


static func get_sorted_players(state: Dictionary) -> Array:
	var ps: Array = state["players"].duplicate()
	ps.sort_custom(func(a, b): return int(a["seat"]) < int(b["seat"]))
	return ps


static func find_player(state: Dictionary, pid: String) -> Dictionary:
	for p in state["players"]:
		if str(p["id"]) == pid:
			return p
	return {}


static func find_player_by_seat(state: Dictionary, seat: int) -> Dictionary:
	for p in state["players"]:
		if int(p["seat"]) == seat:
			return p
	return {}


static func occupied_seats(state: Dictionary) -> Array[int]:
	var out: Array[int] = []
	for p in state["players"]:
		out.append(int(p["seat"]))
	out.sort()
	return out


static func first_free_seat(state: Dictionary) -> int:
	var used := occupied_seats(state)
	for i in MAX_SEATS:
		if not used.has(i):
			return i
	return -1


static func add_player(state: Dictionary, pid: String, pname: String, is_bot: bool, opts: Dictionary = {}) -> Dictionary:
	if state["players"].size() >= MAX_SEATS:
		return {"ok": false, "error": "牌桌已满"}
	if not find_player(state, pid).is_empty():
		return {"ok": false, "error": "已在牌桌上"}
	var seat := int(opts.get("seat", -1))
	if seat < 0 or seat >= MAX_SEATS or not find_player_by_seat(state, seat).is_empty():
		seat = first_free_seat(state)
	if seat < 0:
		return {"ok": false, "error": "没有空座"}
	var chips := int(opts.get("chips", state["starting_chips"]))
	var p := create_player(pid, pname, seat, is_bot, {"chips": chips, "personality": opts.get("personality", "balanced")})
	state["players"].append(p)
	_push_log(state, "%s 入座（%d 号位）" % [pname, seat + 1])
	return {"ok": true, "seat": seat, "player": p}


static func remove_player(state: Dictionary, pid: String) -> void:
	var players: Array = state["players"]
	var index := -1
	for i in players.size():
		if str(players[i]["id"]) == pid:
			index = i
			break
	if index < 0:
		return
	var p: Dictionary = players[index]
	var was_turn := str(state["current_turn"]) == pid
	var mid_hand: bool = state["phase"] != "waiting" and state["phase"] != "showdown" and bool(p["in_hand"]) and not bool(p["folded"])
	_push_log(state, ("%s 离座，视为弃牌" % p["name"]) if mid_hand else ("%s 离座" % p["name"]))
	if mid_hand:
		p["folded"] = true
		p["in_hand"] = false
	players.remove_at(index)
	if was_turn:
		_advance_after_action(state, int(p["seat"]))


static func rebuy_player(state: Dictionary, pid: String, amount: int) -> bool:
	var p := find_player(state, pid)
	if p.is_empty():
		return false
	if state["table_mode"] == "sns":
		return false
	p["chips"] = int(p["chips"]) + amount
	_push_log(state, "%s 补码 %d" % [p["name"], amount])
	return true


static func can_start_hand(state: Dictionary) -> bool:
	var n := 0
	for p in state["players"]:
		if int(p["chips"]) > 0 and bool(p["connected"]):
			n += 1
	return n >= 2


# ---------------------------------------------------------------------------
# Hand lifecycle
# ---------------------------------------------------------------------------

static func _make_deck(rng: RandomNumberGenerator) -> Array:
	var deck: Array = []
	for i in 52:
		deck.append(i)
	for i in range(51, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = deck[i]
		deck[i] = deck[j]
		deck[j] = tmp
	return deck


static func start_hand(state: Dictionary, rng: RandomNumberGenerator, forced_deck: Array = []) -> Dictionary:
	var eligible: Array = []
	for p in get_sorted_players(state):
		if int(p["chips"]) > 0 and bool(p["connected"]):
			eligible.append(p)
	if eligible.size() < 2:
		return {"ok": false, "error": "至少需要 2 名有筹码的玩家"}

	if state["table_mode"] == "sns":
		_apply_sns_escalation(state, eligible.size())

	state["hand_number"] = int(state["hand_number"]) + 1
	state["phase"] = "preflop"
	state["all_in_runout"] = false
	state["next_hand_at"] = 0.0
	state["pot"] = 0
	state["current_bet"] = 0
	state["last_full_bet"] = int(state["big_blind"])
	state["min_raise"] = int(state["big_blind"])
	state["raise_locked"] = []
	state["community"] = []
	state["burned"] = []
	state["winners"] = []
	state["showdown_cards"] = {}
	state["last_action"] = {}
	state["deck"] = forced_deck.duplicate() if forced_deck.size() == 52 else _make_deck(rng)

	for p in state["players"]:
		p["hole"] = []
		p["in_hand"] = int(p["chips"]) > 0
		p["folded"] = not bool(p["in_hand"])
		p["all_in"] = false
		p["revealed"] = false
		p["current_bet"] = 0
		p["total_contributed"] = 0
		p["acted"] = false
		p["last_action"] = ""
		p["win_delta"] = 0
		if bool(p["in_hand"]):
			p["hands_played"] = int(p["hands_played"]) + 1

	# --- dealer / blinds rotation, clockwise (increasing seat index)
	var in_hand_seats: Array[int] = []
	for p in get_sorted_players(state):
		if bool(p["in_hand"]):
			in_hand_seats.append(int(p["seat"]))

	var dealer_seat: int
	if int(state["dealer_seat"]) < 0:
		dealer_seat = in_hand_seats[0]
	else:
		dealer_seat = _next_seat_in(state, int(state["dealer_seat"]), in_hand_seats)

	var sb_seat: int
	var bb_seat: int
	if in_hand_seats.size() == 2:
		sb_seat = dealer_seat
		bb_seat = _next_seat_in(state, dealer_seat, in_hand_seats)
	else:
		sb_seat = _next_seat_in(state, dealer_seat, in_hand_seats)
		bb_seat = _next_seat_in(state, sb_seat, in_hand_seats)

	state["dealer_seat"] = dealer_seat
	state["sb_seat"] = sb_seat
	state["bb_seat"] = bb_seat

	var sb_player := find_player_by_seat(state, sb_seat)
	var bb_player := find_player_by_seat(state, bb_seat)
	_post_blind(state, sb_player, int(state["small_blind"]), "小盲")
	_post_blind(state, bb_player, int(state["big_blind"]), "大盲")

	# Official No-Limit Hold'em: multi-way opening call stays the full big blind even if the BB is short all-in.
	if in_hand_seats.size() == 2:
		state["current_bet"] = maxi(int(sb_player["current_bet"]), int(bb_player["current_bet"]))
	else:
		state["current_bet"] = int(state["big_blind"])
	state["last_full_bet"] = int(state["current_bet"])

	# --- deal two hole cards each, starting from the small blind
	var deal_order: Array = []
	var sb_idx := in_hand_seats.find(sb_seat)
	var ordered: Array = []
	for seat in in_hand_seats:
		ordered.append(find_player_by_seat(state, seat))
	if sb_idx >= 0:
		deal_order = ordered.slice(sb_idx) + ordered.slice(0, sb_idx)
	else:
		deal_order = ordered

	for round_i in 2:
		for p in deal_order:
			var deck: Array = state["deck"]
			var card = deck.pop_back()
			p["hole"].append(card)

	_push_log(state, "第 %d 局开始 · 盲注 %d/%d" % [int(state["hand_number"]), int(state["small_blind"]), int(state["big_blind"])])

	# --- first actor preflop: heads-up SB (dealer) starts, multi-way the player left of BB
	var first: Dictionary
	if in_hand_seats.size() == 2:
		first = sb_player
	else:
		first = _next_player_from(state, bb_seat, func(p): return bool(p["in_hand"]) and not bool(p["folded"]) and not bool(p["all_in"]))

	var able := _count_able_to_act(state)
	if not first.is_empty() and not bool(first["all_in"]) and able >= 2:
		_set_turn(state, str(first["id"]))
	elif not first.is_empty() and not bool(first["all_in"]) and int(first["current_bet"]) < int(state["current_bet"]):
		_set_turn(state, str(first["id"]))
	else:
		_run_out_to_showdown(state)

	return {"ok": true}


static func _apply_sns_escalation(state: Dictionary, active: int) -> void:
	var every := maxi(1, int(state["sns_rounds_per_player"]) * active)
	if int(state["sns_hands_since_raise"]) >= every and int(state["hand_number"]) > 0:
		var mult := float(state["sns_raise_multiplier"])
		state["small_blind"] = maxi(1, int(round(int(state["small_blind"]) * mult)))
		state["big_blind"] = maxi(2, int(round(int(state["big_blind"]) * mult)))
		state["sns_hands_since_raise"] = 0
		state["sns_level"] = int(state["sns_level"]) + 1
		_push_log(state, "—— 第 %d 级盲注 → %d/%d ——" % [int(state["sns_level"]), int(state["small_blind"]), int(state["big_blind"])])
	state["sns_hands_since_raise"] = int(state["sns_hands_since_raise"]) + 1


static func _post_blind(state: Dictionary, player: Dictionary, amount: int, label: String) -> void:
	var actual: int = mini(int(player["chips"]), amount)
	player["chips"] = int(player["chips"]) - actual
	player["current_bet"] = int(player["current_bet"]) + actual
	player["total_contributed"] = int(player["total_contributed"]) + actual
	state["pot"] = int(state["pot"]) + actual
	if int(player["chips"]) == 0:
		player["all_in"] = true
		player["last_action"] = "%s全下 %d" % [label, actual]
	else:
		player["last_action"] = "%s %d" % [label, actual]
	_record(state, str(player["id"]), str(player["name"]), "%s %d" % [label, actual], actual, now_sec())


static func _next_seat_in(state: Dictionary, from_seat: int, seats: Array[int]) -> int:
	## Next occupied seat clockwise (wrapping) among `seats`, excluding `from_seat` unless it is the only one.
	if seats.is_empty():
		return from_seat
	var ordered := seats.duplicate()
	ordered.sort()
	for offset in range(1, MAX_SEATS + 1):
		var candidate := (from_seat + offset) % MAX_SEATS
		if ordered.has(candidate):
			return candidate
	return ordered[0]


static func _next_player_from(state: Dictionary, from_seat: int, predicate: Callable) -> Dictionary:
	for offset in range(1, MAX_SEATS + 1):
		var seat := (from_seat + offset) % MAX_SEATS
		var p := find_player_by_seat(state, seat)
		if not p.is_empty() and predicate.call(p):
			return p
	return {}


static func _distance_from_dealer(state: Dictionary, seat: int) -> int:
	var span := MAX_SEATS
	var d := ((seat - int(state["dealer_seat"]) - 1) % span + span) % span
	return d


# ---------------------------------------------------------------------------
# Actions
# ---------------------------------------------------------------------------

static func available_actions(state: Dictionary, pid: String) -> Dictionary:
	if state["phase"] in ["waiting", "showdown"] or bool(state["all_in_runout"]):
		return {}
	if str(state["current_turn"]) != pid:
		return {}
	var p := find_player(state, pid)
	if p.is_empty() or not bool(p["in_hand"]) or bool(p["folded"]) or bool(p["all_in"]):
		return {}

	var to_call: int = maxi(0, int(state["current_bet"]) - int(p["current_bet"]))
	var can_check := to_call == 0
	var can_call := to_call > 0
	var call_amount: int = mini(to_call, int(p["chips"]))

	var max_total: int = int(p["current_bet"]) + int(p["chips"])
	var is_opening := int(state["current_bet"]) == 0
	var locked: bool = (state["raise_locked"] as Array).has(pid)
	var min_raise_to: int = mini(
		max_total,
		int(state["big_blind"]) if is_opening else int(state["current_bet"]) + int(state["min_raise"])
	)
	var can_raise := not locked and max_total > int(state["current_bet"])

	return {
		"can_fold": true,
		"can_check": can_check,
		"can_call": can_call,
		"call_amount": call_amount,
		"to_call": to_call,
		"can_raise": can_raise,
		"is_opening": is_opening,
		"min_raise_to": min_raise_to,
		"max_raise_to": max_total,
		"pot": int(state["pot"]),
		"current_bet": int(state["current_bet"]),
		"my_bet": int(p["current_bet"]),
		"my_chips": int(p["chips"]),
	}


static func apply_action(state: Dictionary, pid: String, action: String, amount: int = 0) -> Dictionary:
	var avail := available_actions(state, pid)
	if avail.is_empty():
		return {"ok": false, "error": "当前不是你的行动回合"}
	var p := find_player(state, pid)
	var now := now_sec()

	match action:
		"fold":
			p["folded"] = true
			p["acted"] = true
			p["last_action"] = "弃牌"
			_push_log(state, "%s 弃牌" % p["name"])
			_record(state, pid, str(p["name"]), "弃牌", 0, now)

		"check":
			if not bool(avail["can_check"]):
				return {"ok": false, "error": "当前需要跟注或弃牌"}
			p["acted"] = true
			p["last_action"] = "让牌"
			_push_log(state, "%s 让牌" % p["name"])
			_record(state, pid, str(p["name"]), "让牌", 0, now)

		"call":
			if not bool(avail["can_call"]):
				p["acted"] = true
				p["last_action"] = "让牌"
				_push_log(state, "%s 让牌" % p["name"])
				_record(state, pid, str(p["name"]), "让牌", 0, now)
			else:
				var paid: int = int(avail["call_amount"])
				p["chips"] = int(p["chips"]) - paid
				p["current_bet"] = int(p["current_bet"]) + paid
				p["total_contributed"] = int(p["total_contributed"]) + paid
				state["pot"] = int(state["pot"]) + paid
				p["acted"] = true
				if int(p["chips"]) == 0:
					p["all_in"] = true
					p["last_action"] = "全下 %d" % int(p["current_bet"])
					_push_log(state, "%s 跟注全下 %d" % [p["name"], paid])
				else:
					p["last_action"] = "跟注 %d" % paid
					_push_log(state, "%s 跟注 %d" % [p["name"], paid])
				_record(state, pid, str(p["name"]), str(p["last_action"]), paid, now, "allin" if bool(p["all_in"]) else "call")

		"raise", "bet":
			if not bool(avail["can_raise"]):
				return {"ok": false, "error": "当前筹码不足以加注"}
			var target: int = int(amount) if amount > 0 else int(avail["min_raise_to"])
			var clamped: int = clampi(target, int(avail["min_raise_to"]), int(avail["max_raise_to"]))
			var added: int = clamped - int(p["current_bet"])
			if added <= 0:
				return {"ok": false, "error": "加注金额无效"}

			var prev_bet := int(state["current_bet"])
			var opening := prev_bet == 0
			var delta_full: int = clamped - int(state["last_full_bet"])
			var is_full: bool = (clamped >= int(state["big_blind"])) if opening else (delta_full >= int(state["min_raise"]))

			p["chips"] = int(p["chips"]) - added
			p["current_bet"] = clamped
			p["total_contributed"] = int(p["total_contributed"]) + added
			state["pot"] = int(state["pot"]) + added
			p["acted"] = true

			if clamped > prev_bet:
				state["current_bet"] = clamped
				if is_full:
					state["min_raise"] = maxi(int(state["big_blind"]), clamped) if opening else delta_full
					state["last_full_bet"] = clamped
					state["raise_locked"] = []
					for other in state["players"]:
						if str(other["id"]) != pid and bool(other["in_hand"]) and not bool(other["folded"]) and not bool(other["all_in"]):
							other["acted"] = false
				else:
					# TDA 47: a short all-in raise neither lowers the min raise nor reopens the action
					for other in state["players"]:
						if (str(other["id"]) != pid and bool(other["in_hand"]) and not bool(other["folded"])
								and not bool(other["all_in"]) and bool(other["acted"])
								and not (state["raise_locked"] as Array).has(str(other["id"]))):
							(state["raise_locked"] as Array).append(str(other["id"]))

			if int(p["chips"]) == 0:
				p["all_in"] = true
				p["last_action"] = "全下 %d" % clamped
				_push_log(state, "%s 全下至 %d" % [p["name"], clamped])
			elif opening:
				p["last_action"] = "下注 %d" % clamped
				_push_log(state, "%s 下注 %d" % [p["name"], clamped])
			else:
				p["last_action"] = "加注至 %d" % clamped
				_push_log(state, "%s 加注至 %d" % [p["name"], clamped])
			var type := "allin" if bool(p["all_in"]) else ("bet" if opening else "raise")
			_record(state, pid, str(p["name"]), str(p["last_action"]), added, now, type)
		_:
			return {"ok": false, "error": "未知操作"}

	state["last_action"] = {"pid": pid, "name": p["name"], "action": action, "label": p["last_action"], "at": now}
	return _advance_after_action(state, int(p["seat"]))


static func _count_non_folded(state: Dictionary) -> int:
	var n := 0
	for p in state["players"]:
		if bool(p["in_hand"]) and not bool(p["folded"]):
			n += 1
	return n


static func _count_able_to_act(state: Dictionary) -> int:
	var n := 0
	for p in state["players"]:
		if bool(p["in_hand"]) and not bool(p["folded"]) and not bool(p["all_in"]):
			n += 1
	return n


static func _set_turn(state: Dictionary, pid: String, now: float = -1.0) -> void:
	var t := now if now >= 0.0 else now_sec()
	state["current_turn"] = pid
	state["turn_deadline"] = t + float(state["turn_timeout"])
	state["all_in_runout"] = false


static func _advance_after_action(state: Dictionary, last_seat: int) -> Dictionary:
	if _count_non_folded(state) <= 1:
		return _resolve_fold_win(state)

	var pending: Array = []
	for p in state["players"]:
		if bool(p["in_hand"]) and not bool(p["folded"]) and not bool(p["all_in"]):
			if not bool(p["acted"]) or int(p["current_bet"]) < int(state["current_bet"]):
				pending.append(p)

	if pending.size() > 0:
		var next := _next_player_from(state, last_seat, func(p):
			return (bool(p["in_hand"]) and not bool(p["folded"]) and not bool(p["all_in"])
				and (not bool(p["acted"]) or int(p["current_bet"]) < int(state["current_bet"]))))
		if not next.is_empty():
			_set_turn(state, str(next["id"]))
			return {"ok": true, "hand_finished": false}

	var able := _count_able_to_act(state)
	if able < 2:
		_run_out_to_showdown(state)
		return {"ok": true, "hand_finished": true}

	_advance_street(state)
	return {"ok": true, "hand_finished": state["phase"] == "showdown"}


static func _reset_street_bets(state: Dictionary) -> void:
	for p in state["players"]:
		p["current_bet"] = 0
		p["acted"] = false
		if bool(p["in_hand"]) and not bool(p["folded"]) and not bool(p["all_in"]):
			p["last_action"] = ""
	state["current_bet"] = 0
	state["last_full_bet"] = 0
	state["min_raise"] = int(state["big_blind"])
	state["raise_locked"] = []


static func _deal_community(state: Dictionary, count: int) -> void:
	# burn one, then deal
	var deck: Array = state["deck"]
	if deck.size() > 0:
		state["burned"].append(deck.pop_back())
	for i in count:
		if deck.size() > 0:
			(state["community"] as Array).append(deck.pop_back())


static func _advance_street(state: Dictionary) -> void:
	_reset_street_bets(state)
	match str(state["phase"]):
		"preflop":
			state["phase"] = "flop"
			_deal_community(state, 3)
			_push_log(state, "发出翻牌")
		"flop":
			state["phase"] = "turn"
			_deal_community(state, 1)
			_push_log(state, "发出转牌")
		"turn":
			state["phase"] = "river"
			_deal_community(state, 1)
			_push_log(state, "发出河牌")
		"river":
			_resolve_showdown(state)
			return

	var first := _next_player_from(state, int(state["dealer_seat"]), func(p):
		return bool(p["in_hand"]) and not bool(p["folded"]) and not bool(p["all_in"]))
	if first.is_empty() or _count_able_to_act(state) < 2:
		_run_out_to_showdown(state)
	else:
		_set_turn(state, str(first["id"]))


static func _run_out_to_showdown(state: Dictionary) -> void:
	state["all_in_runout"] = true
	state["current_turn"] = ""
	state["turn_deadline"] = 0.0
	if (state["community"] as Array).is_empty():
		_deal_community(state, 3)
	while (state["community"] as Array).size() < 5:
		_deal_community(state, 1)
	_resolve_showdown(state)


static func _resolve_fold_win(state: Dictionary) -> Dictionary:
	var winner: Dictionary = {}
	for p in state["players"]:
		if bool(p["in_hand"]) and not bool(p["folded"]):
			winner = p
			break
	var amount := int(state["pot"])
	state["pot_total"] = amount
	state["pot"] = 0
	state["phase"] = "showdown"
	state["all_in_runout"] = false
	state["current_turn"] = ""
	state["next_hand_at"] = now_sec() + AUTO_NEXT_HAND_SEC
	if not winner.is_empty():
		winner["chips"] = int(winner["chips"]) + amount
		winner["win_delta"] = amount - int(winner["total_contributed"])
		winner["hands_won"] = int(winner["hands_won"]) + 1
		state["winners"] = [{
			"player_id": str(winner["id"]),
			"player_name": str(winner["name"]),
			"amount": amount,
			"hand_name": "无人跟注",
			"net_change": int(winner["win_delta"]),
			"best_cards": [],
		}]
		_push_log(state, "%s 收下底池 %d" % [winner["name"], amount])
	_archive_hand(state)
	return {"ok": true, "hand_finished": true}


static func _resolve_showdown(state: Dictionary) -> void:
	state["phase"] = "showdown"
	state["current_turn"] = ""
	state["turn_deadline"] = 0.0
	state["all_in_runout"] = false

	var contenders: Array = []
	for p in state["players"]:
		if bool(p["in_hand"]) and not bool(p["folded"]):
			contenders.append(p)

	var evals: Dictionary = {}
	var showdown: Dictionary = {}
	for p in contenders:
		var cards: Array = (p["hole"] as Array) + state["community"]
		var ev := HandEval.evaluate(cards)
		evals[str(p["id"])] = ev
		showdown[str(p["id"])] = (p["hole"] as Array).duplicate()
		p["revealed"] = true
	state["showdown_cards"] = showdown

	var pots := compute_side_pots(state)
	var total_pot := int(state["pot"])
	var winnings: Dictionary = {}
	for pot in pots:
		var eligible: Array = []
		for pid in pot["eligible_player_ids"]:
			eligible.append(pid)
		if eligible.is_empty():
			continue
		var best_score := -1
		for pid in eligible:
			best_score = maxi(best_score, int(evals[pid]["score"]))
		var winners: Array = []
		for pid in eligible:
			if int(evals[pid]["score"]) == best_score:
				winners.append(pid)
		winners.sort_custom(func(a, b): return _distance_from_dealer(state, int(find_player(state, a)["seat"])) < _distance_from_dealer(state, int(find_player(state, b)["seat"])))
		var share: int = int(pot["amount"]) / winners.size()
		var remainder: int = int(pot["amount"]) - share * winners.size()
		state["pot"] = int(state["pot"]) - int(pot["amount"])
		for i in winners.size():
			var pid: String = winners[i]
			var give := share + (1 if i < remainder else 0)
			winnings[pid] = int(winnings.get(pid, 0)) + give

	var winner_list: Array = []
	for p in contenders:
		var pid := str(p["id"])
		var won := int(winnings.get(pid, 0))
		if won > 0:
			p["chips"] = int(p["chips"]) + won
			p["win_delta"] = won - int(p["total_contributed"])
			p["hands_won"] = int(p["hands_won"]) + 1
			winner_list.append({
				"player_id": pid,
				"player_name": str(p["name"]),
				"amount": won,
				"hand_name": str(evals[pid]["category_name"]),
				"net_change": int(p["win_delta"]),
				"best_cards": evals[pid]["best"],
			})
			_push_log(state, "%s 以【%s】赢得 %d" % [p["name"], evals[pid]["category_name"], won])

	if winner_list.size() > 1:
		winner_list = winners_front(state, winner_list)
	state["winners"] = winner_list
	state["pot"] = 0
	state["pot_total"] = total_pot
	state["next_hand_at"] = now_sec() + AUTO_NEXT_HAND_SEC
	_archive_hand(state)


static func winners_front(state: Dictionary, list: Array) -> Array:
	## Larger pots first, then clockwise from the dealer (matches the original ledger order).
	var sorted := list.duplicate()
	sorted.sort_custom(func(a, b):
		if int(a["amount"]) != int(b["amount"]):
			return int(a["amount"]) > int(b["amount"])
		var pa := find_player(state, str(a["player_id"]))
		var pb := find_player(state, str(b["player_id"]))
		return _distance_from_dealer(state, int(pa["seat"])) < _distance_from_dealer(state, int(pb["seat"])))
	return sorted


static func compute_side_pots(state: Dictionary) -> Array:
	if int(state["pot"]) <= 0:
		return []
	var contenders: Array = []
	for p in state["players"]:
		if bool(p["in_hand"]) and not bool(p["folded"]):
			contenders.append(p)
	if contenders.is_empty():
		return []

	var levels: Array[int] = []
	for p in state["players"]:
		if int(p["total_contributed"]) > 0 and not levels.has(int(p["total_contributed"])):
			levels.append(int(p["total_contributed"]))
	levels.sort()

	var tiers: Array = []
	var prev := 0
	for level in levels:
		var slice_amount := 0
		for p in state["players"]:
			slice_amount += maxi(0, mini(int(p["total_contributed"]), level) - prev)
		prev = level
		if slice_amount <= 0:
			continue
		var eligible: Array = []
		for p in contenders:
			if int(p["total_contributed"]) >= level:
				eligible.append(str(p["id"]))
		if eligible.is_empty():
			var max_c := 0
			for p in contenders:
				max_c = maxi(max_c, int(p["total_contributed"]))
			for p in contenders:
				if int(p["total_contributed"]) == max_c:
					eligible.append(str(p["id"]))
		eligible.sort()
		if tiers.size() > 0 and tiers[-1]["eligible_player_ids"] == eligible:
			tiers[-1]["amount"] = int(tiers[-1]["amount"]) + slice_amount
		else:
			tiers.append({"amount": slice_amount, "eligible_player_ids": eligible})

	for i in tiers.size():
		tiers[i]["is_main"] = i == 0
	return tiers


# ---------------------------------------------------------------------------
# Logging / history
# ---------------------------------------------------------------------------

static func _record(state: Dictionary, pid: String, pname: String, label: String, added: int, at: float, kind: String = "") -> void:
	var entry := {
		"pid": pid, "name": pname, "label": label, "amount": added,
		"pot_after": int(state["pot"]), "street": str(state["phase"]), "at": at,
	}
	if kind != "":
		entry["kind"] = kind
	state["log"].append(entry)
	if (state["log"] as Array).size() > MAX_LOG:
		state["log"].pop_front()


static func _push_log(state: Dictionary, text: String) -> void:
	(state["log"] as Array).append({"text": text, "street": str(state["phase"]), "at": now_sec()})
	if (state["log"] as Array).size() > MAX_LOG:
		(state["log"] as Array).pop_front()


static func _archive_hand(state: Dictionary) -> void:
	var players_snapshot: Array = []
	for p in get_sorted_players(state):
		players_snapshot.append({
			"id": str(p["id"]), "name": str(p["name"]), "seat": int(p["seat"]),
			"chips": int(p["chips"]), "net_change": int(p["win_delta"]),
			"folded": bool(p["folded"]), "all_in": bool(p["all_in"]),
			"hole": (p["hole"] as Array).duplicate() if bool(p["revealed"]) else [],
		})
	var rec := {
		"hand_number": int(state["hand_number"]),
		"timestamp": now_sec(),
		"small_blind": int(state["small_blind"]),
		"big_blind": int(state["big_blind"]),
		"pot": int(state.get("pot_total", 0)),
		"dealer_seat": int(state["dealer_seat"]),
		"board": (state["community"] as Array).duplicate(),
		"winners": (state["winners"] as Array).duplicate(true),
		"players": players_snapshot,
	}
	(state["history"] as Array).append(rec)
	if (state["history"] as Array).size() > MAX_HISTORY:
		(state["history"] as Array).pop_front()


# ---------------------------------------------------------------------------
# View sanitisation (opponents' hole cards stay hidden) — used by the client too
# ---------------------------------------------------------------------------

## Same maths as available_actions(), computed from a sanitized client view
## (online clients never hold the authoritative table state).
static func available_actions_view(v: Dictionary, pid: String) -> Dictionary:
	var phase := str(v.get("phase", "waiting"))
	if phase == "waiting" or phase == "showdown" or bool(v.get("all_in_runout", false)):
		return {}
	if str(v.get("current_turn", "")) != pid:
		return {}
	var me: Dictionary = {}
	for p in v.get("players", []):
		if str(p["id"]) == pid:
			me = p
	if me.is_empty() or not bool(me.get("in_hand", false)) or bool(me.get("folded", false)) or bool(me.get("all_in", false)):
		return {}
	var current_bet := int(v.get("current_bet", 0))
	var my_bet := int(me.get("current_bet", 0))
	var chips := int(me.get("chips", 0))
	var big_blind := int(v.get("big_blind", 20))
	var min_raise := int(v.get("min_raise", big_blind))
	var to_call: int = maxi(0, current_bet - my_bet)
	var max_total: int = my_bet + chips
	var opening := current_bet == 0
	var locked: bool = (v.get("raise_locked", []) as Array).has(pid)
	return {
		"can_fold": true,
		"can_check": to_call == 0,
		"can_call": to_call > 0,
		"call_amount": mini(to_call, chips),
		"to_call": to_call,
		"can_raise": (not locked) and max_total > current_bet,
		"is_opening": opening,
		"min_raise_to": mini(max_total, big_blind if opening else current_bet + min_raise),
		"max_raise_to": max_total,
		"pot": int(v.get("pot", 0)),
		"current_bet": current_bet,
		"my_bet": my_bet,
		"my_chips": chips,
	}


static func sanitize(state: Dictionary, viewer_id: String) -> Dictionary:
	var show_all: bool = (state["phase"] == "showdown" or bool(state["all_in_runout"])) and _count_non_folded(state) >= 2
	var players_out: Array = []
	for p in get_sorted_players(state):
		var is_self := str(p["id"]) == viewer_id
		var reveal: bool = is_self or bool(p["revealed"]) or (show_all and bool(p["in_hand"]) and not bool(p["folded"]))
		var hole: Array = (p["hole"] as Array).duplicate() if (reveal and (p["hole"] as Array).size() > 0) else []
		players_out.append({
			"id": str(p["id"]), "name": str(p["name"]), "seat": int(p["seat"]),
			"is_bot": bool(p["is_bot"]), "connected": bool(p["connected"]),
			"chips": int(p["chips"]), "hole": hole,
			"card_count": (p["hole"] as Array).size(),
			"in_hand": bool(p["in_hand"]), "folded": bool(p["folded"]),
			"all_in": bool(p["all_in"]), "revealed": bool(p["revealed"]) or reveal,
			"current_bet": int(p["current_bet"]),
			"total_contributed": int(p["total_contributed"]),
			"last_action": str(p["last_action"]),
			"win_delta": int(p["win_delta"]),
			"personality": str(p["personality"]),
			"hands_played": int(p["hands_played"]),
			"hands_won": int(p["hands_won"]),
			"eliminated": str(state["table_mode"]) == "sns" and int(p["chips"]) <= 0,
		})

	return {
		"room_id": str(state["room_id"]),
		"host_id": str(state["host_id"]),
		"phase": str(state["phase"]),
		"hand_number": int(state["hand_number"]),
		"small_blind": int(state["small_blind"]),
		"big_blind": int(state["big_blind"]),
		"starting_chips": int(state["starting_chips"]),
		"table_mode": str(state["table_mode"]),
		"allow_rebuy": bool(state["allow_rebuy"]),
		"dealer_seat": int(state["dealer_seat"]),
		"sb_seat": int(state["sb_seat"]),
		"bb_seat": int(state["bb_seat"]),
		"pot": int(state["pot"]),
		"pot_total": int(state.get("pot_total", 0)),
		"current_bet": int(state["current_bet"]),
		"min_raise": int(state["min_raise"]),
		"last_full_bet": int(state["last_full_bet"]),
		"raise_locked": (state["raise_locked"] as Array).duplicate(),
		"community": (state["community"] as Array).duplicate(),
		"current_turn": str(state["current_turn"]),
		"turn_deadline": float(state["turn_deadline"]),
		"turn_timeout": float(state["turn_timeout"]),
		"all_in_runout": bool(state["all_in_runout"]),
		"next_hand_at": float(state["next_hand_at"]),
		"players": players_out,
		"winners": (state["winners"] as Array).duplicate(true),
		"log": (state["log"] as Array).slice(-60),
		"history": (state["history"] as Array).slice(-8),
		"sns_level": int(state["sns_level"]),
		"showdown_cards": (state["showdown_cards"] as Dictionary).duplicate(true),
	}
