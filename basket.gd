extends Node2D
# Basket Atışı — yandan görünüm, yatay ekran. İki oyuncu (ya da oyuncu ve
# bilgisayar) her turda sahanın rastgele bir noktasından, AYNI yerden sırayla
# atar. 10 tur sonunda çok basket atan kazanır; eşitlikte uzatma turları.
#
# Atış: topu tut, geriye (potanın tersine) çek ve bırak — sapan gibi. Çekme
# yönü atış açısı, çekme uzunluğu güç. Çekerken topun yolunun ilk kısmı
# noktalarla gösterilir (fiziğin aynısıyla hesaplanır).
#
# Fizik: top bir daire; çemberin ön ve arka demiri ayrı ayrı çarpışan küçük
# daireler; panya dikey bir yüzey; zemin. Basket: top aşağı inerken iki demirin
# arasından geçerse.

const W := 1280.0               # yatay tasarım alanı
const H := 720.0
const FLOOR_Y := 650.0
const GRAV := 1500.0
const BALL_R := 21.0
const RIM_Y := 330.0
const RIM_FRONT := Vector2(1012, RIM_Y)   # çemberin oyuncuya yakın demiri
const RIM_BACK := Vector2(1104, RIM_Y)    # panyaya bağlı arka demir
const RIM_PT_R := 5.0
const BOARD_X := 1122.0                    # panyanın ön yüzü
const BOARD_TOP := 175.0
const BOARD_BOTTOM := 362.0
const RELEASE_Y := 470.0
const PULL_K := 5.2                        # çekme pikseli -> hız (px/sn)
const MAX_PULL := 300.0
const ROUNDS := 10

enum State { AIM, FLIGHT, RESULT, OVER }

var font: Font
var shade_tex: Texture2D = preload("res://assets/top_golge.png")
var colors := [Color("e03131"), Color("1f6feb")]
var pause_rect := Rect2(W - 86, 14, 70, 64)
var pause_items := ["Devam Et", "Yeniden Başla", "Menü"]
var k_scale := 1.0

var state: int = State.AIM
var paused := false
var cpu := [false, false]
var difficulty := 1
var results: Array = [[], []]
var round_i := 0
var shooter := 0
var winner := -1

var spot_x := 400.0
var ball := Vector2.ZERO
var vel := Vector2.ZERO
var spin_a := 0.0
var touched_rim := false
var touched_board := false
var scored := false
var miss_hint := ""
var outcome := ""
var t := 0.0
var age := 0.0
var result_timer := 0.0
var cpu_timer := 0.0
var net_wobble := 0.0

var pull_start := Vector2.ZERO
var pull_now := Vector2.ZERO
var pulling := false
var pull_touch := -1


func _ready() -> void:
	font = ThemeDB.fallback_font
	DisplayServer.screen_set_orientation(DisplayServer.SCREEN_LANDSCAPE)
	fit_to_screen()
	get_viewport().size_changed.connect(fit_to_screen)
	cpu[1] = Global.vs_cpu
	difficulty = Global.difficulty
	reset_match()


func _exit_tree() -> void:
	DisplayServer.screen_set_orientation(DisplayServer.SCREEN_PORTRAIT)


# 1280x720 tasarım alanını ekrana sığdır (yatay telefonda tam ekran)
func fit_to_screen() -> void:
	var vs := get_viewport_rect().size
	k_scale = minf(vs.x / W, vs.y / H)
	scale = Vector2(k_scale, k_scale)
	position = ((vs - Vector2(W, H) * k_scale) / 2.0).floor()


func to_local_pt(p: Vector2) -> Vector2:
	return (p - position) / k_scale


func reset_match() -> void:
	results = [[], []]
	round_i = 0
	winner = -1
	paused = false
	new_round()


func new_round() -> void:
	# Turlar ilerledikçe nokta uzaklaşma eğiliminde
	var f := minf(round_i / 9.0, 1.0)
	spot_x = randf_range(lerpf(640.0, 420.0, f), lerpf(860.0, 600.0, f))
	if randf() < 0.25:
		spot_x = randf_range(200.0, 360.0)   # arada bir çok uzaktan
	shooter = round_i % 2
	new_shot()


