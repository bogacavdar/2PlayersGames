extends Node2D
# Tetris — Cep Tetris'in (HTML) Godot'ya aktarılmış hâli, 8 modla:
# Klasik, Ters Yerçekimi, Eriyen Bloklar, İki Kişi, Bomba, Karanlık,
# Bulmaca (10 bölüm), Gizli Sıra. İki Kişi modu bilgisayara karşı da oynanır.
# Dokunma: tahtaya dokun = döndür, sağa-sola kaydır = hareket, aşağı çek =
# indir, hızlıca aşağı fırlat = düşür. Alttaki düğmeler de aynı işleri yapar.
# Zamanlar milisaniye cinsinden (orijinal oyunla aynı).

const W := 720.0
const H := 1280.0
const COLS := 10
const MELT := 15000.0
const SAVE := "user://tetris.json"

const COL := {
	"B": Color("2a2640"), "G": Color("6b6790"), "I": Color("3fd6e8"), "O": Color("ffd23f"),
	"T": Color("b264f0"), "S": Color("5fd35f"), "Z": Color("ff4d5e"), "J": Color("3d7bff"), "L": Color("ff9a3c"),
}
const SH := {
	"B": [[1]],
	"G": [[1, 1, 1], [1, 0, 1]],
	"I": [[0, 0, 0, 0], [1, 1, 1, 1], [0, 0, 0, 0], [0, 0, 0, 0]],
	"O": [[1, 1], [1, 1]],
	"T": [[0, 1, 0], [1, 1, 1], [0, 0, 0]],
	"S": [[0, 1, 1], [1, 1, 0], [0, 0, 0]],
	"Z": [[1, 1, 0], [0, 1, 1], [0, 0, 0]],
	"J": [[1, 0, 0], [1, 1, 1], [0, 0, 0]],
	"L": [[0, 0, 1], [1, 1, 1], [0, 0, 0]],
}
const PIECES := ["I", "O", "T", "S", "Z", "J", "L"]

const MODES := [
	["classic", "Klasik", "Bildiğin Tetris.", "Tahtaya dokun: döndür. Sağa-sola kaydır: hareket. Hızlıca aşağı çek: düşür.", "T"],
	["flip", "Ters Yerçekimi", "Her satır silindiğinde yerçekimi döner, yığın karşı tarafa düşer.", "Satır sildikçe yerçekimi döner. Okların yönü yerçekimini gösterir.", "L"],
	["melt", "Eriyen Bloklar", "Yerleşen bloklar 15 saniye sonra erir, akar ve şekil değiştirir.", "Eski bloklar yumuşar, erir ve boşluklara akar. Bunu kendi lehine kullan.", "S"],
	["versus", "İki Kişi", "Telefonu masaya koyun: biri alttan, biri üstten. Satır silen sınırı rakibe doğru iter.", "", "Z"],
	["cpu", "Bilgisayara Karşı", "İki kişilik mod, üst taraf bilgisayar. Satır silen sınırı rakibe doğru iter.", "", "J"],
	["bomb", "Bomba", "Her 8 parçadan biri bomba. Düştüğü yerde çevresindeki 3x3 alanı patlatır.", "Bombayı yığının tıkalı yerine bırak, çevresini temizler.", "B"],
	["dark", "Karanlık", "Tahta karanlık, sadece düşen parçanın çevresi görünür.", "Yığını aklında tut. Satır silince tahta bir an aydınlanır.", "I"],
	["puzzle", "Bulmaca", "Hazır tahta, sabit parçalar. Verilen parçalarla hedef satırı sil.", "Acele yok: parçalar kendiliğinden düşmez. Yerleştir ve Düşür ile bırak.", "G"],
	["hidden", "Gizli Sıra", "Sıradaki parçayı göremezsin, sadece ondan sonrakileri görürsün.", "Sıradaki parça sürpriz. Her parçaya uygun yer bırak.", "O"],
]

const LV := [
	{"rows": ["XXXXXXXXX."], "pcs": ["I"], "goal": 1},
	{"rows": ["XXXX..XXXX", "XXXX..XXXX"], "pcs": ["O"], "goal": 2},
	{"rows": ["XXXXXXXXX.", "XXXXXXXXX.", "XXXXXXXXX.", "XXXXXXXXX."], "pcs": ["I"], "goal": 4},
	{"rows": ["XXXXXXX.XX", "XXXXXXX..."], "pcs": ["L"], "goal": 2},
	{"rows": ["XXXXX.XXXX", "XXXX...XXX"], "pcs": ["T"], "goal": 2},
	{"rows": ["XX..XXXX..", "XX..XXXX.."], "pcs": ["O", "O"], "goal": 2},
	{"rows": ["XXXXX..XXX", "XXXXX...XX"], "pcs": ["S", "I"], "goal": 2},
	{"rows": ["X.XXXXXXX.", "X.XXXXXXX.", "X.XXXXXXX.", "X.XXXXXXX."], "pcs": ["I", "I"], "goal": 4},
	{"rows": ["XXX..XXXXX", "XX...XXXXX"], "pcs": ["Z", "I"], "goal": 2},
	{"rows": ["XXXX..XXX.", "XXXX..XXX.", "XXXX..XXX.", "XXXX..XXX."], "pcs": ["O", "O", "I"], "goal": 4},
]

const BG := Color("151327")
const CASE := Color("201d3a")
const WELL := Color("0b0a17")
const LINE := Color("2c2850")
const INK := Color("f3f0ff")
const DIM := Color("a49fc8")
const ACC := Color("ffd23f")
const P2C := Color("ff6fae")
const BTN := Color("2e2a55")
const BTN2 := Color("3b3670")

var font: Font
var S: Dictionary = {}
var best: Dictionary = {}
var puz := 0
var cell := 46.0
var well := Rect2()
var ui_page := "menu"      # menu, diff, game, msg
var msg: Dictionary = {}   # {title, text, buttons: [[label, callable, alt]]}
var buttons: Array = []    # [{rect, player, action, rot}]
var pressed: Dictionary = {}   # dokunma indeksi -> {kind, ...}
var cpu_diff := 1
var cpu_state: Dictionary = {}

const BTN_ACT := [["hold", "Tut"], ["left", "Sol"], ["rot", "Döndür"], ["right", "Sağ"], ["soft", "İndir"], ["drop", "Düşür"]]


func _ready() -> void:
	font = ThemeDB.fallback_font
	load_save()
	center_on_screen()
	get_viewport().size_changed.connect(center_on_screen)
	demo()
	ui_page = "menu"


func center_on_screen() -> void:
	position = ((get_viewport_rect().size - Vector2(W, H)) / 2.0).floor()


func load_save() -> void:
	var d: Dictionary = Global.read_save(SAVE)
	best = d.get("best", {})
	puz = clampi(int(d.get("puzzle", 0)), 0, LV.size() - 1)


func write_save() -> void:
	Global.write_save(SAVE, {"best": best, "puzzle": puz})


# ---------------------------------------------------------------- parçalar

func rot(m: Array) -> Array:
	var h := m.size()
	var w: int = m[0].size()
	var out: Array = []
	for i in range(w):
		var r: Array = []
		for k in range(h - 1, -1, -1):
			r.append(m[k][i])
		out.append(r)
	return out


