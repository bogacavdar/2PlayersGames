extends Node
# Penaltı testi: bilgisayar bilgisayara karşı farklı zorluklarda maçlar;
# her maç bitmeli ve kazanan skorla tutarlı olmalı. Sonra parmakla şut denenir.

var game
var frames := 0
var matches := 0


func _ready() -> void:
	seed(777)
	Global.vs_cpu = true
	game = load("res://penalty.tscn").instantiate()
	add_child(game)
	start_match()


func start_match() -> void:
	game.cpu = [true, true]
	game.difficulty = matches % 4
	game.reset_match()


func _physics_process(_delta: float) -> void:
	frames += 1
	if frames > 60 * 900:
		print("TEST HATASI: zaman aşımı")
		get_tree().quit(1)
		return
	if game.state == 3:
		var g0: int = game.goals(0)
		var g1: int = game.goals(1)
		print("penaltı maçı ", matches, " (zorluk ", game.difficulty, "): ", g0, "-", g1, " atış ", game.results[0].size(), "/", game.results[1].size(), " kazanan ", game.winner)
		if (game.winner == 0 and g0 <= g1 and game.results[0].size() == game.results[1].size()) or (game.winner == 1 and g1 <= g0 and game.results[0].size() == game.results[1].size()):
			print("TEST HATASI: kazanan skorla uyuşmuyor")
			get_tree().quit(1)
			return
		matches += 1
		if matches >= 6:
			swipe_test()
			return
		start_match()


# İnsan gibi rastgele (kale içine) şutlarla kalecinin kurtarış oranını ölçer.
func save_rates() -> bool:
	var rates: Array = []
	for d in range(4):
		var saves := 0
		var hits_keeper_but_goal := 0
		var n := 400
		for k in range(n):
			game.reset_match()
			game.cpu = [false, false]
			game.difficulty = d
			# insanlar çoğunlukla köşelere vurur: yarısı köşe bölgesine, yarısı rastgele
			var target := Vector2(randf_range(165, 555), randf_range(325, 548))
			if k % 2 == 0:
				target.x = randf_range(165, 275) if randf() < 0.5 else randf_range(445, 555)
			game.kick(target, randf_range(-40, 40), randf_range(0.45, 0.75))
			var guard := 0
			while game.state == 1 and guard < 400:
				game.step(1.0 / 60.0)
				guard += 1
			if game.outcome == "Kurtardı!":
				saves += 1
			elif game.outcome == "GOL!" and game.keeper_touches(game.ball_target, game.BALL_R * game.BALL_END_SCALE):
				hits_keeper_but_goal += 1
		var rate := float(saves) / n
		rates.append(rate)
		print("kaleci ", Global.DIFFICULTY_NAMES[d], ": kurtarış %", int(rate * 100), "  (kaleciye değip gol sayılan: ", hits_keeper_but_goal, ")")
		if hits_keeper_but_goal > 0:
			print("TEST HATASI: top kaleciye değdiği hâlde gol sayıldı")
			return false
	for d in range(3):
		if rates[d] > rates[d + 1] + 0.02:
			print("TEST HATASI: zorluk arttıkça kaleci zayıflıyor")
			return false
	if rates[0] < 0.05 or rates[0] > 0.35 or rates[3] < 0.3 or rates[3] > 0.75:
		print("TEST HATASI: kurtarış oranları dengesiz")
		return false
	return true


func swipe_test() -> void:
	set_physics_process(false)
	if not save_rates():
		get_tree().quit(1)
		return
	game.reset_match()
	game.cpu = [false, true]
	game.difficulty = 1
	game.reset_match()
	game.touch_down(0, Vector2(250, 380))        # nişangâhı sol üst köşeye
	game.touch_move(Vector2(220, 360))
	game.touch_up(0, Vector2(220, 360))
	game.touch_down(0, Vector2(360, 1040))       # topu geri çek ve bırak
	game.touch_move(Vector2(360, 1200))
	game.touch_up(0, Vector2(360, 1200))
	if game.state != 1:
		print("TEST HATASI: geri çekip bırakma şut çekmedi")
		get_tree().quit(1)
		return
	print("nişan ", game.aim, " -> şut hedefi: ", game.ball_target.round(), " uçuş ", snappedf(game.flight_time, 0.01), " sn")
	if game.ball_target.distance_to(game.aim) > 120.0:
		print("TEST HATASI: şut nişandan çok uzağa gitti")
		get_tree().quit(1)
		return
	# yeni atışta nişan ve falso sıfırlanmalı
	game.aim = Vector2(200, 340)
	game.curve_set = 0.8
	game.new_kick()
	if game.aim != Vector2(360, 430) or game.curve_set != 0.0:
		print("TEST HATASI: yeni atışta ayarlar sıfırlanmadı")
		get_tree().quit(1)
		return
	print("yeni atışta nişan ve falso sıfırlanıyor")
	print("PENALTI TEST TAMAM")
	get_tree().quit(0)
