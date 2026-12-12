extends SceneTree

## Headless engine tests. Run:
##   godot --headless --path . --script res://tools/test_engine.gd

var fails := 0
var checks := 0


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("  FAIL: ", msg)


func _initialize() -> void:
	print("== hand evaluation ==")
	_test_hand_eval()
	print("== betting rules ==")
	_test_betting()
	print("== side pots ==")
	_test_side_pots()
	print("== fast score ranking ==")
	_test_score7()
	print("== full random hands ==")
	_test_random_hands(400)
	print("\n%d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _c(suit: int, rank: int) -> int:
	return HandEval.make_card(suit, rank)


func _cards(list: Array) -> Array:
	var out: Array = []
	for pair in list:
		out.append(_c(pair[0], pair[1]))
	return out


func _test_hand_eval() -> void:
	var royal := HandEval.evaluate(_cards([[0, 14], [0, 13], [0, 12], [0, 11], [0, 10]]))
	check(royal["category"] == 9, "royal flush category")
	check(royal["category_name"] == "皇家同花顺", "royal flush name")

	var sf := HandEval.evaluate(_cards([[1, 9], [1, 8], [1, 7], [1, 6], [1, 5]]))
	check(sf["category"] == 8, "straight flush")

	var quads := HandEval.evaluate(_cards([[1, 14], [2, 14], [3, 14], [0, 14], [1, 13]]))
	check(quads["category"] == 7, "four of a kind")

	var boat := HandEval.evaluate(_cards([[1, 13], [2, 13], [3, 13], [0, 2], [1, 2]]))
	check(boat["category"] == 6, "full house")

	var flush := HandEval.evaluate(_cards([[1, 14], [1, 11], [1, 8], [1, 5], [1, 2]]))
	check(flush["category"] == 5, "flush")

	var straight := HandEval.evaluate(_cards([[1, 9], [2, 8], [3, 7], [0, 6], [1, 5]]))
	check(straight["category"] == 4, "straight")

	var wheel := HandEval.evaluate(_cards([[1, 14], [2, 5], [3, 4], [0, 3], [1, 2]]))
	check(wheel["category"] == 4 and wheel["score"] == HandEval.evaluate(_cards([[1, 5], [2, 4], [3, 3], [0, 2], [1, 14]]))["score"], "wheel straight scores as five-high")

	var trips := HandEval.evaluate(_cards([[1, 7], [2, 7], [3, 7], [0, 13], [1, 2]]))
	check(trips["category"] == 3, "three of a kind")

	var two_pair := HandEval.evaluate(_cards([[1, 14], [2, 14], [3, 9], [0, 9], [1, 13]]))
	check(two_pair["category"] == 2, "two pair")

	var pair := HandEval.evaluate(_cards([[1, 14], [2, 14], [3, 9], [0, 8], [1, 13]]))
	check(pair["category"] == 1, "one pair")

	var high := HandEval.evaluate(_cards([[1, 14], [2, 13], [3, 9], [0, 8], [1, 7]]))
	check(high["category"] == 0, "high card")

	# seven card best-of-five
	var seven := HandEval.evaluate(_cards([[0, 14], [0, 13], [0, 12], [0, 11], [0, 10], [1, 2], [2, 3]]))
	check(seven["category"] == 9, "seven-card royal")
	check(seven["best"].size() == 5, "best five returned")

	# kicker ordering
	var a := HandEval.evaluate(_cards([[1, 14], [2, 14], [3, 13], [0, 9], [1, 8]]))
	var b := HandEval.evaluate(_cards([[1, 14], [2, 14], [3, 12], [0, 9], [1, 8]]))
	check(a["score"] > b["score"], "kicker decides")

	# seven cards: two pair + trips on board picks full house
	var board_pair := HandEval.evaluate(_cards([[1, 7], [2, 7], [3, 9], [0, 9], [1, 9], [2, 2], [3, 3]]))
	check(board_pair["category"] == 6, "board trips + pair makes full house")


func _make_table(n: int, chips: int = 2000) -> Dictionary:
	var state := PokerEngine.create_table({"room_id": "TEST", "host_id": "p0"})
	for i in n:
		PokerEngine.add_player(state, "p%d" % i, "P%d" % i, false, {"chips": chips})
	return state


func _test_betting() -> void:
	var state := _make_table(3)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var r := PokerEngine.start_hand(state, rng)
	check(r["ok"], "hand starts")
	check(state["phase"] == "preflop", "phase preflop")
	check(state["pot"] == 30, "blinds posted into pot (30)")
	check(int(PokerEngine.find_player_by_seat(state, state["bb_seat"])["current_bet"]) == 20, "bb bet 20")
	# 3-handed: dealer seat 0, sb 1, bb 2 -> first actor is seat 0
	check(str(state["current_turn"]) == "p0", "utg acts first 3-handed, got %s" % state["current_turn"])
	var act := PokerEngine.available_actions(state, "p0")
	check(int(act["call_amount"]) == 20, "call amount 20")
	check(int(act["min_raise_to"]) == 40, "min raise to 40")
	check(not bool(act["can_check"]), "cannot check facing bb")

	# raise to 40, next player calls, bb checks -> flop
	PokerEngine.apply_action(state, "p0", "raise", 40)
	check(int(state["current_bet"]) == 40, "current bet 40 after raise")
	check(str(state["current_turn"]) == "p1", "p1 to act after p0 raise")
	PokerEngine.apply_action(state, "p1", "call")
	check(str(state["current_turn"]) == "p2", "bb acts last")
	PokerEngine.apply_action(state, "p2", "call")
	check(state["phase"] == "flop", "flop dealt")
	check((state["community"] as Array).size() == 3, "three community cards")
	check(state["pot"] == 120, "pot 120")
	# postflop first actor is left of dealer: seat 1
	check(str(state["current_turn"]) == "p1", "sb acts first on flop")

	# betting is reopened after a full raise
	var st2 := _make_table(4)
	PokerEngine.start_hand(st2, rng)
	PokerEngine.apply_action(st2, str(st2["current_turn"]), "raise", 40)
	PokerEngine.apply_action(st2, str(st2["current_turn"]), "raise", 120)
	var next_pid := str(st2["current_turn"])
	var acts := PokerEngine.available_actions(st2, next_pid)
	check(bool(acts["can_raise"]), "raise reopened after full raise")
	check(int(acts["min_raise_to"]) == 200, "min raise to 200 (120+80)")

	# heads-up: dealer/SB acts first preflop, BB acts first postflop
	var hu := _make_table(2)
	PokerEngine.start_hand(hu, rng)
	check(int(hu["dealer_seat"]) == int(hu["sb_seat"]), "heads-up dealer is sb")
	check(str(hu["current_turn"]) == str(PokerEngine.find_player_by_seat(hu, hu["sb_seat"])["id"]), "hu sb acts first preflop")
	PokerEngine.apply_action(hu, str(hu["current_turn"]), "call")
	check(str(hu["current_turn"]) == str(PokerEngine.find_player_by_seat(hu, hu["bb_seat"])["id"]), "hu bb acts second")
	PokerEngine.apply_action(hu, str(hu["current_turn"]), "check")
	check(hu["phase"] == "flop", "hu reaches flop")
	check(str(hu["current_turn"]) == str(PokerEngine.find_player_by_seat(hu, hu["bb_seat"])["id"]), "hu bb acts first postflop")


func _test_side_pots() -> void:
	var state := _make_table(3, 2000)
	state["phase"] = "showdown"
	state["pot"] = 700
	var ps: Array = state["players"]
	ps[0]["in_hand"] = true
	ps[0]["folded"] = false
	ps[0]["total_contributed"] = 100
	ps[1]["in_hand"] = true
	ps[1]["folded"] = false
	ps[1]["total_contributed"] = 300
	ps[2]["in_hand"] = true
	ps[2]["folded"] = false
	ps[2]["total_contributed"] = 300

	var pots := PokerEngine.compute_side_pots(state)
	check(pots.size() == 2, "two pot tiers, got %d" % pots.size())
	if pots.size() == 2:
		check(int(pots[0]["amount"]) == 300, "main pot 300")
		check((pots[0]["eligible_player_ids"] as Array).size() == 3, "main pot all eligible")
		check(int(pots[1]["amount"]) == 400, "side pot 400, got %d" % int(pots[1]["amount"]))
		check((pots[1]["eligible_player_ids"] as Array).size() == 2, "side pot 2 eligible")

	# showdown split of the side pot: short stack wins main, deep stack wins side
	var st2 := _make_table(3, 2000)
	st2["phase"] = "river"
	st2["community"] = _cards([[0, 2], [1, 7], [2, 9], [3, 11], [0, 4]])
	var a := PokerEngine.find_player_by_seat(st2, 0)
	var b := PokerEngine.find_player_by_seat(st2, 1)
	var c := PokerEngine.find_player_by_seat(st2, 2)
	a["in_hand"] = true
	a["folded"] = false
	a["hole"] = _cards([[1, 2], [2, 2]])   # trips
	a["total_contributed"] = 100
	a["current_bet"] = 0
	a["chips"] = 1900
	b["in_hand"] = true
	b["folded"] = false
	b["hole"] = _cards([[3, 13], [3, 12]])  # king high
	b["total_contributed"] = 300
	b["chips"] = 1700
	c["in_hand"] = true
	c["folded"] = false
	c["hole"] = _cards([[1, 14], [1, 13]])  # ace high
	c["total_contributed"] = 300
	c["chips"] = 1700
	st2["pot"] = 700
	st2["dealer_seat"] = 0
	PokerEngine._resolve_showdown(st2)
	check(int(a["chips"]) == 1900 + 300, "short stack wins main pot 300, chips=%d" % int(a["chips"]))
	check(int(c["chips"]) == 1700 + 400, "ace high wins side pot 400, chips=%d" % int(c["chips"]))
	check(int(st2["pot"]) == 0, "pot emptied")


func _random_legal_action(state: Dictionary, pid: String, rng: RandomNumberGenerator) -> Array:
	var acts := PokerEngine.available_actions(state, pid)
	if acts.is_empty():
		return ["fold", 0]
	var roll := rng.randf()
	if roll < 0.18:
		return ["fold", 0]
	if roll < 0.66:
		if bool(acts["can_check"]):
			return ["check", 0]
		return ["call", 0]
	var lo := int(acts["min_raise_to"])
	var hi := int(acts["max_raise_to"])
	if not bool(acts["can_raise"]) or hi <= lo:
		return ["call", 0]
	var target := rng.randi_range(lo, mini(hi, lo * 3))
	return ["raise", target]


func _test_score7() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var mismatches := 0
	for t in 3000:
		var deck: Array = []
		for i in 52:
			deck.append(i)
		deck.shuffle()
		var hand: Array = deck.slice(0, 7)
		var slow := HandEval.evaluate(hand)
		var fast := HandEval.score7(hand)
		if int(slow["score"]) != fast:
			mismatches += 1
			if mismatches <= 3:
				print("  mismatch: ", HandEval.cards_label(hand), " slow=", slow["score"], " fast=", fast, " cat=", slow["category"])
	check(mismatches == 0, "fast score7 matches full evaluator on 3000 random hands (%d mismatches)" % mismatches)


func _test_random_hands(hands: int) -> void:
	var state := _make_table(5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var total_chips := 5 * 2000
	var errors := 0
	var finished := 0

	for h in hands:
		if not PokerEngine.can_start_hand(state):
			break
		var r := PokerEngine.start_hand(state, rng)
		if not r["ok"]:
			errors += 1
			print("  start failed: ", r["error"])
			break
		var guard := 0
		while state["phase"] != "showdown" and guard < 400:
			guard += 1
			var pid := str(state["current_turn"])
			if pid == "":
				break
			var choice := _random_legal_action(state, pid, rng)
			var res := PokerEngine.apply_action(state, pid, choice[0], choice[1])
			if not res["ok"]:
				errors += 1
				print("  action failed: ", choice, " ", res["error"])
				break
		if state["phase"] == "showdown":
			finished += 1
		else:
			errors += 1
			print("  hand did not finish, phase=", state["phase"], " turn=", state["current_turn"])
			break
		var sum_chips := 0
		for p in state["players"]:
			sum_chips += int(p["chips"])
		if sum_chips + int(state["pot"]) != total_chips:
			errors += 1
			print("  chip leak: %d vs %d (hand %d)" % [sum_chips + int(state["pot"]), total_chips, int(state["hand_number"])])
			break
		# reset stacks so the simulation keeps running
		for p in state["players"]:
			p["chips"] = 2000

	check(errors == 0, "%d random hands completed without rule errors (%d finished)" % [hands, finished])
	check(finished >= hands - 1, "random hands reached showdown")
