extends Node2D
# Basket Atışı — iki oyuncu (ya da oyuncu ve bilgisayar) her turda sahanın
# rastgele bir noktasından, AYNI yerden sırayla atış yapar. 10 tur sonunda
# çok basket atan kazanır; eşitlikte uzatma turları.
# Atış: topu tutup geriye (potanın tersine) çek ve bırak, sapan gibi.
# Çekme yönü nişan, çekme uzunluğu güç. Çekerken topun izleyeceği yolun
# ilk kısmı noktalarla gösterilir.

const W := 720.0
const H := 1280.0
const HOOP_Z := 1.575           # çemberin sahadaki yeri (dip çizgiden metre)
const RIM := Vector2(360, 420)  # çemberin ekrandaki merkezi
const RIM_RX := 24.0
const RIM_RY := 7.0
const BOARD := Rect2(272, 318, 176, 104)
const ROUNDS := 10
const BALL_R := 30.0

enum State { AIM, FLIGHT, RESULT, OVER }

var font: Font
var court_tex: Texture2D = preload("res://assets/basket_saha.png")
var shade_tex: Texture2D = preload("res://assets/top_golge.png")
var colors := [Color("e03131"), Color("1f6feb")]
var pause_rect := Rect2(W - 86, 26, 70, 70)
var pause_items := ["Devam Et", "Yeniden Başla", "Menü"]

var state: int = State.AIM
var paused := false
var cpu := [false, false]
var difficulty := 1
var results: Array = [[], []]
var round_i := 0
var shooter := 0
var winner := -1

var spot_m := Vector2.ZERO      # (x metre, z metre)
var spot_px := Vector2.ZERO
var dist := 0.0

# atış
var swipe: Array = []
var swipe_touch := -1
var lat := 0.0                  # sağ/sol sapma (metre, + sağ)
var depth := 0.0                # kısa/uzun sapma (metre, + uzun)
var kind := ""                  # swish, rim_in, board_in, rim_out, board_out, miss
var outcome := ""
var t := 0.0
var flight_time := 1.0
var arc_h := 300.0
var end_px := Vector2.ZERO
var age := 0.0
var result_timer := 0.0
var cpu_timer := 0.0
var net_wobble := 0.0


func _ready() -> void:
	font = ThemeDB.fallback_font
	center_on_screen()
	get_viewport().size_changed.connect(center_on_screen)
	cpu[1] = Global.vs_cpu
	difficulty = Global.difficulty
	reset_match()


func center_on_screen() -> void:
	position = ((get_viewport_rect().size - Vector2(W, H)) / 2.0).floor()


# Saha metresi -> ekran (araclar/dokular.py b_proj ile aynı)
func proj(xm: float, zm: float) -> Vector2:
	var y := 480.0 + zm * 95.0 - zm * zm * 2.0
	var s := 55.0 + zm * 7.0
	return Vector2(360.0 + xm * s, y)


func reset_match() -> void:
	results = [[], []]
	round_i = 0
	winner = -1
	paused = false
	new_round()


func first_shooter(r: int) -> int:
	return r % 2


func new_round() -> void:
	pick_spot()
	shooter = first_shooter(round_i)
	new_shot()


func pick_spot() -> void:
	# Turlar ilerledikçe uzaklık artma eğiliminde; her seferinde farklı yer.
	for k in range(200):
		var lo := lerpf(2.2, 4.0, minf(round_i / 9.0, 1.0))
		var hi := lerpf(4.5, 7.6, minf(round_i / 9.0, 1.0))
		var d := randf_range(lo, hi)
		var phi := deg_to_rad(randf_range(-78.0, 78.0))
		var m := Vector2(d * sin(phi), HOOP_Z + d * cos(phi))
		var p := proj(m.x, m.y)
		if p.x > 70.0 and p.x < 650.0 and m.y > 0.7 and m.y < 8.7:
			spot_m = m
			spot_px = p
			dist = d
			return
	spot_m = Vector2(0, HOOP_Z + 4.6)
	spot_px = proj(spot_m.x, spot_m.y)
	dist = 4.6


func new_shot() -> void:
	state = State.AIM
	t = 0.0
	age = 0.0
	outcome = ""
	kind = ""
	swipe.clear()
	swipe_touch = -1
	cpu_timer = 1.0


