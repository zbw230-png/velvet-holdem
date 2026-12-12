extends SceneTree

## Dumps a few card face/back textures at native resolution for visual QA.
##   godot --headless --path . --script res://tools/dump_cards.gd

func _initialize() -> void:
	var art := CardArt.new()
	root.add_child(art)
	await process_frame
	await process_frame
	await process_frame
	var ids := [HandEval.make_card(2, 10), HandEval.make_card(1, 14), HandEval.make_card(0, 13), HandEval.make_card(3, 2)]
	var sheet_x := 0
	for id in ids:
		var img := art.face_texture(int(id)).get_image()
		img.save_png("res://shots/card_%d.png" % int(id))
	var back := art.back_texture().get_image()
	back.save_png("res://shots/card_back.png")
	print("dumped cards")
	quit()