func row0() -> Array:
	var r: Array = []
	r.resize(COLS)
	r.fill(0)
	return r


func span(m: Array) -> Vector2i:
	var a := -1
	var b := -1
	for i in range(m.size()):
		if (m[i] as Array).has(1):
			if a < 0:
				a = i
			b = i
	return Vector2i(a, b)


func new_player(id: int, dir: int) -> Dictionary:
	return {"id": id, "dir": dir, "p": null, "bag": [], "queue": [], "hold": null, "can_hold": true, "score": 0,
		"lines": 0, "level": 1, "lock_t": 0.0, "fall": 0.0, "resets": 0, "clear_t": 0.0, "clear_rows": [], "n": 0}


func bag_next(P: Dictionary) -> String:
	if S.get("mode", "") == "bomb":
		P["n"] = int(P["n"]) + 1
		if int(P["n"]) % 8 == 0:
			return "B"
	var bag: Array = P["bag"]
	if bag.is_empty():
		bag = PIECES.duplicate()
		bag.shuffle()
		P["bag"] = bag
	return bag.pop_back()


func versus() -> bool:
	return S["mode"] == "versus" or S["mode"] == "cpu"


func region(P: Dictionary) -> Vector2i:
	if not versus():
		return Vector2i(0, S["rows"])
	if int(P["dir"]) > 0:
		return Vector2i(S["mid"], S["rows"])
	return Vector2i(0, S["mid"])


func occ(Q: Dictionary, x: int, y: int) -> bool:
	var p = Q["p"]
	if p == null:
		return false
	var r: int = y - int(p["y"])
	var c: int = x - int(p["x"])
	var m: Array = p["m"]
	return r >= 0 and c >= 0 and r < m.size() and c < (m[0] as Array).size() and m[r][c] == 1


func hit(P: Dictionary, m: Array, x: int, y: int, board = null) -> bool:
	var b: Array = S["board"] if board == null else board
	var lh := region(P)
	for r in range(m.size()):
		var row: Array = m[r]
		for c in range(row.size()):
			if row[c] != 1:
				continue
			var nx := x + c
			var ny := y + r
			if nx < 0 or nx >= COLS or ny < lh.x or ny >= lh.y:
				return true
			if b[ny][nx] is Dictionary:
				return true
			if board == null:
				for Q in S["players"]:
					if Q != P and occ(Q, nx, ny):
						return true
	return false


func mk(P: Dictionary, t: String) -> Dictionary:
	var m: Array = (SH[t] as Array).duplicate(true)
	if int(P["dir"]) < 0:
		m = rot(rot(m))
	var lh := region(P)
	var sp := span(m)
	var y := lh.x - sp.x if int(P["dir"]) > 0 else lh.y - 1 - sp.y
	return {"t": t, "m": m, "x": int(floor((COLS - (m[0] as Array).size()) / 2.0)), "y": y}


# ---------------------------------------------------------------- oyun akışı

func new_game(mode: String, lvl: int = -1) -> void:
	var vs := mode == "versus" or mode == "cpu"
	var rows := 24 if vs else 20
	var board: Array = []
	for i in range(rows):
		board.append(row0())
	S = {"mode": mode, "status": "play", "rows": rows, "board": board, "mid": 12 if vs else 0, "time": 0.0,
		"melt_acc": 0.0, "anim": null, "boom": null, "winner": -1, "players": [new_player(0, 1)]}
	if vs:
		S["players"].append(new_player(1, -1))
	if mode == "puzzle":
		S["lvl"] = puz if lvl < 0 else lvl
		var L: Dictionary = LV[S["lvl"]]
		S["goal"] = L["goal"]
		var lr: Array = L["rows"]
		for i in range(lr.size()):
			var line: String = lr[i]
			for c in range(COLS):
				if line[c] == "X":
					board[rows - 1 - i][c] = {"t": "G", "a": 0.0}
		S["players"][0]["queue"] = (L["pcs"] as Array).duplicate()
	else:
		for P in S["players"]:
			while (P["queue"] as Array).size() < 3:
				P["queue"].append(bag_next(P))
	for P in S["players"]:
		spawn(P)
	cpu_state = {"plan": null, "t": 0.0}
	ui_page = "game"
	pressed.clear()
	layout()


func demo() -> void:
	var board: Array = []
	for i in range(20):
		board.append(row0())
	var rows := ["LLL.ZZTTTJ", "LOO.SZZTJJ", "IOOSSJJJ.T", "IIIITTJ.TT", "ZZ.SSLLL.O", ".ZZSS.LOOO"]
	for i in range(rows.size()):
		var line: String = rows[i]
		for c in range(COLS):
			if line[c] != ".":
				board[14 + i][c] = {"t": line[c], "a": 0.0}
	S = {"mode": "classic", "status": "menu", "rows": 20, "board": board, "mid": 0, "time": 0.0, "melt_acc": 0.0,
		"anim": null, "boom": null, "winner": -1, "players": [new_player(0, 1)]}
	var P: Dictionary = S["players"][0]
	while (P["queue"] as Array).size() < 3:
		P["queue"].append(bag_next(P))
	P["p"] = {"t": "I", "m": rot(SH["I"]), "x": 1, "y": 8}
	layout()


func spawn(P: Dictionary) -> void:
	if S["mode"] == "puzzle":
		if int(P["lines"]) >= int(S["goal"]):
			puzzle_end(true)
			return
		if (P["queue"] as Array).is_empty():
			puzzle_end(false)
			return
	P["p"] = mk(P, P["queue"].pop_front())
	if S["mode"] != "puzzle":
		P["queue"].append(bag_next(P))
	P["can_hold"] = true
	P["lock_t"] = 0.0
	P["resets"] = 0
	P["fall"] = 0.0
	if int(P["id"]) == 1 and S["mode"] == "cpu":
		cpu_state = {"plan": null, "t": 0.0}
	var p: Dictionary = P["p"]
	if hit(P, p["m"], p["x"], p["y"]):
		lose(P)


func live(P: Dictionary) -> bool:
	return S["status"] == "play" and P["p"] != null and float(P["clear_t"]) <= 0.0 and S["anim"] == null


func move(P: Dictionary, dx: int) -> void:
	if not live(P):
		return
	var p: Dictionary = P["p"]
	if not hit(P, p["m"], int(p["x"]) + dx, p["y"]):
		p["x"] = int(p["x"]) + dx
		relock(P)


func rotate_piece(P: Dictionary) -> void:
	if not live(P):
		return
	var p: Dictionary = P["p"]
	if p["t"] == "O" or p["t"] == "B":
		return
	var m := rot(p["m"])
	var d: int = P["dir"]
	for k in [[0, 0], [-1, 0], [1, 0], [-2, 0], [2, 0], [0, -d], [-1, -d], [1, -d], [0, d], [-1, d], [1, d], [0, 2 * d], [0, 3 * d]]:
		if not hit(P, m, int(p["x"]) + k[0], int(p["y"]) + k[1]):
			p["m"] = m
			p["x"] = int(p["x"]) + k[0]
			p["y"] = int(p["y"]) + k[1]
			relock(P)
			return


func relock(P: Dictionary) -> void:
	if float(P["lock_t"]) > 0.0 and int(P["resets"]) < 15:
		P["lock_t"] = 0.0
		P["resets"] = int(P["resets"]) + 1


