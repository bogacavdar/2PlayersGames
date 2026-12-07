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


var corner_phase := -1
var corner_frames := 0


func corner_test() -> void:
	# Ekran görüntüsündeki durum: disk sağ üst köşede, bilgisayar yanında.
	# son iki durum: telefondaki ekran görüntüsü — tokmak diskin hemen yanında
	var cases := [[Vector2(654, 90), Vector2(580, 200), 2], [Vector2(66, 90), Vector2(580, 200), 2], [Vector2(654, 1190), Vector2(580, 200), 2], [Vector2(360, 90), Vector2(580, 200), 2], [Vector2(654, 90), Vector2(611, 155), 1], [Vector2(654, 90), Vector2(611, 155), 3], [Vector2(66, 90), Vector2(109, 155), 0]]
	for k in range(cases.size()):
		var pos: Vector2 = cases[k][0]
		game.reset_match()
		game.cpu = [true, true]
		game.difficulty = cases[k][2]
		game.puck = pos
		game.puck_v = Vector2.ZERO
		game.mallets[1] = cases[k][1]
		game.mallets[0] = Vector2(580, 1100)
		var moved := false
		for f in range(60 * 3):
			game._physics_process(1.0 / 60.0)
			if game.puck.distance_to(pos) > 150.0 or game.state != 0:
				moved = true
				print("köşe ", k, ": disk ", f / 60.0, " sn'de kurtuldu")
				break
		if not moved:
			print("TEST HATASI: disk köşede takıldı ", pos, " -> ", game.puck)
			get_tree().quit(1)
			return


func touch_test() -> void:
	set_physics_process(false)
	corner_test()
	if not is_inside_tree():
		return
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