func pname(i: int) -> String:
	if cpu[i]:
		return "Bilgisayar"
	return "%d. Oyuncu" % (i + 1)


func baskets(i: int) -> int:
	var n := 0
	for r in results[i]:
		if r:
			n += 1
	return n


# ---------------------------------------------------------------- dokunma

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var e := event as InputEventScreenTouch
		if e.pressed:
			touch_down(e.index, e.position - position)
		else:
			touch_up(e.index, e.position - position)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == swipe_touch:
			swipe[1] = d.position - position


func touch_down(idx: int, p: Vector2) -> void:
	if state == State.OVER or paused:
		tap_menu(p)
		return
	if pause_rect.has_point(p):
		paused = true
		return
	if state == State.AIM and not cpu[shooter] and p.distance_to(spot_px + Vector2(0, -BALL_R)) < 130.0 and swipe_touch == -1:
		swipe_touch = idx
		swipe = [p, p]


func touch_up(idx: int, p: Vector2) -> void:
	if idx != swipe_touch:
		return
	swipe_touch = -1
	var start: Vector2 = swipe[0]
	var u := start - p
	swipe.clear()
	if u.length() < 30.0 or u.y > -10.0:
		return
	var e := pull_errors(u)
	shoot(e.x, e.y)


const MAX_PULL := 400.0


# Ne kadar çekmek gerekir (mesafeye göre)
func needed_pull() -> float:
	return 70.0 + dist * 32.0


# Çekme vektörünü sapmaya çevir: x = sağ/sol (m), y = kısa/uzun (m)
func pull_errors(u: Vector2) -> Vector2:
	u = u.limit_length(MAX_PULL)
	var ideal := (RIM - spot_px).angle()
	var dth := angle_difference(ideal, u.angle())
	return Vector2(sin(dth) * dist * 0.55, (u.length() / needed_pull() - 1.0) * 2.2)


func end_point(l: float, dp: float) -> Vector2:
	return RIM + Vector2(clampf(l / 0.23, -6.0, 6.0) * RIM_RX, clampf(-dp * 55.0, -140.0, 260.0))


func tap_menu(p: Vector2) -> void:
	if state == State.OVER:
		if menu_rect(0).has_point(p):
			reset_match()
		elif menu_rect(1).has_point(p):
			Global.go("res://mode_menu.tscn")
		return
	for i in range(3):
		if menu_rect(i).has_point(p):
			if i == 0:
				paused = false
			elif i == 1:
				reset_match()
			else:
				Global.go("res://mode_menu.tscn")


func menu_rect(i: int) -> Rect2:
	return Rect2(150, 600 + i * 120, 420, 96)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if state == State.OVER:
			Global.go("res://mode_menu.tscn")
		else:
			paused = not paused


# ---------------------------------------------------------------- atış

func shoot(l: float, dp: float) -> void:
	lat = l
	depth = dp
	var r := Vector2(lat, depth).length()
	if r < 0.10:
		kind = "swish"
	elif r < 0.19:
		kind = "rim_in" if randf() < 0.65 else "rim_out"
	elif r < 0.30:
		kind = "rim_in" if randf() < 0.2 else "rim_out"
	elif depth > 0.25 and depth < 0.65 and absf(lat) < 0.35:
		kind = "board_in" if randf() < 0.35 else "board_out"
	else:
		kind = "miss"
	match kind:
		"swish":
			outcome = "Basket! Filelere değdi sadece"
		"rim_in":
			outcome = "Çembere çarpıp girdi!"
		"board_in":
			outcome = "Panyadan basket!"
		"rim_out":
			outcome = "Çemberden döndü"
		"board_out":
			outcome = "Panyadan döndü"
		_:
			if absf(depth) > absf(lat):
				outcome = "Kısa kaldı" if depth < 0.0 else "Uzun gitti"
			else:
				outcome = "Sağa kaçtı" if lat > 0.0 else "Sola kaçtı"
	flight_time = 0.75 + dist * 0.05
	arc_h = 170.0 + dist * 22.0
	end_px = end_point(lat, depth)
	if kind == "board_in" or kind == "board_out":
		end_px.y = RIM.y - (RIM.y - BOARD.position.y) * 0.5
	t = 0.0
	state = State.FLIGHT