func soft(P: Dictionary) -> void:
	if not live(P):
		return
	var p: Dictionary = P["p"]
	if not hit(P, p["m"], p["x"], int(p["y"]) + int(P["dir"])):
		p["y"] = int(p["y"]) + int(P["dir"])
		P["score"] = int(P["score"]) + 1
		P["fall"] = 0.0


func hard(P: Dictionary) -> void:
	if not live(P):
		return
	var p: Dictionary = P["p"]
	var n := 0
	while not hit(P, p["m"], p["x"], int(p["y"]) + int(P["dir"])):
		p["y"] = int(p["y"]) + int(P["dir"])
		n += 1
	P["score"] = int(P["score"]) + n * 2
	lock(P)


func do_hold(P: Dictionary) -> void:
	if not live(P) or not P["can_hold"] or versus() or S["mode"] == "puzzle":
		return
	var t: String = P["p"]["t"]
	if P["hold"] != null:
		P["p"] = mk(P, P["hold"])
	else:
		P["p"] = mk(P, P["queue"].pop_front())
		P["queue"].append(bag_next(P))
	P["hold"] = t
	P["can_hold"] = false
	P["lock_t"] = 0.0
	var p: Dictionary = P["p"]
	if hit(P, p["m"], p["x"], p["y"]):
		lose(P)


func ghost_y(P: Dictionary) -> int:
	var p: Dictionary = P["p"]
	var y: int = p["y"]
	while not hit(P, p["m"], p["x"], y + int(P["dir"])):
		y += int(P["dir"])
	return y


func lock(P: Dictionary) -> void:
	var p: Dictionary = P["p"]
	var m: Array = p["m"]
	for ri in range(m.size()):
		for ci in range((m[ri] as Array).size()):
			if m[ri][ci] == 1:
				S["board"][int(p["y"]) + ri][int(p["x"]) + ci] = {"t": p["t"], "a": S["time"]}
	P["p"] = null
	if p["t"] == "B":
		explode(P, p["x"], p["y"])
	if not check_clear(P):
		spawn(P)


func explode(P: Dictionary, x: int, y: int) -> void:
	var n := 0
	for dr in range(-1, 2):
		for dc in range(-1, 2):
			var r := y + dr
			var c := x + dc
			if r >= 0 and r < int(S["rows"]) and c >= 0 and c < COLS and S["board"][r][c] is Dictionary:
				S["board"][r][c] = 0
				n += 1
	P["score"] = int(P["score"]) + (n - 1) * 40 * int(P["level"])
	S["boom"] = {"x": x, "y": y, "t": 420.0}
	Global.vibrate(80)


func full_rows(P: Dictionary) -> Array:
	var lh := region(P)
	var out: Array = []
	for r in range(lh.x, lh.y):
		if not (S["board"][r] as Array).has(0):
			out.append(r)
	return out


func check_clear(P: Dictionary) -> bool:
	var rows := full_rows(P)
	if rows.is_empty():
		return false
	P["clear_rows"] = rows
	P["clear_t"] = 220.0
	Global.vibrate(60 if rows.size() >= 4 else 25)
	return true


func collapse(P: Dictionary) -> void:
	var lh := region(P)
	var keep: Array = []
	for r in range(lh.x, lh.y):
		if (S["board"][r] as Array).has(0):
			keep.append(S["board"][r])
	var e: Array = []
	while e.size() + keep.size() < lh.y - lh.x:
		e.append(row0())
	var nr: Array = e + keep if int(P["dir"]) > 0 else keep + e
	for i in range(nr.size()):
		S["board"][lh.x + i] = nr[i]


func finish_clear(P: Dictionary) -> void:
	var n := full_rows(P).size()
	P["clear_rows"] = []
	P["clear_t"] = 0.0
	if n > 0:
		collapse(P)
		P["score"] = int(P["score"]) + [0, 100, 300, 500, 800][mini(n, 4)] * int(P["level"])
		P["lines"] = int(P["lines"]) + n
		if not versus():
			P["level"] = int(P["lines"] / 10) + 1
	if n > 0 and S["mode"] == "flip":
		flip_gravity(P)
	if n > 0 and versus():
		S["mid"] = clampi(int(S["mid"]) - int(P["dir"]) * n, 3, int(S["rows"]) - 3)
		# sınır kaydı: rakibin düşen parçası sınırın öbür yanında kaldıysa kendi
		# tarafına geri itilir (yoksa satırı silen oyuncu haksız yere kaybeder)
		for Q in S["players"]:
			if Q != P and Q["p"] != null:
				var q: Dictionary = Q["p"]
				var y0: int = q["y"]
				var tries := 0
				while hit(Q, q["m"], q["x"], q["y"]) and tries < 8:
					q["y"] = int(q["y"]) + int(Q["dir"])   # kendi tabanına doğru
					tries += 1
				if hit(Q, q["m"], q["x"], q["y"]):
					q["y"] = y0
	if P["p"] == null:
		spawn(P)


func flip_gravity(P: Dictionary) -> void:
	var ne: Array = []
	var first := -1
	var rows: int = S["rows"]
	for i in range(rows):
		var r: Array = S["board"][i]
		if r.has(0) and r.count(0) == COLS:
			continue
		ne.append(r)
		if first < 0:
			first = i
	P["dir"] = -int(P["dir"])
	var start: int = rows - ne.size() if int(P["dir"]) > 0 else 0
	var b: Array = []
	for i in range(rows):
		b.append(row0())
	for i in range(ne.size()):
		b[start + i] = ne[i]
	S["board"] = b
	if ne.size() > 0:
		S["anim"] = {"t": 380.0, "T": 380.0, "off": first - start}


func melt_tick(P: Dictionary) -> void:
	var R: int = S["rows"]
	var d: int = P["dir"]
	var moved := false
	var b: Array = S["board"]
	var r := R - 2 if d > 0 else 1
	while (r >= 0) if d > 0 else (r < R):
		var r2 := r + d
		for c in range(COLS):
			var blk = b[r][c]
			if not (blk is Dictionary) or float(S["time"]) - float(blk["a"]) < MELT or randf() > 0.22:
				continue
			if free_cell(P, r2, c):
				b[r2][c] = blk
				b[r][c] = 0
				moved = true
				continue
			var ks := [-1, 1] if randf() < 0.5 else [1, -1]
			for k in ks:
				if free_cell(P, r, c + k) and free_cell(P, r2, c + k):
					b[r2][c + k] = blk
					b[r][c] = 0
					moved = true
					break
		r -= d
	if moved and float(P["clear_t"]) <= 0.0:
		check_clear(P)


func free_cell(P: Dictionary, r: int, c: int) -> bool:
	return c >= 0 and c < COLS and r >= 0 and r < int(S["rows"]) and not (S["board"][r][c] is Dictionary) and not occ(P, c, r)


