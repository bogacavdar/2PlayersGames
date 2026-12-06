extends Node
# Bilardo yapay zekası: bilgisayar bilgisayara karşı tam maçlar.
# Maç bitmeli; zor seviye kolaydan daha az vuruşla bitirmeli.

var game


func _ready() -> void:
	seed(4242)
	Global.vs_cpu = true
	Global.difficulty = 1
	Global.continue_game = false
	game = load("res://billiards.tscn").instantiate()
	add_child(game)
	var rates: Array = []
	for d in [0, 3]:
		var total := 0
		var good := 0
		var tries := 0
		var bad_eight := 0
		for m in range(4):
			game.cpu = [true, true]
			game.difficulty = d
			game.new_game()
			var shots := 0
			var was_moving := false
			var shooter := -1
			var guard := 0
			while game.state != 2 and guard < 60 * 60 * 60:
				game._physics_process(1.0 / 60.0)
				guard += 1
				if game.state == 1 and not was_moving:
					shots += 1
					shooter = game.current
				if was_moving and game.state == 0 and not game.is_break:
					tries += 1
					if game.current == shooter and not game.ball_in_hand:
						good += 1
				was_moving = game.state == 1
				if shots > 400:
					break
			if game.state != 2:
				print("TEST HATASI: bilardo maçı bitmedi (zorluk ", d, ", vuruş ", shots, ")")
				get_tree().quit(1)
				return
			print("bilardo yz zorluk ", d, " maç ", m, ": ", shots, " vuruş, kazanan ", game.winner, " — ", game.message)
			if game.message.begins_with("Rakip 8"):
				bad_eight += 1
			total += shots
		var rate := float(good) / maxf(tries, 1.0)
		rates.append(rate)
		print("zorluk ", d, ": sokup devam etme oranı %", int(rate * 100), ", erken 8 ile biten maç ", bad_eight, "/4")
	if rates[1] <= rates[0]:
		print("TEST HATASI: çok zor bilgisayar kolaydan iyi oynamıyor")
		get_tree().quit(1)
		return
	print("BILARDO YZ TEST TAMAM")
	get_tree().quit(0)
