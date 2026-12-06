extends Node
# Otomatik test: bilardoyu açar, rastgele vuruşlar yapar, kayıt/yükleme dener.
# CI bu sahneyi çalıştırır ve sonunda "TEST TAMAM" bekler.

var game
var frames := 0
var shots := 0
var waiting := false


func _ready() -> void:
	Global.delete_save(Global.BILLIARDS_SAVE)
	Global.continue_game = false
	game = load("res://billiards.tscn").instantiate()
	add_child(game)
	seed(12345)


func _physics_process(_delta: float) -> void:
	frames += 1
	if frames > 60 * 240:
		print("TEST HATASI: zaman aşımı, vuruş ", shots)
		get_tree().quit(1)
		return
	if frames < 5:
		return
	if waiting:
		if game.state != 1:  # MOVING değil
			waiting = false
			print("vuruş ", shots, " bitti: ", game.message, " | sokulan: ", game.pocketed)
			for b in game.balls:
				if b.active and (is_nan(b.pos.x) or b.pos.x < 100 or b.pos.x > 620 or b.pos.y < 150 or b.pos.y > 1130):
					print("TEST HATASI: top masadan çıktı ", b.num, " ", b.pos)
					get_tree().quit(1)
					return
		return
	if game.state == 2:  # oyun bitti
		print("oyun bitti, kazanan: ", game.winner)
		game.new_game()
	if shots >= 25:
		finish()
		return
	# farklı falso ve eğimlerle vur
	game.aim_dir = Vector2.UP if shots == 0 else Vector2.from_angle(randf() * TAU)
	game.power = 1.0 if shots == 0 else randf_range(0.2, 1.0)
	game.spin = Vector2(randf_range(-1, 1), randf_range(-1, 1)).limit_length(1.0)
	game.elev = randf_range(0, 85)
	game.view_aim = shots % 2 == 0
	game.shoot()
	shots += 1
	waiting = true


func finish() -> void:
	game.save_game()
	var before: Array = []
	for b in game.balls:
		before.append([b.num, b.active, b.pos.round()])
	var ok: bool = Global.has_save(Global.BILLIARDS_SAVE)
	if not ok:
		print("TEST HATASI: kayıt dosyası yok")
		get_tree().quit(1)
		return
	Global.continue_game = true
	var g2 = load("res://billiards.tscn").instantiate()
	add_child(g2)
	var after: Array = []
	for b in g2.balls:
		after.append([b.num, b.active, b.pos.round()])
	if str(before) != str(after) or g2.current != game.current:
		print("TEST HATASI: yüklenen oyun kayıtla aynı değil")
		get_tree().quit(1)
		return
	print("TEST TAMAM")
	get_tree().quit(0)