func lose(P: Dictionary) -> void:
	if S["status"] != "play":
		return
	S["status"] = "over"
	if versus():
		S["winner"] = 1 - int(P["id"])
		var names := pnames()
		show_msg("%s kazandı!" % names[S["winner"]], "Skorlar: %s %d · %s %d" % [names[0], S["players"][0]["score"], names[1], S["players"][1]["score"]],
			[["Rövanş", func(): new_game(S["mode"])], ["Menü", open_menu, true]])
		return
	var sc: int = S["players"][0]["score"]
	var rec: bool = S["mode"] != "puzzle" and sc > int(best.get(S["mode"], 0))
	if rec:
		best[S["mode"]] = sc
		write_save()
	show_msg("Oyun bitti", "Skor: %d%s" % [sc, " · Yeni rekor!" if rec and sc > 0 else ""],
		[["Tekrar oyna", func(): new_game(S["mode"])], ["Menü", open_menu, true]])


func puzzle_end(ok: bool) -> void:
	S["status"] = "over"
	S["players"][0]["p"] = null
	var lvl: int = S["lvl"]
	if not ok:
		show_msg("Olmadı", "Parçalar bitti, hedefe ulaşamadın. Bölüm %d." % (lvl + 1),
			[["Tekrar dene", func(): new_game("puzzle", lvl)], ["Menü", open_menu, true]])
		return
	var nx := lvl + 1
	if nx > puz and nx < LV.size():
		puz = nx
		write_save()
	if nx >= LV.size():
		show_msg("Hepsini bitirdin!", "10 bulmacanın hepsini çözdün.", [["Baştan oyna", func(): new_game("puzzle", 0)], ["Menü", open_menu, true]])
	else:
		show_msg("Bölüm %d tamam!" % nx, "Sıradaki bölüme geç.", [["Bölüm %d" % (nx + 1), func(): new_game("puzzle", nx)], ["Menü", open_menu, true]])


func pnames() -> Array:
	if S["mode"] == "cpu":
		return ["Oyuncu", "Bilgisayar"]
	return ["Oyuncu 1", "Oyuncu 2"]


func toggle_pause() -> void:
	if S["status"] == "play":
		S["status"] = "pause"
		show_msg("Duraklatıldı", "Hazır olunca devam et.", [["Devam", toggle_pause], ["Menü", open_menu, true]])
	elif S["status"] == "pause":
		S["status"] = "play"
		ui_page = "game"


func show_msg(title: String, text: String, btns: Array) -> void:
	msg = {"title": title, "text": text, "buttons": btns}
	ui_page = "msg"
	pressed.clear()


func open_menu() -> void:
	if S.get("status", "") != "menu":
		demo()
	ui_page = "menu"
	pressed.clear()


# ---------------------------------------------------------------- bilgisayar
# Her yeni parçada tüm dönüş ve konumlar denenir; yığın yüksekliği, delikler,
# pürüzlülük ve silinen satırlara göre en iyisi seçilir. Sonra parça insan
# gibi adım adım döndürülüp kaydırılır.

const CPU_STEP := [0.32, 0.20, 0.12, 0.06]        # saniye/hamle
const CPU_SLIP := [0.35, 0.15, 0.06, 0.0]         # en iyi yerine başka yer seçme olasılığı
const CPU_POOL := [4, 3, 2, 1]


func cpu_plan(P: Dictionary) -> Dictionary:
	var p: Dictionary = P["p"]
	var lh := region(P)
	var d: int = P["dir"]
	var opts: Array = []
	var m: Array = p["m"]
	var seen: Dictionary = {}
	for r in range(4):
		var key := str(m)
		if not seen.has(key):
			seen[key] = true
			for x in range(-3, COLS + 1):
				var y: int = p["y"]
				if hit(P, m, x, y, S["board"]):
					continue
				while not hit(P, m, x, y + d, S["board"]):
					y += d
				opts.append({"rot": r, "x": x, "score": eval_place(P, m, x, y, lh, d)})
		m = rot(m)
	if opts.is_empty():
		return {"rot": 0, "x": p["x"]}
	opts.sort_custom(func(a, b): return a["score"] > b["score"])
	if randf() < CPU_SLIP[cpu_diff]:
		return opts[randi() % mini(CPU_POOL[cpu_diff], opts.size())]
	return opts[0]


func eval_place(P: Dictionary, m: Array, x: int, y: int, lh: Vector2i, d: int) -> float:
	var b: Array = (S["board"] as Array).duplicate(true)
	for ri in range(m.size()):
		for ci in range((m[ri] as Array).size()):
			if m[ri][ci] == 1:
				b[y + ri][x + ci] = {"t": "G", "a": 0}
	# tabandan uzaktan tabana doğru satırlar (dolu satırlar silineceği için atlanır)
	var lines := 0
	var rows_list: Array = []
	for k in range(lh.y - lh.x):
		var r: int = lh.x + k if d > 0 else lh.y - 1 - k
		if not (b[r] as Array).has(0):
			lines += 1
		else:
			rows_list.append(b[r])
	var h := rows_list.size()
	var heights: Array = []
	var holes := 0
	for c in range(COLS):
		var top := -1
		for k in range(h):
			var filled: bool = rows_list[k][c] is Dictionary
			if filled and top < 0:
				top = k
			elif not filled and top >= 0:
				holes += 1
		heights.append(0 if top < 0 else h - top)
	var agg := 0
	var bump := 0
	for c in range(COLS):
		agg += heights[c]
		if c > 0:
			bump += absi(int(heights[c]) - int(heights[c - 1]))
	return -0.51 * agg + 0.76 * lines - 0.36 * holes - 0.18 * bump


func cpu_tick(delta: float) -> void:
	var P: Dictionary = S["players"][1]
	if not live(P):
		return
	if cpu_state.get("plan") == null:
		cpu_state["plan"] = cpu_plan(P)
		cpu_state["rots"] = cpu_state["plan"]["rot"]
		cpu_state["t"] = CPU_STEP[cpu_diff]
		return
	cpu_state["t"] = float(cpu_state["t"]) - delta
	if float(cpu_state["t"]) > 0.0:
		return
	cpu_state["t"] = CPU_STEP[cpu_diff]
	var p: Dictionary = P["p"]
	if int(cpu_state["rots"]) > 0:
		rotate_piece(P)
		cpu_state["rots"] = int(cpu_state["rots"]) - 1
		return
	var tx: int = cpu_state["plan"]["x"]
	if int(p["x"]) != tx:
		var before: int = p["x"]
		move(P, 1 if tx > int(p["x"]) else -1)
		if int(p["x"]) == before:
			cpu_state["plan"]["x"] = before   # engel var, burada bırak
		return
	if cpu_diff >= 1:
		hard(P)
	else:
		soft(P)


# ---------------------------------------------------------------- döngü