func made() -> bool:
	return kind == "swish" or kind == "rim_in" or kind == "board_in"


func cpu_shoot() -> void:
	var base: float = [0.45, 0.58, 0.70, 0.82][difficulty]
	var p := clampf(base - 0.06 * (dist - 2.0), 0.15, 0.95)
	var a := randf() * TAU
	var r: float
	if randf() < p:
		r = randf_range(0.0, 0.12)
	else:
		r = randf_range(0.24, 0.9)
	shoot(cos(a) * r, sin(a) * r)


func _physics_process(delta: float) -> void:
	if paused or state == State.OVER:
		return
	step(delta)


func step(delta: float) -> void:
	net_wobble = maxf(net_wobble - delta * 2.0, 0.0)
	if state == State.AIM and cpu[shooter]:
		cpu_timer -= delta
		if cpu_timer <= 0.0:
			cpu_shoot()
	elif state == State.FLIGHT:
		t = minf(t + delta / flight_time, 1.0)
		if t >= 1.0:
			state = State.RESULT
			age = 0.0
			result_timer = 1.7
			results[shooter].append(made())
			if made():
				net_wobble = 1.0
			Global.vibrate(70 if made() else 30)
	elif state == State.RESULT:
		age += delta
		result_timer -= delta
		if result_timer <= 0.0:
			next_turn()


func next_turn() -> void:
	var a: int = results[0].size()
	var b: int = results[1].size()
	if a == b:
		# tur bitti
		round_i += 1
		if round_i >= ROUNDS and baskets(0) != baskets(1):
			winner = 0 if baskets(0) > baskets(1) else 1
			state = State.OVER
			return
		new_round()
	else:
		shooter = 1 - shooter
		new_shot()


# ---------------------------------------------------------------- çizim

func _process(_delta: float) -> void:
	queue_redraw()


func ball_pos() -> Vector2:
	if state == State.AIM:
		return spot_px + Vector2(0, -BALL_R - 6)
	var start := spot_px + Vector2(0, -BALL_R - 6)
	if state == State.FLIGHT:
		var p := start.lerp(end_px, t)
		p.y -= arc_h * 4.0 * t * (1.0 - t)
		return p
	# RESULT / OVER: sonuca göre hareket
	var a := minf(age, 1.2)
	match kind:
		"swish", "rim_in":
			var drop := RIM + Vector2(0, -2)
			if kind == "rim_in" and a < 0.25:
				return end_px.lerp(drop, a / 0.25) + Vector2(0, -sin(a / 0.25 * PI) * 22.0)
			var k := a - (0.25 if kind == "rim_in" else 0.0)
			return drop + Vector2(0, k * 260.0 + k * k * 600.0)
		"board_in":
			if a < 0.2:
				return end_px.lerp(RIM, a / 0.2)
			var k2 := a - 0.2
			return RIM + Vector2(0, k2 * 260.0 + k2 * k2 * 600.0)
		"rim_out", "board_out":
			var side := 1.0 if lat >= 0.0 else -1.0
			return end_px + Vector2(side * a * 260.0, -a * 160.0 + a * a * 900.0)
		_:
			return end_px + Vector2(signf(lat) * a * 60.0, a * a * 1100.0)


func ball_size() -> float:
	if state == State.AIM:
		return BALL_R
	if state == State.FLIGHT:
		return lerpf(BALL_R, 13.0, t)
	return 13.0


