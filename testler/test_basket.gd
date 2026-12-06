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
		var start: Vector2 = game.spot_px
		var dir: Vector2 = (game.RIM - start).normalized()
		game.touch_down(0, start)
		var end: Vector2 = start + dir * game.needed_length()
		game.swipe.append(start.lerp(end, 0.5))
		game.touch_up(0, end)
		if game.state != 1:
			print("TEST HATASI: kaydırma atış yapmadı")
			return false
		if game.kind == "swish":
			made += 1
	print("kusursuz kaydırma: 20 atışta ", made, " basket")
	if made < 20:
		print("TEST HATASI: kusursuz atış basket olmadı")
		return false
	# yarı güçte atış kısa kalmalı
	game.reset_match()
	var s2: Vector2 = game.spot_px
	var d2: Vector2 = (game.RIM - s2).normalized()
	game.touch_down(0, s2)
	game.touch_up(0, s2 + d2 * game.needed_length() * 0.5)
	print("yarı güç: ", game.outcome)
	if game.outcome != "Kısa kaldı":
		print("TEST HATASI: yarı güçte atış kısa kalmadı")
		return false
	return true
