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


func swipe_test() -> void:
	set_physics_process(false)
	game.reset_match()
	game.cpu = [false, true]
	game.touch_down(0, Vector2(360, 1040))
	game.swipe.append(Vector2(340, 900))
	game.swipe.append(Vector2(300, 700))
	game.touch_up(0, Vector2(220, 400))
	if game.state != 1:
		print("TEST HATASI: kaydırma şut çekmedi")
		get_tree().quit(1)
		return
	print("parmakla şut hedefi: ", game.ball_target, " falso: ", game.ball_curve)
	print("PENALTI TEST TAMAM")
	get_tree().quit(0)