func _process(delta: float) -> void:
	queue_redraw()
	if S.is_empty() or S["status"] != "play":
		return
	var dt := minf(delta * 1000.0, 100.0)
	S["time"] = float(S["time"]) + dt
	tick_buttons(delta)
	if S["boom"] != null:
		S["boom"]["t"] = float(S["boom"]["t"]) - dt
		if float(S["boom"]["t"]) <= 0.0:
			S["boom"] = null
	if S["anim"] != null:
		S["anim"]["t"] = float(S["anim"]["t"]) - dt
		if float(S["anim"]["t"]) <= 0.0:
			S["anim"] = null
		return
	if S["mode"] == "melt":
		S["melt_acc"] = float(S["melt_acc"]) + dt
		if float(S["melt_acc"]) >= 450.0:
			S["melt_acc"] = 0.0
			melt_tick(S["players"][0])
	if versus():
		var lv := 1 + int(float(S["time"]) / 40000.0)
		for P in S["players"]:
			P["level"] = lv
	if S["mode"] == "cpu":
		cpu_tick(delta)
	for P in S["players"]:
		if S["status"] != "play":
			break
		if float(P["clear_t"]) > 0.0:
			P["clear_t"] = float(P["clear_t"]) - dt
			if float(P["clear_t"]) <= 0.0:
				finish_clear(P)
			continue
		if P["p"] == null or S["mode"] == "puzzle":
			continue
		var iv := maxf(60.0, 800.0 - (int(P["level"]) - 1) * 70.0)
		var p: Dictionary = P["p"]
		if hit(P, p["m"], p["x"], int(p["y"]) + int(P["dir"])):
			P["lock_t"] = float(P["lock_t"]) + dt
			if float(P["lock_t"]) >= 500.0:
				lock(P)
		else:
			P["lock_t"] = 0.0
			P["fall"] = float(P["fall"]) + dt
			if float(P["fall"]) >= iv:
				P["fall"] = 0.0
				p["y"] = int(p["y"]) + int(P["dir"])


# ---------------------------------------------------------------- yerleşim

func layout() -> void:
	buttons.clear()
	var vs := versus()
	if vs:
		var rows: int = S["rows"]
		cell = floorf(minf((W - 40.0) / COLS, (H - 2 * 196.0) / rows))
		well = Rect2((W - cell * COLS) / 2.0, (H - cell * rows) / 2.0, cell * COLS, cell * rows)
		make_pad(1, Rect2(12, 16, W - 24, 100), true)
		make_pad(0, Rect2(12, H - 116, W - 24, 100), false)
	else:
		var top := 118.0
		var bottom := H - 180.0
		cell = floorf(minf((W - 2 * 96.0) / COLS, (bottom - top) / int(S["rows"])))
		well = Rect2((W - cell * COLS) / 2.0, top, cell * COLS, cell * int(S["rows"]))
		make_pad(0, Rect2(12, H - 168, W - 24, 112), false)


func make_pad(player: int, area: Rect2, flipped: bool) -> void:
	if S["mode"] == "cpu" and player == 1:
		return
	var acts: Array = []
	for a in BTN_ACT:
		if a[0] == "hold" and (versus() or S["mode"] == "puzzle"):
			continue
		acts.append(a)
	var n := acts.size()
	var gap := 8.0
	var bw := (area.size.x - gap * (n - 1)) / n
	for i in range(n):
		var idx := (n - 1 - i) if flipped else i
		var r := Rect2(area.position.x + idx * (bw + gap), area.position.y, bw, area.size.y)
		buttons.append({"rect": r, "player": player, "action": acts[i][0], "label": acts[i][1], "flip": flipped})


func pause_rect() -> Rect2:
	if versus():
		return Rect2(W - 70, H / 2.0 - 30, 60, 60)
	return Rect2(W - 72, 22, 60, 60)


# ---------------------------------------------------------------- dokunma

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var e := event as InputEventScreenTouch
		var p := e.position - position
		if e.pressed:
			touch_down(e.index, p)
		else:
			touch_up(e.index, p)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		touch_move(d.index, d.position - position)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if ui_page == "menu":
			Global.go("res://main_menu.tscn")
		elif ui_page == "diff":
			ui_page = "menu"
		elif S.get("status", "") == "play" or S.get("status", "") == "pause":
			toggle_pause()
		else:
			open_menu()
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if S.get("status", "") == "play":
			toggle_pause()


func touch_down(idx: int, p: Vector2) -> void:
	if ui_page == "menu":
		for i in range(menu_items().size()):
			if menu_item_rect(i).has_point(p):
				var it: Array = menu_items()[i]
				(it[1] as Callable).call()
				return
		return
	if ui_page == "diff":
		for i in range(5):
			if diff_rect(i).has_point(p):
				if i == 4:
					ui_page = "menu"
				else:
					cpu_diff = i
					new_game("cpu")
				return
		return
	if ui_page == "msg":
		var bs: Array = msg["buttons"]
		for i in range(bs.size()):
			if msg_button_rect(i, bs.size()).has_point(p):
				(bs[i][1] as Callable).call()
				return
		return
	if pause_rect().has_point(p):
		toggle_pause()
		return
	if S["status"] != "play":
		return
	for b in buttons:
		if (b["rect"] as Rect2).has_point(p):
			pressed[idx] = {"kind": "btn", "btn": b, "held": 0.0, "rep": 0.0}
			run_button(b)
			return
	if well.has_point(p):
		var P: Dictionary = S["players"][0]
		if versus() and p.y < well.position.y + int(S["mid"]) * cell:
			if S["mode"] == "cpu":
				return
			P = S["players"][1]
		pressed[idx] = {"kind": "board", "P": P, "x": p.x, "y": p.y, "sx": p.x, "sy": p.y, "t": Time.get_ticks_msec(), "moved": false}


func touch_move(idx: int, p: Vector2) -> void:
	if not pressed.has(idx):
		return
	var g: Dictionary = pressed[idx]
	if g["kind"] != "board":
		return
	var P: Dictionary = g["P"]
	var st := cell * 0.9
	while p.x - float(g["x"]) >= st:
		move(P, 1)
		g["x"] = float(g["x"]) + st
		g["moved"] = true
	while float(g["x"]) - p.x >= st:
		move(P, -1)
		g["x"] = float(g["x"]) - st
		g["moved"] = true
	while (p.y - float(g["y"])) * int(P["dir"]) >= st:
		soft(P)
		g["y"] = float(g["y"]) + st * int(P["dir"])
		g["moved"] = true


func touch_up(idx: int, p: Vector2) -> void:
	if not pressed.has(idx):
		return
	var g: Dictionary = pressed[idx]
	pressed.erase(idx)
	if g["kind"] != "board":
		return
	var P: Dictionary = g["P"]
	var dt := maxf(float(Time.get_ticks_msec() - int(g["t"])), 1.0)
	var dx := p.x - float(g["sx"])
	var dy := (p.y - float(g["sy"])) * int(P["dir"])
	if dy > cell * 2.5 and dy > absf(dx) * 1.5 and dy / dt > 0.9:
		hard(P)
	elif not g["moved"] and absf(dx) < 10.0 and absf(p.y - float(g["sy"])) < 10.0 and dt < 300.0:
		rotate_piece(P)


func run_button(b: Dictionary) -> void:
	var P: Dictionary = S["players"][b["player"]]
	var side := 1 if int(b["player"]) == 1 else -1
	match b["action"]:
		"left":
			move(P, side)
		"right":
			move(P, -side)
		"rot":
			rotate_piece(P)
		"soft":
			soft(P)
		"drop":
			hard(P)
		"hold":
			do_hold(P)


func tick_buttons(delta: float) -> void:
	for idx in pressed.keys():
		var g: Dictionary = pressed[idx]
		if g["kind"] != "btn":
			continue
		var a: String = g["btn"]["action"]
		if a != "left" and a != "right" and a != "soft":
			continue
		g["held"] = float(g["held"]) + delta
		if float(g["held"]) < 0.17:
			continue
		g["rep"] = float(g["rep"]) + delta
		var every := 0.04 if a == "soft" else 0.055
		while float(g["rep"]) >= every:
			g["rep"] = float(g["rep"]) - every
			run_button(g["btn"])