func new_shot() -> void:
	state = State.AIM
	ball = release_point()
	vel = Vector2.ZERO
	t = 0.0
	age = 0.0
	outcome = ""
	miss_hint = ""
	touched_rim = false
	touched_board = false
	scored = false
	pulling = false
	pull_touch = -1
	cpu_timer = 1.1


func release_point() -> Vector2:
	return Vector2(spot_x, RELEASE_Y)


func distance_m() -> float:
	# 1 m ≈ 105 px (çember ortasına yatay uzaklık)
	return ((RIM_FRONT.x + RIM_BACK.x) / 2.0 - spot_x) / 105.0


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
			touch_down(e.index, to_local_pt(e.position))
		else:
			touch_up(e.index, to_local_pt(e.position))
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == pull_touch:
			pull_now = to_local_pt(d.position)


func touch_down(idx: int, p: Vector2) -> void:
	if state == State.OVER or paused:
		tap_menu(p)
		return
	if pause_rect.has_point(p):
		paused = true
		return
	if state == State.AIM and not cpu[shooter] and pull_touch == -1 and p.distance_to(release_point()) < 140.0:
		pull_touch = idx
		pulling = true
		pull_start = p
		pull_now = p


func touch_up(idx: int, p: Vector2) -> void:
	if idx != pull_touch:
		return
	pull_touch = -1
	pulling = false
	pull_now = p
	var u := pull_vector()
	if u.length() < 25.0 or u.x <= 0.0:
		return
	shoot(u * PULL_K)


func pull_vector() -> Vector2:
	return (pull_start - pull_now).limit_length(MAX_PULL)


# ---------------------------------------------------------------- atış ve fizik

func shoot(v: Vector2) -> void:
	ball = release_point()
	vel = v
	t = 0.0
	touched_rim = false
	touched_board = false
	scored = false
	miss_hint = ""
	state = State.FLIGHT


# Çember ortasına belirli açıyla düşecek hız (bilgisayar ve testler için)
func ideal_velocity(angle_deg: float) -> Vector2:
	var target := Vector2((RIM_FRONT.x + RIM_BACK.x) / 2.0, RIM_Y)
	var p0 := release_point()
	var dx := target.x - p0.x
	var dy := p0.y - target.y          # yukarı pozitif
	var th := deg_to_rad(angle_deg)
	var denom := 2.0 * cos(th) * cos(th) * (dx * tan(th) - dy)
	if denom <= 0.0:
		return Vector2(600, -900)
	var sp := sqrt(GRAV * dx * dx / denom)
	return Vector2(cos(th), -sin(th)) * sp


func cpu_shoot() -> void:
	var sa: float = [3.0, 2.0, 1.3, 0.8][difficulty]       # açı hatası (derece)
	var ss: float = [0.035, 0.024, 0.016, 0.010][difficulty]  # hız hatası (oran)
	var ang := randf_range(50.0, 58.0)
	var v := ideal_velocity(ang)
	v = v.rotated(deg_to_rad(randfn(0.0, sa))) * (1.0 + randfn(0.0, ss))
	shoot(v)


func collide_point(c: Vector2, r: float, rest: float) -> bool:
	var d := ball - c
	var dist := d.length()
	var md := BALL_R + r
	if dist >= md or dist < 0.0001:
		return false
	var n := d / dist
	ball = c + n * md
	var vn := vel.dot(n)
	if vn < 0.0:
		var vt := vel - n * vn
		vel = vt * 0.88 - n * vn * rest
		spin_a += vt.length() * 0.002
	return true


