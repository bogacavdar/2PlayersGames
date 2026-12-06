extends Node
# Hava hokeyi testi: bilgisayar bilgisayara karşı oynar; disk masadan
# kaçmamalı, goller sayılmalı, maç bitmeli. Sonra parmak hareketi denenir.

var game
var frames := 0
var bad := false


func _ready() -> void:
	Global.vs_cpu = true
	Global.difficulty = 2
	game = load("res://hockey.tscn").instantiate()
	add_child(game)
	game.cpu = [true, true]
	game.difficulty = 2


func _physics_process(_delta: float) -> void:
	frames += 1
	var p: Vector2 = game.puck
	if is_nan(p.x) or is_nan(p.y) or p.x < 0 or p.x > 720 or p.y < -60 or p.y > 1340:
		print("TEST HATASI: disk masadan kaçtı ", p)
		get_tree().quit(1)
		return
	if frames % 1800 == 0:
		print("hokey ", frames / 60, " sn: skor ", game.score, " disk ", game.puck.round(), " hız ", game.puck_v.round())
	if game.state == 2:
		print("hokey maçı bitti: ", game.score, " kazanan ", game.winner)
		touch_test()
		return
	if frames > 60 * 400:
		if game.score[0] + game.score[1] == 0:
			print("TEST HATASI: 400 saniyede hiç gol olmadı")
			get_tree().quit(1)
			return
		print("hokey süre doldu, skor ", game.score)
		touch_test()


func touch_test() -> void:
	set_physics_process(false)
	game.reset_match()
	game.cpu = [false, true]
	var ev := InputEventScreenTouch.new()
	ev.index = 0
	ev.pressed = true
	ev.position = Vector2(200, 1000) + game.position
	game._input(ev)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = Vector2(500, 900) + game.position
	game._input(drag)
	if game.targets[0] != Vector2(500, 900):
		print("TEST HATASI: dokunma tokmağa ulaşmadı")
		get_tree().quit(1)
		return
	print("HOKEY TEST TAMAM")
	get_tree().quit(0)
