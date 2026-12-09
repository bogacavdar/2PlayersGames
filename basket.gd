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
	draw_arena()

	# atış noktası ve oyuncu
	var col: Color = colors[shooter]
	draw_set_transform(Vector2(spot_x, FLOOR_Y + 4), 0.0, Vector2(1.0, 0.25))
	draw_circle(Vector2.ZERO, 46, Color(col, 0.45), true, -1.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_player(spot_x, col)
	draw_string(font, Vector2(spot_x - 80, FLOOR_Y + 52), "%.1f m" % distance_m(), HORIZONTAL_ALIGNMENT_CENTER, 160, 24, Color.WHITE)

	# pota: direk (pedli), kol, cam panya, şut saati
	draw_stanchion()
	draw_backboard()

	# arka demir, file arkası
	draw_set_transform(RIM_MID(), 0.0, Vector2(1.0, RIM_TILT))
	draw_arc(Vector2.ZERO, RIM_RX(), PI, TAU, 40, Color("b8380c"), 5.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_line(RIM_BACK, Vector2(BOARD_X, RIM_Y), Color("8a8f99"), 6.0)
	draw_net_back()

	# top
	draw_ball(ball)

	# file ön kısmı ve ön demir (topun önünde)
	draw_net_front()
	draw_set_transform(RIM_MID(), 0.0, Vector2(1.0, RIM_TILT))
	draw_arc(Vector2.ZERO, RIM_RX(), 0.0, PI, 40, Color("ff6a1a"), 5.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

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


const RIM_TILT := 0.2   # çember hafif yukarıdan görünür (elips)


func RIM_MID() -> Vector2:
	return (RIM_FRONT + RIM_BACK) / 2.0


func RIM_RX() -> float:
	return (RIM_BACK.x - RIM_FRONT.x) / 2.0


const AD_TEXTS := ["BASKET", "SMAÇ", "ÜÇLÜK", "SERBEST ATIŞ", "ŞAMPİYON", "TAKIM", "RİBAUND", "ASİST"]


func draw_arena() -> void:
	# duvar ve tribün
	draw_rect(Rect2(-3000, -3000, W + 6000, 3000 + 600), Color("10131f"))
	for row in range(9):
		var yy := 96.0 + row * 46.0
		draw_rect(Rect2(-3000, yy, W + 6000, 46), Color(0.10 + row * 0.012, 0.11 + row * 0.012, 0.18 + row * 0.014))
		draw_line(Vector2(-3000, yy + 45), Vector2(W + 3000, yy + 45), Color(0, 0, 0, 0.35), 2.0)
		for k in range(-10, 70):
			var xx := k * 24.0 + (row % 2) * 12.0
			var shade := 0.55 - row * 0.03
			var c: Color = [Color("c0392b"), Color("2e86de"), Color("f1c40f"), Color("ecf0f1"), Color("27ae60"), Color("e67e22")][(k * 7 + row * 5 + 100) % 6]
			var bob := sin(Time.get_ticks_msec() * 0.004 + k * 1.7 + row) * (2.0 if scored and state == State.RESULT else 0.6)
			draw_circle(Vector2(xx, yy + 30 + bob), 9, c.darkened(shade))
			draw_circle(Vector2(xx, yy + 15 + bob), 6, Color(0.78, 0.6, 0.45).darkened(shade))
	# tavandan inen ışıklar
	for lx in [180.0, 520.0, 860.0, 1180.0]:
		draw_colored_polygon(PackedVector2Array([Vector2(lx - 20, 92), Vector2(lx + 20, 92), Vector2(lx + 160, 600), Vector2(lx - 160, 600)]), Color(1, 1, 0.85, 0.035))
	# dev ekran
	var jb := Rect2(470, 104, 340, 92)
	draw_rect(jb.grow(6), Color("05060a"))
	draw_rect(jb, Color("0b1020"))
	draw_string(font, Vector2(jb.position.x, jb.position.y + 34), "%s  %d" % [pname(0), baskets(0)], HORIZONTAL_ALIGNMENT_CENTER, jb.size.x / 2.0, 18, Color("ff6b6b"))
	draw_string(font, Vector2(jb.position.x + jb.size.x / 2.0, jb.position.y + 34), "%d  %s" % [baskets(1), pname(1)], HORIZONTAL_ALIGNMENT_CENTER, jb.size.x / 2.0, 18, Color("74a9ff"))
	var rt := "TUR %d / %d" % [mini(round_i + 1, ROUNDS), ROUNDS] if round_i < ROUNDS else "UZATMA"
	draw_string(font, Vector2(jb.position.x, jb.position.y + 74), rt, HORIZONTAL_ALIGNMENT_CENTER, jb.size.x, 26, Color("ffd43b"))
	draw_line(jb.position + Vector2(40, -6), jb.position + Vector2(40, -40), Color("05060a"), 4.0)
	draw_line(jb.position + Vector2(jb.size.x - 40, -6), jb.position + Vector2(jb.size.x - 40, -40), Color("05060a"), 4.0)
	# saha kenarı reklam panoları (LED)
	draw_rect(Rect2(-3000, 552, W + 6000, 52), Color("05060a"))
	for k in range(-3, 14):
		var r := Rect2(k * 110.0 + 4.0, 556, 102, 44)
		var cols := [Color("1f6feb"), Color("e03131"), Color("2f9e44"), Color("f08c00"), Color("7048e8")]
		var bc: Color = cols[(k + 30) % cols.size()]
		draw_rect(r, bc.darkened(0.35))
		draw_string(font, Vector2(r.position.x, r.position.y + 29), AD_TEXTS[(k + 40) % AD_TEXTS.size()], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 15, Color(1, 1, 1, 0.9))
	# parke: arkadan öne perspektif
	draw_colored_polygon(PackedVector2Array([Vector2(-3000, 604), Vector2(W + 3000, 604), Vector2(W + 3000, H + 400), Vector2(-3000, H + 400)]), Color("c48a4e"))
	for k in range(-30, 80):
		var x0 := k * 30.0
		draw_line(Vector2(x0, 604), Vector2(x0 + (x0 - 640.0) * 0.35, H + 60), Color(0, 0, 0, 0.07), 2.0)
	for yy in [622.0, 646.0, 676.0, 712.0]:
		draw_line(Vector2(-3000, yy), Vector2(W + 3000, yy), Color(0, 0, 0, 0.05), 1.0)
	# boyalı alan (dip çizgisinden serbest atış çizgisine)
	var ft := 581.0
	var key := PackedVector2Array([Vector2(ft + 6, 612), Vector2(1200, 612), Vector2(1232, H), Vector2(ft - 22, H)])
	draw_colored_polygon(key, Color("1d4f91"))
	draw_polyline(PackedVector2Array([Vector2(ft + 6, 612), Vector2(ft - 22, H)]), Color.WHITE, 4.0)
	draw_polyline(PackedVector2Array([Vector2(ft + 6, 612), Vector2(1200, 612)]), Color(1, 1, 1, 0.8), 3.0)
	# serbest atış yayı (perspektif elips)
	draw_set_transform(Vector2(ft - 8, 660), 0.0, Vector2(1.0, 0.26))
	draw_arc(Vector2.ZERO, 180, PI * 0.5, PI * 1.5, 40, Color.WHITE, 4.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# üç sayı çizgisi
	draw_set_transform(Vector2(1058, 660), 0.0, Vector2(1.0, 0.07))
	draw_arc(Vector2.ZERO, 680, PI * 0.62, PI * 1.38, 60, Color.WHITE, 20.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# dip çizgisi
	draw_line(Vector2(1200, 612), Vector2(1240, H + 20), Color.WHITE, 5.0)
	# parke parlaması
	draw_colored_polygon(PackedVector2Array([Vector2(300, 604), Vector2(900, 604), Vector2(1000, H), Vector2(200, H)]), Color(1, 1, 1, 0.05))


func draw_stanchion() -> void:
	# taban (pedli), direk ve panyaya uzanan kol
	var base := Rect2(1190, 560, 96, 120)
	draw_rect(base, Color("1d4f91"))
	draw_rect(Rect2(base.position, Vector2(base.size.x, 14)), Color("2b66b5"))
	draw_rect(Rect2(1218, 250, 26, 320), Color("3a3f4a"))
	draw_rect(Rect2(1218, 380, 26, 180), Color("1d4f91"))   # direk koruma pedi
	draw_colored_polygon(PackedVector2Array([Vector2(1218, 252), Vector2(1244, 252), Vector2(BOARD_X + 34, 285), Vector2(BOARD_X + 34, 270)]), Color("4a4f5a"))


func draw_backboard() -> void:
	# cam panya hafif açılı görünür; ön kenarı fizikteki BOARD_X
	var d := Vector2(40, -16)
	var tl := Vector2(BOARD_X, BOARD_TOP)
	var bl := Vector2(BOARD_X, BOARD_BOTTOM)
	var face := PackedVector2Array([tl, tl + d, bl + d, bl])
	draw_colored_polygon(face, Color(0.8, 0.9, 1.0, 0.28))
	draw_polyline(PackedVector2Array([tl, tl + d, bl + d, bl, tl]), Color.WHITE, 4.0, true)
	# atış karesi
	var sq0 := Vector2(BOARD_X, RIM_Y - 64)
	var sq := PackedVector2Array([sq0 + d * 0.25, sq0 + d * 0.75, sq0 + d * 0.75 + Vector2(0, 52), sq0 + d * 0.25 + Vector2(0, 52), sq0 + d * 0.25])
	draw_polyline(sq, Color("e03131"), 3.0, true)
	# şut saati
	var sc := Rect2(BOARD_X + 6, BOARD_TOP - 40, 44, 26)
	draw_rect(sc, Color("0a0a0a"))
	draw_string(font, Vector2(sc.position.x, sc.position.y + 21), "24", HORIZONTAL_ALIGNMENT_CENTER, sc.size.x, 20, Color("ff3b3b"))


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


# file: çemberden aşağı daralan bir koni (elipsler + çapraz ipler)
func net_ring(f: float, i: int, n: int) -> Vector2:
	var sway := sin(Time.get_ticks_msec() * 0.03) * 6.0 * net_wobble
	var c := RIM_MID() + Vector2(sway * f, f * 78.0 + net_wobble * 12.0 * f)
	var rx := RIM_RX() * lerpf(1.0, 0.55, f)
	var a := TAU * i / n
	return c + Vector2(cos(a) * rx, sin(a) * rx * RIM_TILT)


func draw_net_back() -> void:
	draw_net(false)


func draw_net_front() -> void:
	draw_net(true)


func draw_net(front: bool) -> void:
	var n := 16
	var col := Color(1, 1, 1, 0.9) if front else Color(1, 1, 1, 0.35)
	var levels := 5
	for i in range(n):
		var a := TAU * i / n
		var is_front := sin(a) > 0.0
		if is_front != front:
			continue
		for k in range(levels):
			var f0 := float(k) / levels
			var f1 := float(k + 1) / levels
			# çapraz ilmek: bir sonraki ipin bir alt halkasına
			draw_line(net_ring(f0, i, n), net_ring(f1, i + 1, n), col, 1.4, true)
			draw_line(net_ring(f0, i + 1, n), net_ring(f1, i, n), col, 1.4, true)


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