func _draw() -> void:
	draw_rect(Rect2(-2000, -2000, W + 4000, 2300), Color("10131d"))
	draw_rect(Rect2(-2000, 300, W + 4000, 3000), Color("a8743f"))
	draw_texture(court_tex, Vector2.ZERO)

	# atış noktası
	var col: Color = colors[shooter]
	draw_set_transform(spot_px, 0.0, Vector2(1.0, 0.35))
	draw_circle(Vector2.ZERO, 46, Color(col, 0.35))
	draw_arc(Vector2.ZERO, 46, 0, TAU, 40, col, 5.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_string(font, spot_px + Vector2(-80, 46), "%.1f m" % dist, HORIZONTAL_ALIGNMENT_CENTER, 160, 22, Color.WHITE)

	# pota: direk, pano, arka çember
	draw_rect(Rect2(354, BOARD.end.y, 12, 170), Color("3a3f4a"))
	draw_rect(BOARD, Color(1, 1, 1, 0.85))
	draw_rect(BOARD, Color("c8ccd4"), false, 5.0)
	draw_rect(Rect2(RIM.x - 34, BOARD.end.y - 50, 68, 46), Color("e03131"), false, 3.0)
	draw_ellipse_arc(RIM, RIM_RX, RIM_RY, PI, TAU, Color("d9480f"), 4.0)

	# top
	var bp := ball_pos()
	var bs := ball_size()
	if state == State.AIM or (state == State.FLIGHT and t < 0.4):
		draw_set_transform(spot_px + Vector2(4, 0), 0.0, Vector2(1.0, 0.3))
		draw_circle(Vector2.ZERO, bs, Color(0, 0, 0, 0.3))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_basketball(bp, bs)

	# file ve ön çember
	draw_net()
	draw_ellipse_arc(RIM, RIM_RX, RIM_RY, 0.0, PI, Color("ff6a1a"), 4.0)

	if swipe.size() == 2 and state == State.AIM:
		draw_aim_guide()

	draw_hud()
	if state == State.RESULT:
		var good := made()
		draw_rect(Rect2(-2000, 640, W + 4000, 120), Color(0, 0, 0, 0.5))
		draw_string(font, Vector2(0, 718), outcome, HORIZONTAL_ALIGNMENT_CENTER, W, 44, Color("f5c518") if good else Color.WHITE)
	if state == State.OVER:
		overlay("%s kazandı!" % pname(winner), "%d - %d basket" % [baskets(0), baskets(1)], ["Rövanş", "Menü"])
	elif paused:
		overlay("Duraklatıldı", "", pause_items)


# Çekerken: lastik çizgisi, güç göstergesi ve topun yolunun ilk %65'i
func draw_aim_guide() -> void:
	var start: Vector2 = swipe[0]
	var u: Vector2 = (start - swipe[1]).limit_length(MAX_PULL)
	var ball0 := spot_px + Vector2(0, -BALL_R - 6)
	draw_line(ball0, ball0 - u * 0.5, Color(1, 1, 1, 0.6), 4.0)
	if u.length() < 30.0 or u.y > -10.0:
		return
	var e := pull_errors(u)
	var endp := end_point(e.x, e.y)
	var arc := 170.0 + dist * 22.0
	for k in range(1, 17):
		var tt := k / 22.0
		var p := ball0.lerp(endp, tt)
		p.y -= arc * 4.0 * tt * (1.0 - tt)
		draw_circle(p, lerpf(7.0, 3.0, tt), Color(1, 1, 1, lerpf(0.9, 0.25, tt)), true, -1.0, true)
	# güç çubuğu (topun yanında)
	var ratio := u.length() / MAX_PULL
	var bar := Rect2(spot_px.x + 58, spot_px.y - 150, 18, 140)
	draw_rect(bar, Color(0, 0, 0, 0.45))
	draw_rect(Rect2(bar.position.x, bar.end.y - bar.size.y * ratio, bar.size.x, bar.size.y * ratio), Color("3ddc84").lerp(Color("ff4d4d"), ratio))
	draw_rect(bar, Color(1, 1, 1, 0.6), false, 2.0)
	draw_string(font, Vector2(bar.position.x - 20, bar.position.y - 8), "%d%%" % int(ratio * 100), HORIZONTAL_ALIGNMENT_CENTER, 58, 16, Color.WHITE)


func draw_ellipse_arc(c: Vector2, rx: float, ry: float, a0: float, a1: float, color: Color, width: float) -> void:
	var pts := PackedVector2Array()
	for i in range(25):
		var a := lerpf(a0, a1, i / 24.0)
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	draw_polyline(pts, color, width)


func draw_net() -> void:
	var w := sin(Time.get_ticks_msec() * 0.03) * 4.0 * net_wobble
	var n := 10
	var col := Color(1, 1, 1, 0.8)
	for i in range(n):
		var a := PI * i / (n - 1)
		var top := RIM + Vector2(cos(a) * RIM_RX, sin(a) * RIM_RY)
		var bot := RIM + Vector2(cos(a) * RIM_RX * 0.55 + w, 40.0 + sin(a) * RIM_RY * 0.5 + net_wobble * 8.0)
		draw_line(top, bot, col, 1.5)
	for k in range(1, 4):
		var f := k / 4.0
		var pts := PackedVector2Array()
		for i in range(n):
			var a := PI * i / (n - 1)
			var top := RIM + Vector2(cos(a) * RIM_RX, sin(a) * RIM_RY)
			var bot := RIM + Vector2(cos(a) * RIM_RX * 0.55 + w, 40.0 + sin(a) * RIM_RY * 0.5 + net_wobble * 8.0)
			pts.append(top.lerp(bot, f))
		draw_polyline(pts, col, 1.2)


func draw_basketball(p: Vector2, r: float) -> void:
	draw_circle(p, r, Color("e8731c"))
	var seam := Color("3b1d08")
	var w := maxf(r * 0.07, 1.0)
	draw_line(p + Vector2(-r, 0), p + Vector2(r, 0), seam, w)
	draw_line(p + Vector2(0, -r), p + Vector2(0, r), seam, w)
	draw_arc(p + Vector2(-r * 1.35, 0), r * 0.95, -0.75, 0.75, 12, seam, w)
	draw_arc(p + Vector2(r * 1.35, 0), r * 0.95, PI - 0.75, PI + 0.75, 12, seam, w)
	draw_texture_rect(shade_tex, Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false)


func draw_hud() -> void:
	draw_rect(Rect2(-2000, -2000, W + 4000, 2120), Color(0, 0, 0, 0.6))
	for i in range(2):
		var y := 46.0 + i * 46.0
		draw_circle(Vector2(26, y - 8), 9, colors[i])
		draw_string(font, Vector2(44, y), pname(i), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)
		var rs: Array = results[i]
		var first: int = maxi(0, rs.size() - ROUNDS)
		for k in range(ROUNDS):
			var idx := first + k
			var c := Color(1, 1, 1, 0.18)
			if idx < rs.size():
				c = Color("3ddc84") if rs[idx] else Color("ff4d4d")
			draw_circle(Vector2(206 + k * 24, y - 8), 9, c)
		draw_string(font, Vector2(456, y), str(baskets(i)), HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color("f5c518"))
	var rt := "Tur %d/%d" % [mini(round_i + 1, ROUNDS), ROUNDS] if round_i < ROUNDS else "Uzatma"
	draw_string(font, Vector2(500, 60), rt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1, 0.75))
	draw_rect(pause_rect, Color(1, 1, 1, 0.08))
	draw_rect(pause_rect, Color(1, 1, 1, 0.4), false, 2.0)
	var c2 := pause_rect.get_center()
	draw_rect(Rect2(c2.x - 12, c2.y - 16, 8, 32), Color.WHITE)
	draw_rect(Rect2(c2.x + 4, c2.y - 16, 8, 32), Color.WHITE)
	if state == State.AIM or state == State.FLIGHT:
		draw_rect(Rect2(-2000, 1170, W + 4000, 2000), Color(0, 0, 0, 0.4))
		draw_string(font, Vector2(0, 1206), "Atış: %s" % pname(shooter), HORIZONTAL_ALIGNMENT_CENTER, W, 24, colors[shooter].lightened(0.3))
		var hint := "Topu tut, geriye çek ve bırak. Noktalar topun yolunu gösterir."
		if cpu[shooter]:
			hint = "Bilgisayar atıyor..."
		draw_string(font, Vector2(0, 1242), hint, HORIZONTAL_ALIGNMENT_CENTER, W, 17, Color(1, 1, 1, 0.75))


func overlay(title: String, sub: String, items: Array) -> void:
	draw_rect(Rect2(-2000, -2000, W + 4000, H + 4000), Color(0, 0, 0, 0.7))
	draw_string(font, Vector2(0, 470), title, HORIZONTAL_ALIGNMENT_CENTER, W, 48, Color("f5c518"))
	if sub != "":
		draw_string(font, Vector2(0, 535), sub, HORIZONTAL_ALIGNMENT_CENTER, W, 34, Color.WHITE)
	for i in range(items.size()):
		var r := menu_rect(i)
		draw_rect(r, Color("c25a12"))
		draw_rect(r, Color.WHITE, false, 3.0)
		draw_string(font, Vector2(r.position.x, r.position.y + 60), items[i], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 32, Color.WHITE)
