extends Node
# Basket testi: kusursuz kaydırma basket olmalı, kısa kaydırma kısa kalmalı;
# bilgisayar bilgisayara karşı maçlar bitmeli ve skor tutarlı olmalı.

var game


func _ready() -> void:
	seed(99)
	Global.vs_cpu = false
	game = load("res://basket.tscn").instantiate()
	add_child(game)
	if not swipe_tests():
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
		if game.state != 3:
			print("TEST HATASI: maç bitmedi")
			get_tree().quit(1)
			return
		var a: int = game.baskets(0)
		var b: int = game.baskets(1)
		print("basket maçı ", m, " (zorluk ", game.difficulty, "): ", a, "-", b, " tur ", game.round_i, " kazanan ", game.winner)
		if game.results[0].size() != game.results[1].size() or a == b or (game.winner == 0) != (a > b):
			print("TEST HATASI: skor ya da tur sayısı tutarsız")
			get_tree().quit(1)
			return
	print("BASKET TEST TAMAM")
	get_tree().quit(0)


func swipe_tests() -> bool:
	var made := 0
	for k in range(20):
		game.cpu = [false, false]
		game.reset_match()
		game.round_i = k % 10
		game.new_round()
		var grab: Vector2 = game.ball_screen_aim()
		var dir: Vector2 = (game.RIM_SCREEN() - grab).normalized()
		game.touch_down(0, grab)
		game.touch_up(0, grab - dir * game.needed_pull())
		if game.state != 1:
			print("TEST HATASI: çekip bırakma atış yapmadı")
			return false
		var g := 0
		while game.state == 1 and g < 600:
			game.step(1.0 / 60.0)
			g += 1
		if game.made():
			made += 1
		else:
			print("  kaçtı: ", game.outcome, " mesafe ", snappedf(game.dist, 0.1))
	print("kusursuz çekiş: 20 atışta ", made, " basket")
	if made < 18:
		print("TEST HATASI: kusursuz atış basket olmadı")
		return false
	# yarı güçte atış kısa kalmalı
	# güç ve yön hataları doğru yönde kaçmalı; çember/panya sekmeleri görülmeli
	var checks := [[0.6, 0.0, "Kısa kaldı"], [1.0, 9.0, "Sağa kaçtı"], [1.0, -9.0, "Sola kaçtı"]]
	for c in checks:
		game.reset_match()
		var grab2: Vector2 = game.ball_screen_aim()
		var d2: Vector2 = (game.RIM_SCREEN() - grab2).normalized().rotated(deg_to_rad(c[1]))
		game.touch_down(0, grab2)
		game.touch_up(0, grab2 - d2 * game.needed_pull() * c[0])
		var g2 := 0
		while game.state == 1 and g2 < 600:
			game.step(1.0 / 60.0)
			g2 += 1
		print("güç x", c[0], " açı ", c[1], "°: ", game.outcome)
		if game.outcome != c[2] and not game.outcome.begins_with("Çember"):
			print("TEST HATASI: beklenen ", c[2])
			return false
	var rim := 0
	var board := 0
	for k in range(40):
		game.reset_match()
		var grab3: Vector2 = game.ball_screen_aim()
		var d3: Vector2 = (game.RIM_SCREEN() - grab3).normalized().rotated(deg_to_rad(randf_range(-2.5, 2.5)))
		game.touch_down(0, grab3)
		game.touch_up(0, grab3 - d3 * game.needed_pull() * randf_range(0.93, 1.1))
		var g3 := 0
		while game.state == 1 and g3 < 600:
			game.step(1.0 / 60.0)
			g3 += 1
		if game.touched_rim:
			rim += 1
		if game.touched_board:
			board += 1
	print("40 hafif hatalı atışta çembere değen ", rim, ", panyaya değen ", board)
	if rim == 0 or board == 0:
		print("TEST HATASI: çember ya da panya çarpışması hiç olmadı")
		return false
	return true
