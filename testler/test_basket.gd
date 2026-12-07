extends Node
# Basket testi (yandan görünüm): ideal çekiş basket olmalı, zayıf çekiş kısa
# kalmalı, hafif hatalı atışlarda çember ve panya sekmeleri görülmeli;
# bilgisayar maçları bitmeli ve skor tutarlı olmalı.

var game


func play_out() -> void:
	var g := 0
	while game.state == 1 and g < 600:
		game.step(1.0 / 60.0)
		g += 1


func pull_shot(v: Vector2) -> void:
	var b0: Vector2 = game.release_point()
	game.touch_down(0, b0)
	game.touch_up(0, b0 - v / game.PULL_K)


func _ready() -> void:
	seed(99)
	Global.vs_cpu = false
	game = load("res://basket.tscn").instantiate()
	add_child(game)
	game.cpu = [false, false]
	var made := 0
	for k in range(20):
		game.reset_match()
		game.round_i = k % 10
		game.new_round()
		var v: Vector2 = game.ideal_velocity(54.0)
		if v.length() / game.PULL_K > game.MAX_PULL:
			v = game.ideal_velocity(48.0)
		pull_shot(v)
		if game.state != 1:
			print("TEST HATASI: çekip bırakma atış yapmadı")
			get_tree().quit(1)
			return
		play_out()
		if game.made():
			made += 1
		else:
			print("  kaçtı: ", game.outcome, " uzaklık ", snappedf(game.distance_m(), 0.1))
	print("ideal çekiş: 20 atışta ", made, " basket")
	if made < 18:
		print("TEST HATASI: ideal atış basket olmadı")
		get_tree().quit(1)
		return
	game.reset_match()
	pull_shot(game.ideal_velocity(54.0) * 0.8)
	play_out()
	print("zayıf atış: ", game.outcome)
	if game.outcome != "Kısa kaldı" and not game.outcome.begins_with("Çember"):
		print("TEST HATASI: zayıf atış kısa kalmadı")
		get_tree().quit(1)
		return
	var rim := 0
	var board := 0
	var hits := 0
	for k in range(60):
		game.reset_match()
		game.new_round()
		var v2: Vector2 = game.ideal_velocity(54.0).rotated(deg_to_rad(randf_range(-2.5, 2.5))) * randf_range(0.97, 1.04)
		pull_shot(v2)
		play_out()
		rim += 1 if game.touched_rim else 0
		board += 1 if game.touched_board else 0
		hits += 1 if game.made() else 0
	print("60 hafif hatalı atış: basket ", hits, ", çembere değen ", rim, ", panyaya değen ", board)
	if rim == 0 or board == 0:
		print("TEST HATASI: çember ya da panya çarpışması hiç olmadı")
		get_tree().quit(1)
		return
	for m in range(6):
		game.cpu = [true, true]
		game.difficulty = m % 4
		game.reset_match()
		var guard := 0
		while game.state != 3 and guard < 60 * 60 * 20:
			game.step(1.0 / 60.0)
			guard += 1
		var a: int = game.baskets(0)
		var b: int = game.baskets(1)
		print("basket maçı ", m, " (zorluk ", game.difficulty, "): ", a, "-", b, " tur ", game.round_i)
		if game.state != 3 or game.results[0].size() != game.results[1].size() or a == b or (game.winner == 0) != (a > b):
			print("TEST HATASI: maç bitmedi ya da skor tutarsız")
			get_tree().quit(1)
			return
	print("BASKET TEST TAMAM")
	get_tree().quit(0)