func physics(dt: float) -> void:
	var prev := ball
	vel.y += GRAV * dt
	ball += vel * dt
	spin_a += vel.x * dt * 0.02
	# basket: top aşağı inerken iki demirin arasından geçti
	if not scored and prev.y < RIM_Y and ball.y >= RIM_Y and vel.y > 0.0:
		if ball.x > RIM_FRONT.x + RIM_PT_R and ball.x < RIM_BACK.x - RIM_PT_R:
			scored = true
			net_wobble = 1.0
		elif miss_hint == "":
			miss_hint = "Kısa kaldı" if ball.x < RIM_FRONT.x else "Uzun gitti"
	# çember demirleri
	if collide_point(RIM_FRONT, RIM_PT_R, 0.55):
		touched_rim = true
	if collide_point(RIM_BACK, RIM_PT_R, 0.55):
		touched_rim = true
	# panya (ön yüz + alt köşe)
	if ball.x + BALL_R > BOARD_X and ball.x < BOARD_X + 14.0 and ball.y > BOARD_TOP and ball.y < BOARD_BOTTOM and vel.x > 0.0:
		ball.x = BOARD_X - BALL_R
		vel.x = -vel.x * 0.62
		vel.y *= 0.92
		touched_board = true
	if collide_point(Vector2(BOARD_X + 5.0, BOARD_BOTTOM), 5.0, 0.5):
		touched_board = true
	# file: basket olunca topu yavaşlatır
	if scored and ball.y > RIM_Y and ball.y < RIM_Y + 70.0:
		vel *= 0.94
		vel.x = lerpf(vel.x, ((RIM_FRONT.x + RIM_BACK.x) / 2.0 - ball.x) * 4.0, 0.1)
	# zemin ve duvarlar
	if ball.y > FLOOR_Y - BALL_R:
		ball.y = FLOOR_Y - BALL_R
		if vel.y > 0.0:
			vel.y = -vel.y * 0.62
		vel.x *= 0.9
	if ball.x > W - BALL_R:
		ball.x = W - BALL_R
		vel.x = -absf(vel.x) * 0.5


func _physics_process(delta: float) -> void:
	if paused or state == State.OVER:
		return
	step(delta)


func step(delta: float) -> void:
	net_wobble = maxf(net_wobble - delta * 1.8, 0.0)
	if state == State.AIM and cpu[shooter]:
		cpu_timer -= delta
		if cpu_timer <= 0.0:
			cpu_shoot()
	elif state == State.FLIGHT:
		t += delta
		for k in range(10):
			physics(delta / 10.0)
		var resting := ball.y >= FLOOR_Y - BALL_R - 1.0 and absf(vel.y) < 120.0
		if t > 4.0 or resting or (scored and ball.y > RIM_Y + 120.0) or ball.x < -60.0:
			finish_shot()
	elif state == State.RESULT:
		age += delta
		for k in range(4):
			physics(delta / 4.0)
		result_timer -= delta
		if result_timer <= 0.0:
			next_turn()


func finish_shot() -> void:
	if scored:
		if touched_board:
			outcome = "Panyadan basket!"
		elif touched_rim:
			outcome = "Çembere çarpıp girdi!"
		else:
			outcome = "Basket! Sadece file"
	elif touched_rim:
		outcome = "Çemberden döndü"
	elif touched_board:
		outcome = "Panyadan döndü"
	else:
		outcome = miss_hint if miss_hint != "" else "Kısa kaldı"
	state = State.RESULT
	age = 0.0
	result_timer = 1.4
	results[shooter].append(scored)
	Global.vibrate(70 if scored else 30)


func next_turn() -> void:
	var a: int = results[0].size()
	var b: int = results[1].size()
	if a == b:
		round_i += 1
		if round_i >= ROUNDS and baskets(0) != baskets(1):
			winner = 0 if baskets(0) > baskets(1) else 1
			state = State.OVER
			return
		new_round()
	else:
		shooter = 1 - shooter
		new_shot()


func made() -> bool:
	return scored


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
	return Rect2(W / 2.0 - 210, 270 + i * 110, 420, 90)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if state == State.OVER:
			Global.go("res://mode_menu.tscn")
		else:
			paused = not paused


# ---------------------------------------------------------------- çizim

