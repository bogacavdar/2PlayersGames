extends Node
# Tetris testi: her mod bir "bot" ile oynanır (hata çıkmamalı, satır silinmeli),
# puan kuralı, bulmaca çözümü, dokunma hareketleri ve bilgisayara karşı maç.

var game


func step(n: int) -> void:
	for k in range(n):
		game._process(1.0 / 60.0)


# test botu: bilgisayarın seçtiği yere parçayı anında koyar
func bot_place(P: Dictionary) -> void:
	if not game.live(P):
		return
	var plan: Dictionary = game.cpu_plan(P)
	for k in range(int(plan["rot"])):
		game.rotate_piece(P)
	for k in range(12):
		var x: int = P["p"]["x"]
		if x == int(plan["x"]):
			break
		game.move(P, 1 if int(plan["x"]) > x else -1)
		if int(P["p"]["x"]) == x:
			break
	game.hard(P)


func fail(t: String) -> void:
	print("TEST HATASI: ", t)
	get_tree().quit(1)


func _ready() -> void:
	seed(2024)
	game = load("res://tetris.tscn").instantiate()
	add_child(game)
	game.cpu_diff = 3
	# --- her tek kişilik mod
	for mode in ["classic", "flip", "melt", "bomb", "dark", "hidden"]:
		game.new_game(mode)
		var P: Dictionary = game.S["players"][0]
		var pieces := 0
		var flips := 0
		var last_dir: int = P["dir"]
		var guard := 0
		while game.S["status"] == "play" and pieces < 160 and guard < 60 * 60 * 10:
			if P["p"] != null and game.live(P):
				bot_place(P)
				pieces += 1
			step(4 if mode != "melt" else 30)
			if int(P["dir"]) != last_dir:
				flips += 1
				last_dir = P["dir"]
			guard += 1
		print(mode, ": ", pieces, " parça, ", P["lines"], " satır, skor ", P["score"], ", durum ", game.S["status"], (", yerçekimi dönüşü %d" % flips) if mode == "flip" else "")
		if int(P["lines"]) == 0:
			return fail(mode + " modunda hiç satır silinmedi")
		if mode == "flip" and flips == 0:
			return fail("ters yerçekimi hiç dönmedi")
	# --- puan: 4 satır birden (tetris) = 800 x seviye
	game.new_game("classic")
	var P0: Dictionary = game.S["players"][0]
	for r in range(16, 20):
		for c in range(9):
			game.S["board"][r][c] = {"t": "G", "a": 0.0}
	P0["p"] = game.mk(P0, "I")
	game.rotate_piece(P0)
	for k in range(10):
		game.move(P0, 1)
	var before: int = P0["score"]
	game.hard(P0)
	step(20)
	var gained: int = int(P0["score"]) - before
	print("tetris (4 satır) puanı: ", gained, " (düşürme puanı dahil)")
	if int(P0["lines"]) != 4 or gained < 800:
		return fail("4 satır silme puanı yanlış")
	# --- bulmaca bölüm 1: I parçası dik, en sağa
	game.new_game("puzzle", 0)
	var PP: Dictionary = game.S["players"][0]
	game.rotate_piece(PP)
	for k in range(10):
		game.move(PP, 1)
	game.hard(PP)
	step(20)
	print("bulmaca 1: ", game.msg.get("title", "?"))
	if not str(game.msg.get("title", "")).begins_with("Bölüm 1 tamam"):
		return fail("bulmaca 1 çözülmedi")
	# --- dokunma: dokun = döndür, kaydır = hareket
	game.new_game("classic")
	var PT: Dictionary = game.S["players"][0]
	var m0 = str(PT["p"]["m"])
	var x0: int = PT["p"]["x"]
	var w: Rect2 = game.well
	var pt := w.position + Vector2(w.size.x / 2.0, w.size.y / 2.0)
	game.touch_down(0, pt)
	game.touch_up(0, pt)
	var rotated: bool = str(PT["p"]["m"]) != m0 or PT["p"]["t"] == "O"
	game.touch_down(1, pt)
	game.touch_move(1, pt + Vector2(game.cell * 2.0, 0))
	game.touch_up(1, pt + Vector2(game.cell * 2.0, 0))
	print("dokunma: döndü ", rotated, ", x ", x0, " -> ", PT["p"]["x"])
	if not rotated or int(PT["p"]["x"]) <= x0:
		return fail("dokunma hareketleri çalışmadı")
	# --- düğmeler: sağ düğmesi
	var xb: int = PT["p"]["x"]
	for b in game.buttons:
		if b["action"] == "right":
			game.touch_down(2, (b["rect"] as Rect2).get_center())
			game.touch_up(2, (b["rect"] as Rect2).get_center())
	if int(PT["p"]["x"]) != xb + 1:
		return fail("Sağ düğmesi çalışmadı")
	# --- bilgisayara karşı: alt oyuncu bot, üst bilgisayar; 60 sn boyunca
	# (maç biterse yenisi) bilgisayarın sildiği satırlar toplanır
	var totals: Array = []
	for diff in [0, 3]:
		game.cpu_diff = diff
		game.new_game("cpu")
		var cpu_lines := 0
		var games := 1
		var mid_moved := false
		for f in range(60 * 60):
			var A: Dictionary = game.S["players"][0]
			if f % 50 == 0 and A["p"] != null and game.live(A):
				bot_place(A)
			step(1)
			if int(game.S["mid"]) != 12:
				mid_moved = true
			if game.S["status"] != "play":
				cpu_lines += int(game.S["players"][1]["lines"])
				game.new_game("cpu")
				games += 1
		cpu_lines += int(game.S["players"][1]["lines"])
		totals.append(cpu_lines)
		print("bilgisayara karşı (", Global.DIFFICULTY_NAMES[diff], "): 60 sn'de ", games, " maç, bilgisayar ", cpu_lines, " satır sildi, sınır kaydı: ", mid_moved)
		if cpu_lines == 0:
			return fail("bilgisayar hiç satır silmedi")
	if totals[1] <= totals[0]:
		return fail("çok zor bilgisayar kolaydan iyi oynamıyor")
	print("TETRIS TEST TAMAM")
	get_tree().quit(0)
