extends Node
# Bowling testi: puan hesabı (bilinen oyunlar), tam ortadan atış lobut
# devirmeli, bilgisayar bilgisayara karşı maçlar bitmeli.

var game


func _ready() -> void:
	seed(31)
	Global.vs_cpu = false
	game = load("res://bowling.tscn").instantiate()
	add_child(game)
	# --- puan hesabı
	var cases := [
		[[10, 10, 10, 10, 10, 10, 10, 10, 10, 10, 10, 10], 300],
		[[9, 0, 9, 0, 9, 0, 9, 0, 9, 0, 9, 0, 9, 0, 9, 0, 9, 0, 9, 0], 90],
		[[5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5], 150],
		[[10, 7, 3, 9, 0, 10, 0, 8, 8, 2, 0, 6, 10, 10, 10, 8, 1], 167],
	]
	for c in cases:
		game.rolls = [c[0], []]
		var fs: Array = game.frame_scores(0)
		var got: int = fs[fs.size() - 1] if fs.size() == 10 else -1
		if got != c[1]:
			print("TEST HATASI: puan yanlış ", c[0], " beklenen ", c[1], " bulunan ", got, " ", fs)
			get_tree().quit(1)
			return
	print("bowling puan hesabı doğru")
	# --- ortadan sert atış lobut devirmeli
	var hits := 0
	for k in range(10):
		game.cpu = [false, false]
		game.reset_match()
		game.roll(0.04 + k * 0.004, 0.0, 8.5, 0.0)
		var g := 0
		while game.state != 3 and g < 60 * 10:
			game.step(1.0 / 60.0)
			g += 1
		hits += game.rolls[0][0]
		print("  atış ", k, ": ", game.rolls[0][0], " lobut")
	print("ortadan 10 atışta devrilen ortalama: ", hits / 10.0)
	if hits < 60:
		print("TEST HATASI: ortadan atış yeterince lobut devirmiyor")
		get_tree().quit(1)
		return
	# --- parmakla atış
	# geri çekip bırakma: düz geri çekiş ortaya gitmeli
	game.cpu = [false, false]
	game.reset_match()
	game.touch_down(0, Vector2(200, 1000))      # pistin altında kaydır: yer değiştir
	game.touch_move(Vector2(420, 1000))
	game.touch_up(0, Vector2(420, 1000))
	print("top başlangıç x: ", snappedf(game.ball.x, 0.01))
	game.ball.x = 0.0
	var b: Vector2 = game.ball_screen()
	game.touch_down(0, b)
	game.touch_up(0, b + Vector2(0, 220))
	if game.state != 1:
		print("TEST HATASI: geri çekip bırakma atış yapmadı")
		get_tree().quit(1)
		return
	var g2 := 0
	while game.state != 3 and g2 < 600:
		game.step(1.0 / 60.0)
		g2 += 1
	print("düz geri çekiş: ", game.rolls[0][0], " lobut")
	if game.rolls[0][0] < 5:
		print("TEST HATASI: düz çekiş ortaya gitmedi")
		get_tree().quit(1)
		return
	# --- bilgisayar maçları
	for m in range(4):
		game.cpu = [true, true]
		game.difficulty = m
		game.reset_match()
		var guard := 0
		while game.state != 4 and guard < 60 * 60 * 20:
			game.step(1.0 / 60.0)
			guard += 1
		if game.state != 4:
			print("TEST HATASI: bowling maçı bitmedi")
			get_tree().quit(1)
			return
		print("bowling maçı zorluk ", m, ": ", game.total(0), " - ", game.total(1), " atış sayısı ", game.rolls[0].size(), "/", game.rolls[1].size())
		for pl in range(2):
			if game.frame_scores(pl).size() != 10:
				print("TEST HATASI: 10 frame tamamlanmadı")
				get_tree().quit(1)
				return
	print("BOWLING TEST TAMAM")
	get_tree().quit(0)