func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	# salon: duvar, seyirci, parke
	draw_rect(Rect2(-3000, -3000, W + 6000, 3000 + FLOOR_Y), Color("161a2b"))
	for row in range(6):
		var yy := 120.0 + row * 34.0
		draw_rect(Rect2(-3000, yy, W + 6000, 34), Color(0.12 + row * 0.012, 0.13 + row * 0.012, 0.2 + row * 0.015))
		for k in range(-10, 70):
			var xx := k * 22.0 + (row % 2) * 11.0
			var c: Color = [Color("c0392b"), Color("2e86de"), Color("f1c40f"), Color("ecf0f1"), Color("27ae60")][(k * 7 + row * 3 + 100) % 5]
			draw_circle(Vector2(xx, yy + 20), 8, c.darkened(0.45 - row * 0.04))
			draw_circle(Vector2(xx, yy + 8), 5, Color(0.75, 0.6, 0.45).darkened(0.45 - row * 0.04))
	draw_rect(Rect2(-3000, 324, W + 6000, 12), Color("0f1220"))
	draw_rect(Rect2(-3000, 336, W + 6000, FLOOR_Y - 336), Color("1c2138"))
	draw_rect(Rect2(-3000, FLOOR_Y, W + 6000, 3000), Color("c98d4e"))
	for k in range(-20, 80):
		draw_line(Vector2(k * 40.0, FLOOR_Y), Vector2(k * 40.0 - 30.0, H + 200), Color(0, 0, 0, 0.08), 2.0)
	draw_line(Vector2(-3000, FLOOR_Y), Vector2(W + 3000, FLOOR_Y), Color(1, 1, 1, 0.25), 3.0)
	# üç sayı çizgisi işareti
	draw_line(Vector2(380, FLOOR_Y), Vector2(380, FLOOR_Y + 30), Color.WHITE, 4.0)

	# atış noktası ve oyuncu
	var col: Color = colors[shooter]
	draw_set_transform(Vector2(spot_x, FLOOR_Y + 4), 0.0, Vector2(1.0, 0.25))
	draw_circle(Vector2.ZERO, 46, Color(col, 0.45), true, -1.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_player(spot_x, col)
	draw_string(font, Vector2(spot_x - 80, FLOOR_Y + 52), "%.1f m" % distance_m(), HORIZONTAL_ALIGNMENT_CENTER, 160, 24, Color.WHITE)

	# pota direği ve panya
	draw_rect(Rect2(BOARD_X + 60, 300, 22, FLOOR_Y - 300), Color("3a3f4a"))
	draw_line(Vector2(BOARD_X + 14, 300), Vector2(BOARD_X + 70, 300), Color("3a3f4a"), 10.0)
	draw_rect(Rect2(BOARD_X, BOARD_TOP, 14, BOARD_BOTTOM - BOARD_TOP), Color("e8ecf2"))
	draw_rect(Rect2(BOARD_X, BOARD_TOP, 14, BOARD_BOTTOM - BOARD_TOP), Color("9aa3b2"), false, 2.0)
	draw_line(Vector2(BOARD_X, RIM_Y - 70), Vector2(BOARD_X, RIM_Y), Color("e03131"), 4.0)

	# arka demir ve bağlantı (topun arkasında)
	draw_line(RIM_BACK, Vector2(BOARD_X, RIM_Y), Color("c2410c"), 6.0)
	draw_circle(RIM_BACK, RIM_PT_R, Color("c2410c"), true, -1.0, true)
	draw_net_back()

	# top
	if state != State.OVER or true:
		draw_ball(ball)

	# file ön kısmı ve ön demir (topun önünde)
	draw_net_front()
	draw_line(RIM_FRONT, RIM_BACK, Color("ff6a1a"), 5.0)
	draw_circle(RIM_FRONT, RIM_PT_R + 1, Color("ff6a1a"), true, -1.0, true)

	if pulling and state == State.AIM:
		draw_aim_guide()

	draw_hud()
	if state == State.RESULT:
		var good := scored
		draw_rect(Rect2(-3000, 150, W + 6000, 90), Color(0, 0, 0, 0.5))
		draw_string(font, Vector2(0, 212), outcome, HORIZONTAL_ALIGNMENT_CENTER, W, 44, Color("f5c518") if good else Color.WHITE)
	if state == State.OVER:
		overlay("%s kazandı!" % pname(winner), "%d - %d basket" % [baskets(0), baskets(1)], ["Rövanş", "Menü"])
	elif paused:
		overlay("Duraklatıldı", "", pause_items)


func draw_player(x: float, col: Color) -> void:
	# basit oyuncu silüeti: top elindeyken kollar yukarıda
	var body := col.darkened(0.15)
	var skin := Color("c68e5f")
	draw_line(Vector2(x - 14, FLOOR_Y), Vector2(x - 8, FLOOR_Y - 80), Color("20232e"), 12.0)
	draw_line(Vector2(x + 14, FLOOR_Y), Vector2(x + 8, FLOOR_Y - 80), Color("20232e"), 12.0)
	draw_rect(Rect2(x - 22, FLOOR_Y - 160, 44, 84), body)
	draw_string(font, Vector2(x - 22, FLOOR_Y - 104), str(shooter + 1), HORIZONTAL_ALIGNMENT_CENTER, 44, 30, Color.WHITE)
	draw_circle(Vector2(x, FLOOR_Y - 182), 18, skin, true, -1.0, true)
	var hand := release_point() + Vector2(0, BALL_R) if state == State.AIM else Vector2(x + 30, FLOOR_Y - 190)
	draw_line(Vector2(x - 18, FLOOR_Y - 150), hand + Vector2(-10, 0), skin, 9.0)
	draw_line(Vector2(x + 18, FLOOR_Y - 150), hand + Vector2(10, 0), skin, 9.0)


func draw_ball(p: Vector2) -> void:
	draw_set_transform(Vector2(p.x, FLOOR_Y + 2), 0.0, Vector2(1.0, 0.25))
	draw_circle(Vector2.ZERO, BALL_R * clampf(1.0 - (FLOOR_Y - p.y) / 900.0, 0.4, 1.0), Color(0, 0, 0, 0.3), true, -1.0, true)
	draw_set_transform(p, spin_a, Vector2.ONE)
	draw_circle(Vector2.ZERO, BALL_R, Color("e8731c"), true, -1.0, true)
	var seam := Color("3b1d08")
	draw_line(Vector2(-BALL_R, 0), Vector2(BALL_R, 0), seam, 2.0)
	draw_line(Vector2(0, -BALL_R), Vector2(0, BALL_R), seam, 2.0)
	draw_arc(Vector2(-BALL_R * 1.35, 0), BALL_R * 0.95, -0.75, 0.75, 12, seam, 2.0, true)
	draw_arc(Vector2(BALL_R * 1.35, 0), BALL_R * 0.95, PI - 0.75, PI + 0.75, 12, seam, 2.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_texture_rect(shade_tex, Rect2(p - Vector2(BALL_R, BALL_R), Vector2(BALL_R, BALL_R) * 2.0), false, Color(1, 1, 1, 0.6))


func net_points(f: float) -> Array:
	var sway := sin(Time.get_ticks_msec() * 0.03) * 6.0 * net_wobble
	var cx := (RIM_FRONT.x + RIM_BACK.x) / 2.0 + sway * f
	var half := lerpf((RIM_BACK.x - RIM_FRONT.x) / 2.0, 26.0, f)
	var y := RIM_Y + f * 70.0 + net_wobble * 10.0 * f
	return [Vector2(cx - half, y), Vector2(cx + half, y)]


func draw_net_back() -> void:
	var col := Color(1, 1, 1, 0.35)
	for k in range(1, 6):
		var a: Array = net_points(k / 5.0)
		draw_line(a[0], a[1], col, 1.2)


func draw_net_front() -> void:
	var col := Color(1, 1, 1, 0.85)
	var prev: Array = net_points(0.0)
	for k in range(1, 6):
		var cur: Array = net_points(k / 5.0)
		draw_line(prev[0], cur[1], col, 1.5)
		draw_line(prev[1], cur[0], col, 1.5)
		draw_line(prev[0], cur[0], col, 1.5)
		draw_line(prev[1], cur[1], col, 1.5)
		prev = cur


# Çekerken: lastik çizgisi, güç çubuğu ve topun yolunun ilk kısmı
func draw_aim_guide() -> void:
	var u := pull_vector()
	var b0 := release_point()
	draw_line(b0, b0 - u, Color(1, 1, 1, 0.55), 4.0)
	draw_circle(b0 - u, 8, Color(1, 1, 1, 0.55), true, -1.0, true)
	if u.length() < 25.0 or u.x <= 0.0:
		return
	var v := u * PULL_K
	for k in range(1, 15):
		var tt := k * 0.045
		var q := b0 + v * tt + Vector2(0, 0.5 * GRAV * tt * tt)
		var f := float(k) / 14.0
		draw_circle(q, lerpf(7.0, 3.0, f), Color(1, 1, 1, lerpf(0.95, 0.3, f)), true, -1.0, true)
	var ratio := u.length() / MAX_PULL
	var bar := Rect2(b0.x - 70, b0.y - 70, 16, 140)
	draw_rect(bar, Color(0, 0, 0, 0.45))
	draw_rect(Rect2(bar.position.x, bar.end.y - bar.size.y * ratio, bar.size.x, bar.size.y * ratio), Color("3ddc84").lerp(Color("ff4d4d"), ratio))
	draw_rect(bar, Color(1, 1, 1, 0.6), false, 2.0)
	draw_string(font, Vector2(bar.position.x - 20, bar.position.y - 8), "%d%%" % int(ratio * 100), HORIZONTAL_ALIGNMENT_CENTER, 56, 16, Color.WHITE)
	var ang := rad_to_deg(atan2(-u.y, u.x))
	draw_string(font, Vector2(bar.position.x - 20, bar.end.y + 22), "%d°" % int(round(ang)), HORIZONTAL_ALIGNMENT_CENTER, 56, 16, Color.WHITE)


func draw_hud() -> void:
	draw_rect(Rect2(-3000, -3000, W + 6000, 3000 + 92), Color(0, 0, 0, 0.6))
	for i in range(2):
		var y := 36.0 + i * 40.0
		draw_circle(Vector2(26, y - 7), 8, colors[i], true, -1.0, true)
		draw_string(font, Vector2(42, y), pname(i), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)
		var rs: Array = results[i]
		var first: int = maxi(0, rs.size() - ROUNDS)
		for k in range(ROUNDS):
			var idx := first + k
			var c := Color(1, 1, 1, 0.18)
			if idx < rs.size():
				c = Color("3ddc84") if rs[idx] else Color("ff4d4d")
			draw_circle(Vector2(200 + k * 24, y - 7), 8, c, true, -1.0, true)
		draw_string(font, Vector2(452, y), str(baskets(i)), HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color("f5c518"))
	var rt := "Tur %d/%d" % [mini(round_i + 1, ROUNDS), ROUNDS] if round_i < ROUNDS else "Uzatma"
	draw_string(font, Vector2(520, 36), rt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1, 0.75))
	if state == State.AIM or state == State.FLIGHT:
		draw_string(font, Vector2(520, 76), "Atış: %s" % pname(shooter), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, colors[shooter].lightened(0.35))
		var hint := "Topu tut, geriye çek ve bırak"
		if cpu[shooter]:
			hint = "Bilgisayar atıyor..."
		draw_string(font, Vector2(760, 76), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, 0.7))
	draw_rect(pause_rect, Color(1, 1, 1, 0.08))
	draw_rect(pause_rect, Color(1, 1, 1, 0.4), false, 2.0)
	var c2 := pause_rect.get_center()
	draw_rect(Rect2(c2.x - 12, c2.y - 16, 8, 32), Color.WHITE)
	draw_rect(Rect2(c2.x + 4, c2.y - 16, 8, 32), Color.WHITE)


func overlay(title: String, sub: String, items: Array) -> void:
	draw_rect(Rect2(-3000, -3000, W + 6000, H + 6000), Color(0, 0, 0, 0.7))
	draw_string(font, Vector2(0, 170), title, HORIZONTAL_ALIGNMENT_CENTER, W, 48, Color("f5c518"))
	if sub != "":
		draw_string(font, Vector2(0, 230), sub, HORIZONTAL_ALIGNMENT_CENTER, W, 32, Color.WHITE)
	for i in range(items.size()):
		var r := menu_rect(i)
		draw_rect(r, Color("c25a12"))
		draw_rect(r, Color.WHITE, false, 3.0)
		draw_string(font, Vector2(r.position.x, r.position.y + 58), items[i], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 32, Color.WHITE)