# ---------------------------------------------------------------- menü

func menu_items() -> Array:
	var out: Array = []
	for m in MODES:
		var key: String = m[0]
		if key == "cpu":
			out.append([m, func(): ui_page = "diff"])
		else:
			out.append([m, func(): new_game(key)])
	out.append([["back", "Ana Menü", "Oyun salonuna dön.", "", ""], func(): Global.go("res://main_menu.tscn")])
	return out


func menu_item_rect(i: int) -> Rect2:
	return Rect2(40, 196 + i * 104, W - 80, 94)


func diff_rect(i: int) -> Rect2:
	return Rect2(110, 340 + i * 120, W - 220, 100)


func msg_button_rect(i: int, n: int) -> Rect2:
	var w := (W - 120 - 16 * (n - 1)) / n
	return Rect2(60 + i * (w + 16), 700, w, 90)


# ---------------------------------------------------------------- çizim

func block(p: Vector2, s: float, col: Color, a: float = 1.0, f: float = 0.0, t: String = "") -> void:
	if t == "B":
		var c := p + Vector2(s * 0.45, s * 0.56)
		var r := s * 0.36
		draw_circle(c, r, Color(col, a), true, -1.0, true)
		draw_arc(c, r, 0, TAU, 24, Color(ACC, a), maxf(1.5, s * 0.07), true)
		draw_circle(c - Vector2(r, r) * 0.35, r * 0.25, Color(1, 1, 1, 0.35 * a), true, -1.0, true)
		draw_line(c + Vector2(r * 0.6, -r * 0.6), p + Vector2(s * 0.92, s * 0.16), Color(INK, a), maxf(1.5, s * 0.06))
		draw_circle(p + Vector2(s * 0.9, s * 0.14), s * 0.1, Color("ff9a3c", a), true, -1.0, true)
		return
	if f > 0.0:
		# eriyen blok: köşeleri yuvarlanır, alttan damlar
		var rr := s * 0.45 * f
		var cc := Color(col, a)
		draw_rect(Rect2(p.x + rr, p.y, s - 2 * rr, s), cc)
		draw_rect(Rect2(p.x, p.y + rr, s, s - 2 * rr), cc)
		for corner in [Vector2(rr, rr), Vector2(s - rr, rr), Vector2(rr, s - rr), Vector2(s - rr, s - rr)]:
			draw_circle(p + corner, rr, cc, true, -1.0, true)
		draw_circle(p + Vector2(s * 0.32, s * 0.3), s * 0.12, Color(1, 1, 1, (0.3 - 0.15 * f) * a), true, -1.0, true)
		draw_set_transform(p + Vector2(s * 0.55, s), 0.0, Vector2(1.0, 1.8 * f + 0.01))
		draw_circle(Vector2.ZERO, s * 0.12, Color(col, a * f), true, -1.0, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	draw_rect(Rect2(p, Vector2(s, s)), Color(col, a))
	var e := maxf(2.0, s * 0.14)
	draw_rect(Rect2(p, Vector2(s, e)), Color(1, 1, 1, 0.35 * a))
	draw_rect(Rect2(p, Vector2(e, s)), Color(1, 1, 1, 0.35 * a))
	draw_rect(Rect2(p + Vector2(0, s - e), Vector2(s, e)), Color(0, 0, 0, 0.28 * a))
	draw_rect(Rect2(p + Vector2(s - e, 0), Vector2(e, s)), Color(0, 0, 0, 0.28 * a))


func _draw() -> void:
	draw_rect(Rect2(-2000, -2000, W + 4000, H + 4000), BG)
	if S.is_empty():
		return
	draw_game()
	if ui_page == "menu":
		draw_menu()
	elif ui_page == "diff":
		draw_diff()
	elif ui_page == "msg":
		draw_msg()


func draw_game() -> void:
	var vs := versus()
	var R: int = S["rows"]
	# kuyu
	draw_rect(well.grow(9), Color(0.47, 0.39, 1.0, 0.08))
	draw_rect(well.grow(3), LINE)
	draw_rect(well, WELL)
	if vs:
		var mid: int = S["mid"]
		draw_rect(Rect2(well.position, Vector2(well.size.x, mid * cell)), Color(P2C, 0.08))
		draw_rect(Rect2(well.position + Vector2(0, mid * cell), Vector2(well.size.x, (R - mid) * cell)), Color(ACC, 0.06))
	for c in range(1, COLS):
		draw_line(well.position + Vector2(c * cell, 0), well.position + Vector2(c * cell, well.size.y), Color(1, 1, 1, 0.05), 1.0)
	for r in range(1, R):
		draw_line(well.position + Vector2(0, r * cell), well.position + Vector2(well.size.x, r * cell), Color(1, 1, 1, 0.05), 1.0)
	var ao := 0.0
	if S["anim"] != null:
		ao = float(S["anim"]["off"]) * (float(S["anim"]["t"]) / float(S["anim"]["T"]))
	var board: Array = S["board"]
	for r in range(R):
		for c in range(COLS):
			var b = board[r][c]
			if not (b is Dictionary):
				continue
			var f := 0.0
			if S["mode"] == "melt":
				f = clampf((float(S["time"]) - float(b["a"]) - (MELT - 6000.0)) / 6000.0, 0.0, 1.0)
			block(well.position + Vector2(c * cell + 1, (r + ao) * cell + 1), cell - 2, COL[b["t"]], 1.0, f, b["t"])
	for P in S["players"]:
		var cr: Array = P["clear_rows"]
		if not cr.is_empty():
			var al := 0.35 + 0.6 * sin(float(P["clear_t"]) / 220.0 * PI)
			for r in cr:
				draw_rect(Rect2(well.position + Vector2(0, int(r) * cell), Vector2(well.size.x, cell)), Color(1, 1, 1, al))
	if vs:
		var y := well.position.y + int(S["mid"]) * cell
		var x := 0.0
		while x < well.size.x:
			draw_rect(Rect2(well.position.x + x, y - 1, 7, 2), Color(INK, 0.85))
			x += 12.0
	if S["mode"] == "flip" and S["status"] != "menu":
		var P0: Dictionary = S["players"][0]
		var d: int = P0["dir"]
		var y2 := well.position.y + (6.0 if d > 0 else well.size.y - 6.0)
		for xx in [0.2, 0.5, 0.8]:
			var cx2: float = well.position.x + well.size.x * xx
			draw_colored_polygon(PackedVector2Array([Vector2(cx2 - 6, y2 - 3 * d), Vector2(cx2 + 6, y2 - 3 * d), Vector2(cx2, y2 + 4 * d)]), Color(ACC, 0.55))
	for P in S["players"]:
		if P["p"] == null:
			continue
		var p: Dictionary = P["p"]
		var gy: int = p["y"] if S["status"] == "menu" else ghost_y(P)
		var m: Array = p["m"]
		var col: Color = COL[p["t"]]
		for ri in range(m.size()):
			for ci in range((m[ri] as Array).size()):
				if m[ri][ci] == 1:
					draw_rect(Rect2(well.position + Vector2((int(p["x"]) + ci) * cell + 3, (gy + ri) * cell + 3), Vector2(cell - 6, cell - 6)), Color(col, 0.55), false, 2.0)
		for ri in range(m.size()):
			for ci in range((m[ri] as Array).size()):
				if m[ri][ci] == 1:
					block(well.position + Vector2((int(p["x"]) + ci) * cell + 1, (int(p["y"]) + ri) * cell + 1), cell - 2, col, 1.0, 0.0, p["t"])
	if S["boom"] != null:
		var k := 1.0 - float(S["boom"]["t"]) / 420.0
		var bc := well.position + Vector2((int(S["boom"]["x"]) + 0.5) * cell, (int(S["boom"]["y"]) + 0.5) * cell)
		draw_circle(bc, cell * (0.5 + 2.0 * k), Color(ACC, 1.0 - k), true, -1.0, true)
		draw_circle(bc, cell * (0.3 + 1.3 * k), Color("ff4d5e", 1.0 - k), true, -1.0, true)
	if S["mode"] == "dark" and S["status"] != "menu":
		draw_darkness()
	if vs:
		draw_versus_ui()
	else:
		draw_single_ui()
	draw_pads()
	var pr := pause_rect()
	if S["status"] != "menu":
		draw_rect(pr, CASE)
		draw_rect(pr, LINE, false, 2.0)
		var c := pr.get_center()
		draw_rect(Rect2(c.x - 10, c.y - 13, 7, 26), INK)
		draw_rect(Rect2(c.x + 3, c.y - 13, 7, 26), INK)


func draw_darkness() -> void:
	var P: Dictionary = S["players"][0]
	var fl := sin(float(P["clear_t"]) / 220.0 * PI) if float(P["clear_t"]) > 0.0 else 0.0
	var l := well.position + Vector2(well.size.x / 2.0, cell * 2.0)
	if P["p"] != null:
		var p: Dictionary = P["p"]
		l = well.position + Vector2((int(p["x"]) + (p["m"][0] as Array).size() / 2.0) * cell, (int(p["y"]) + (p["m"] as Array).size() / 2.0) * cell)
	var half := cell / 2.0
	var R: int = S["rows"]
	for r in range(R * 2):
		for c in range(COLS * 2):
			var ctr := well.position + Vector2((c + 0.5) * half, (r + 0.5) * half)
			var a := clampf((ctr.distance_to(l) - cell * 1.6) / (cell * 2.6), 0.0, 1.0) * 0.97 * (1.0 - fl)
			if a > 0.01:
				draw_rect(Rect2(ctr - Vector2(half, half) / 2.0, Vector2(half, half) + Vector2(0.6, 0.6)), Color(0.024, 0.02, 0.055, a))


func stat_box(r: Rect2, label: String, value: String) -> void:
	draw_rect(r, CASE)
	draw_rect(r, LINE, false, 1.5)
	draw_string(font, r.position + Vector2(10, 22), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, DIM)
	draw_string(font, r.position + Vector2(10, 50), value, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 14, 22, INK)


func mode_info() -> Array:
	for m in MODES:
		if m[0] == S["mode"]:
			return m
	return MODES[0]


func draw_single_ui() -> void:
	var A: Dictionary = S["players"][0]
	var m := mode_info()
	var pz: bool = S["mode"] == "puzzle"
	draw_string(font, Vector2(16, 48), "Tetris", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, ACC)
	var ml: String = m[1]
	if S["status"] == "menu":
		ml = "Mod seç"
	elif S["mode"] == "flip":
		ml += " · ↓" if int(A["dir"]) > 0 else " · ↑"
	draw_string(font, Vector2(16, 76), ml, HORIZONTAL_ALIGNMENT_LEFT, 150, 15, DIM)
	var labels := ["Bölüm", "Parça", "Hedef"] if pz else ["Skor", "Seviye", "Satır"]
	var vals: Array = []
	if pz:
		var qn: int = (A["queue"] as Array).size() + (1 if A["p"] != null else 0)
		vals = ["%d/%d" % [int(S["lvl"]) + 1, LV.size()], str(qn), "%d/%d" % [mini(int(A["lines"]), int(S["goal"])), int(S["goal"])]]
	else:
		vals = [str(A["score"]), str(A["level"]), str(A["lines"])]
	for i in range(3):
		stat_box(Rect2(176 + i * 152, 18, 144, 66), labels[i], vals[i])
	# tut ve sıradaki
	var lx := 12.0
	var rx := W - 12.0 - 80.0
	var hb := Rect2(lx, well.position.y, 80, 124)
	if not pz:
		draw_rect(hb, CASE)
		draw_rect(hb, LINE, false, 1.5)
		draw_string(font, hb.position + Vector2(0, 22), "Tut", HORIZONTAL_ALIGNMENT_CENTER, hb.size.x, 15, DIM)
		mini_piece(A["hold"], Rect2(hb.position + Vector2(6, 30), Vector2(68, 86)), S["status"] == "play" and not A["can_hold"])
	var bb := Rect2(lx, well.end.y - 86, 80, 86)
	draw_rect(bb, CASE)
	draw_rect(bb, LINE, false, 1.5)
	draw_string(font, bb.position + Vector2(0, 24), "İlerleme" if pz else "Rekor", HORIZONTAL_ALIGNMENT_CENTER, bb.size.x, 14, DIM)
	var bv := "%d/%d" % [puz + 1, LV.size()] if pz else str(maxi(int(best.get(S["mode"], 0)), 0 if S["status"] == "menu" else int(A["score"])))
	draw_string(font, bb.position + Vector2(0, 60), bv, HORIZONTAL_ALIGNMENT_CENTER, bb.size.x, 18, INK)
	var nb := Rect2(rx, well.position.y, 80, 330)
	draw_rect(nb, CASE)
	draw_rect(nb, LINE, false, 1.5)
	draw_string(font, nb.position + Vector2(0, 22), "Sıradaki", HORIZONTAL_ALIGNMENT_CENTER, nb.size.x, 15, DIM)
	var q: Array = (A["queue"] as Array).slice(0, 3)
	for i in range(q.size()):
		var t = q[i]
		if S["mode"] == "hidden" and S["status"] != "menu" and i == 0:
			t = "?"
		mini_piece(t, Rect2(nb.position + Vector2(6, 32 + i * 98), Vector2(68, 90)), false)
	if S["status"] != "menu":
		var hint: String = m[3]
		draw_string(font, Vector2(0, H - 30), hint, HORIZONTAL_ALIGNMENT_CENTER, W, 15, DIM)


func draw_versus_ui() -> void:
	var names := pnames()
	for P in S["players"]:
		var top := int(P["id"]) == 1
		var y := 150.0 if top else H - 132.0
		var col: Color = P2C if top else ACC
		var line := "%s   Skor %d" % [names[P["id"]], P["score"]]
		if top:
			draw_set_transform(Vector2(W / 2.0, y - 8), PI, Vector2.ONE)
			draw_string(font, Vector2(-W / 2.0 + 20, 6), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, col)
			mini_piece((P["queue"] as Array)[0] if not (P["queue"] as Array).is_empty() else null, Rect2(W / 2.0 - 70, -16, 46, 34), false)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			draw_string(font, Vector2(20, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, col)
			mini_piece((P["queue"] as Array)[0] if not (P["queue"] as Array).is_empty() else null, Rect2(W - 70, y - 24, 46, 34), false)
	if S["mode"] == "cpu":
		draw_set_transform(Vector2(W / 2.0, 70), PI, Vector2.ONE)
		draw_string(font, Vector2(-W / 2.0, 6), "Bilgisayar (%s) oynuyor" % Global.DIFFICULTY_NAMES[cpu_diff], HORIZONTAL_ALIGNMENT_CENTER, W, 22, P2C)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func mini_piece(t, area: Rect2, dim: bool) -> void:
	if t == null:
		return
	if t == "?":
		draw_string(font, Vector2(area.position.x, area.get_center().y + 16), "?", HORIZONTAL_ALIGNMENT_CENTER, area.size.x, 44, Color("b264f0"))
		return
	var m: Array = []
	for r in SH[t]:
		if (r as Array).has(1):
			m.append(r)
	var w: int = (m[0] as Array).size()
	var s := floorf(minf(area.size.x / maxf(w, 3), area.size.y / maxf(m.size(), 2)))
	s = minf(s, 22.0)
	var o := area.get_center() - Vector2(w * s, m.size() * s) / 2.0
	for ri in range(m.size()):
		for ci in range(w):
			if m[ri][ci] == 1:
				block(o + Vector2(ci * s, ri * s), s - 1, COL[t], 0.35 if dim else 1.0, 0.0, t)


func draw_pads() -> void:
	for b in buttons:
		var r: Rect2 = b["rect"]
		var on := false
		for k in pressed.keys():
			var g: Dictionary = pressed[k]
			if g["kind"] == "btn" and g["btn"] == b:
				on = true
		var drop: bool = b["action"] == "drop"
		var col := (P2C if int(b["player"]) == 1 else ACC) if drop else (BTN2 if on else BTN)
		var rr := r if not on else Rect2(r.position + Vector2(0, 2), r.size)
		draw_rect(rr, col)
		draw_rect(Rect2(rr.position + Vector2(0, rr.size.y - 5), Vector2(rr.size.x, 5)), Color(0, 0, 0, 0.35))
		var flip: bool = b["flip"]
		var c := rr.get_center()
		draw_set_transform(c, PI if flip else 0.0, Vector2.ONE)
		var ink := Color("1a1530") if drop else INK
		draw_button_icon(b["action"], ink, P_dir_for(b))
		draw_string(font, Vector2(-rr.size.x / 2.0, rr.size.y / 2.0 - 12), b["label"], HORIZONTAL_ALIGNMENT_CENTER, rr.size.x, 14, ink)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func P_dir_for(b: Dictionary) -> int:
	if S["mode"] == "flip" and int(b["player"]) == 0:
		return int(S["players"][0]["dir"])
	return 1


func draw_button_icon(a: String, ink: Color, d: int) -> void:
	var o := Vector2(0, -10)
	match a:
		"left":
			draw_colored_polygon(PackedVector2Array([o + Vector2(10, -12), o + Vector2(-10, 0), o + Vector2(10, 12)]), ink)
		"right":
			draw_colored_polygon(PackedVector2Array([o + Vector2(-10, -12), o + Vector2(10, 0), o + Vector2(-10, 12)]), ink)
		"soft":
			draw_colored_polygon(PackedVector2Array([o + Vector2(-12, -8 * d), o + Vector2(12, -8 * d), o + Vector2(0, 10 * d)]), ink)
		"drop":
			draw_line(o + Vector2(0, -12 * d), o + Vector2(0, 6 * d), ink, 4.0)
			draw_colored_polygon(PackedVector2Array([o + Vector2(-9, 0), o + Vector2(9, 0), o + Vector2(0, 10 * d)]), ink)
			draw_line(o + Vector2(-12, 14 * d), o + Vector2(12, 14 * d), ink, 4.0)
		"rot":
			draw_arc(o, 11, -PI * 0.2, PI * 1.5, 20, ink, 3.5, true)
			draw_colored_polygon(PackedVector2Array([o + Vector2(4, -16), o + Vector2(14, -10), o + Vector2(4, -4)]), ink)
		"hold":
			draw_rect(Rect2(o - Vector2(11, 11), Vector2(22, 22)), ink, false, 3.0)
			draw_line(o - Vector2(6, 0), o + Vector2(6, 0), ink, 3.0)


func card(r: Rect2) -> void:
	draw_rect(Rect2(-2000, -2000, W + 4000, H + 4000), Color(0.04, 0.035, 0.086, 0.6))
	draw_rect(r.grow(2), LINE)
	draw_rect(r, Color("1b1834"))


func draw_menu() -> void:
	var items := menu_items()
	var r := Rect2(24, 96, W - 48, 100 + items.size() * 104 + 10)
	card(r)
	draw_string(font, Vector2(40, 150), "Tetris", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, ACC)
	draw_string(font, Vector2(40, 182), "Bir mod seç.", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, DIM)
	for i in range(items.size()):
		var m: Array = items[i][0]
		var ir := menu_item_rect(i)
		draw_rect(ir, CASE)
		draw_rect(ir, LINE, false, 1.5)
		if m[4] != "":
			mini_piece(m[4], Rect2(ir.position + Vector2(10, 14), Vector2(62, 62)), false)
		draw_string(font, ir.position + Vector2(86, 34), m[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, INK)
		var desc: String = m[2]
		if m[0] == "puzzle":
			desc += " Bölüm %d/%d." % [puz + 1, LV.size()]
		draw_multiline_string(font, ir.position + Vector2(86, 58), desc, HORIZONTAL_ALIGNMENT_LEFT, ir.size.x - 96, 14, 2, DIM)
		if best.has(m[0]):
			draw_string(font, ir.position + Vector2(ir.size.x - 190, 34), "Rekor: %d" % int(best[m[0]]), HORIZONTAL_ALIGNMENT_RIGHT, 180, 15, ACC)


func draw_diff() -> void:
	card(Rect2(60, 200, W - 120, 760))
	draw_string(font, Vector2(0, 270), "Bilgisayarın zorluğu", HORIZONTAL_ALIGNMENT_CENTER, W, 30, ACC)
	for i in range(5):
		var r := diff_rect(i)
		draw_rect(r, ACC if i < 4 else BTN)
		var label: String = Global.DIFFICULTY_NAMES[i] if i < 4 else "Geri"
		draw_string(font, Vector2(r.position.x, r.position.y + 62), label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 30, Color("1a1530") if i < 4 else INK)


func draw_msg() -> void:
	card(Rect2(40, 420, W - 80, 420))
	draw_string(font, Vector2(70, 500), msg["title"], HORIZONTAL_ALIGNMENT_LEFT, W - 140, 40, ACC)
	draw_multiline_string(font, Vector2(70, 550), msg["text"], HORIZONTAL_ALIGNMENT_LEFT, W - 140, 20, 3, DIM)
	var bs: Array = msg["buttons"]
	for i in range(bs.size()):
		var r := msg_button_rect(i, bs.size())
		var alt: bool = bs[i].size() > 2 and bs[i][2]
		draw_rect(r, BTN if alt else ACC)
		draw_string(font, Vector2(r.position.x, r.position.y + 58), bs[i][0], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 24, INK if alt else Color("1a1530"))
