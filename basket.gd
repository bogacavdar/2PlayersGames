extends Node2D
# Basket Atışı — iki oyuncu (ya da oyuncu ve bilgisayar) her turda sahanın
# rastgele bir noktasından, AYNI yerden sırayla atış yapar. 10 tur sonunda
# çok basket atan kazanır; eşitlikte uzatma turları.
# Atış: topu tutup geriye (potanın tersine) çek ve bırak, sapan gibi.
# Çekme yönü nişan, çekme uzunluğu güç. Çekerken topun izleyeceği yolun
# ilk kısmı noktalarla gösterilir.

const W := 720.0
const H := 1280.0
# 3B dünya (metre): x sağ, y yukarı, z dip çizgiden sahaya doğru (oyuncuya yakın).
const HOOP := Vector3(0.0, 3.05, 1.575)   # çember merkezi
const RIM_R := 0.30                         # çember yarıçapı (okunur olsun diye ~1,3x)
const TUBE_R := 0.012                       # çember demirinin kalınlığı
const BALL_R := 0.155                       # top yarıçapı (çember/top oranı gerçeğe yakın)
const BOARD_Z := 1.20                       # panyanın ön yüzü
const BOARD_X := 0.90
const BOARD_Y0 := 2.90
const BOARD_Y1 := 3.95
const RELEASE_H := 2.1                      # topun bırakıldığı yükseklik
const G := 9.81
const ROUNDS := 10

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
var bpos := Vector3.ZERO
var bvel := Vector3.ZERO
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
		var m := Vector2(d * sin(phi), HOOP.z + d * cos(phi))
		var p := proj(m.x, m.y)
		if p.x > 70.0 and p.x < 650.0 and m.y > 0.7 and m.y < 8.7:
			spot_m = m
			spot_px = p
			dist = d
			return
	spot_m = Vector2(0, HOOP.z + 4.6)
	spot_px = proj(spot_m.x, spot_m.y)
	dist = 4.6


func new_shot() -> void:
	state = State.AIM
	t = 0.0
	age = 0.0
	outcome = ""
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
	if state == State.AIM and not cpu[shooter] and p.distance_to(ball_screen_aim()) < 130.0 and swipe_touch == -1:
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
	shoot_v(launch_velocity(u))


const MAX_PULL := 400.0


# Ne kadar çekmek gerekir (mesafeye göre)
func needed_pull() -> float:
	return 70.0 + dist * 32.0


func release_point() -> Vector3:
	return Vector3(spot_m.x, RELEASE_H, spot_m.y)


# Çemberin ortasına düşecek "kusursuz" atış hızı
func ideal_velocity() -> Vector3:
	var p0 := release_point()
	var target := HOOP + Vector3(0, 0, 0.03)
	var tt := 0.75 + dist * 0.075
	return (target - p0 + Vector3(0, 0.5 * G * tt * tt, 0)) / tt


# Çekme vektörü -> fırlatma hızı: yön sapması yatayda döndürür, güç farkı hızı ölçekler
func launch_velocity(u: Vector2) -> Vector3:
	u = u.limit_length(MAX_PULL)
	var ideal_ang := (RIM_SCREEN() - ball_screen_aim()).angle()
	var dth := angle_difference(ideal_ang, u.angle()) * 0.35
	var v := ideal_velocity()
	var hv := Vector2(v.x, v.z).rotated(-dth)
	var k := 1.0 + (u.length() / needed_pull() - 1.0) * 0.22
	return Vector3(hv.x, v.y, hv.y) * k


func RIM_SCREEN() -> Vector2:
	return w2s(HOOP)


func ball_screen_aim() -> Vector2:
	return w2s(release_point())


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

func shoot_v(v: Vector3) -> void:
	bpos = release_point()
	bvel = v
	touched_rim = false
	touched_board = false
	scored = false
	miss_hint = ""
	outcome = ""
	t = 0.0
	state = State.FLIGHT


func made() -> bool:
	return scored


func cpu_shoot() -> void:
	var sp: float = [0.10, 0.07, 0.045, 0.028][difficulty]
	var sa: float = [3.2, 2.2, 1.4, 0.8][difficulty]
	var ideal_ang := (RIM_SCREEN() - ball_screen_aim()).angle()
	var u := Vector2.from_angle(ideal_ang + deg_to_rad(randfn(0.0, sa))) * needed_pull() * (1.0 + randfn(0.0, sp) + (dist - 4.0) * 0.004 * randf())
	shoot_v(launch_velocity(u))


# ---------------------------------------------------------------- fizik
# Top bir küre; çember yatay bir halka (simit), panya dikey bir yüzey, zemin.

func physics(dt: float) -> void:
	bvel.y -= G * dt
	var prev := bpos
	bpos += bvel * dt
	# basket: top yukarıdan aşağı çember düzleminden halkanın içinden geçti
	if not scored and prev.y >= HOOP.y and bpos.y < HOOP.y and bvel.y < 0.0:
		var hd := Vector2(bpos.x - HOOP.x, bpos.z - HOOP.z).length()
		if hd < RIM_R - BALL_R * 0.35:
			scored = true
			net_wobble = 1.0
		elif miss_hint == "":
			# atış yönüne göre: ileri-geri kısa/uzun, yana sağ/sol
			var dirh := Vector2(HOOP.x - spot_m.x, HOOP.z - spot_m.y).normalized()
			var m := Vector2(bpos.x - HOOP.x, bpos.z - HOOP.z)
			var along := m.dot(dirh)
			var side := m.dot(Vector2(-dirh.y, dirh.x))
			if absf(along) > absf(side):
				miss_hint = "Uzun gitti" if along > 0.0 else "Kısa kaldı"
			else:
				miss_hint = "Sağa kaçtı" if side > 0.0 else "Sola kaçtı"
	# çember: halkadaki en yakın noktaya göre küre çarpışması
	var rel := Vector2(bpos.x - HOOP.x, bpos.z - HOOP.z)
	if rel.length() > 0.0001:
		var rp := rel.normalized() * RIM_R
		var q := Vector3(HOOP.x + rp.x, HOOP.y, HOOP.z + rp.y)
		var d := bpos - q
		var dist_q := d.length()
		var md := BALL_R + TUBE_R
		if dist_q < md and dist_q > 0.0001:
			var n := d / dist_q
			bpos = q + n * md
			var vn := bvel.dot(n)
			if vn < 0.0:
				var vt := bvel - n * vn
				bvel = vt * 0.82 - n * vn * 0.55
				touched_rim = true
	# panya: ön yüz düzlemi
	if bpos.z - BALL_R < BOARD_Z and bpos.z > BOARD_Z - 0.2 and absf(bpos.x) < BOARD_X and bpos.y > BOARD_Y0 - BALL_R * 0.5 and bpos.y < BOARD_Y1 and bvel.z < 0.0:
		bpos.z = BOARD_Z + BALL_R
		bvel.z = -bvel.z * 0.62
		bvel.x *= 0.85
		bvel.y *= 0.9
		touched_board = true
	# zemin
	if bpos.y < BALL_R:
		bpos.y = BALL_R
		if bvel.y < 0.0:
			bvel.y = -bvel.y * 0.68
		bvel.x *= 0.92
		bvel.z *= 0.92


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
		t += delta
		var n := 10
		for k in range(n):
			physics(delta / n)
		var resting := bpos.y <= BALL_R + 0.01 and absf(bvel.y) < 0.6
		var gone := bpos.z > 9.5 or absf(bpos.x) > 7.0
		var settled_after_score := scored and bpos.y < 1.2
		if t > 4.0 or resting or gone or settled_after_score:
			finish_shot()
	elif state == State.RESULT:
		age += delta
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
	result_timer = 1.5
	results[shooter].append(scored)
	Global.vibrate(70 if scored else 30)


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


func w2s(p: Vector3) -> Vector2:
	var g := proj(p.x, p.z)
	return g + Vector2(0, -p.y * (55.0 + p.z * 7.0))


func scale_at(z: float) -> float:
	return 55.0 + z * 7.0


func ball_world() -> Vector3:
	if state == State.AIM:
		return release_point()
	return bpos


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

	# pota: direk ve panya (3B modelden çizilir, çarpışmayla birebir)
	var pole_top := w2s(Vector3(0, BOARD_Y0 - 0.1, BOARD_Z - 0.35))
	var pole_bot := proj(0, BOARD_Z - 0.35)
	draw_line(pole_bot, pole_top, Color("3a3f4a"), 10.0)
	var b0 := w2s(Vector3(-BOARD_X, BOARD_Y1, BOARD_Z))
	var b1 := w2s(Vector3(BOARD_X, BOARD_Y0, BOARD_Z))
	var board := Rect2(b0, b1 - b0)
	draw_rect(board, Color(1, 1, 1, 0.88))
	draw_rect(board, Color("c8ccd4"), false, 4.0)
	var s0 := w2s(Vector3(-0.30, 3.50, BOARD_Z))
	var s1 := w2s(Vector3(0.30, 3.06, BOARD_Z))
	draw_rect(Rect2(s0, s1 - s0), Color("e03131"), false, 3.0)
	draw_line(w2s(Vector3(0, 3.05, BOARD_Z)), w2s(HOOP + Vector3(0, 0, -RIM_R)), Color("b0381a"), 3.0)

	# çemberin arka yarısı, top, file, çemberin ön yarısı (derinlik sırası)
	draw_rim(false)
	var bw := ball_world()
	var bp := w2s(bw)
	var br := BALL_R * scale_at(bw.z)
	var shadow := proj(bw.x, bw.z)
	draw_set_transform(shadow, 0.0, Vector2(1.0, 0.3))
	draw_circle(Vector2.ZERO, br * 1.1, Color(0, 0, 0, clampf(0.35 - bw.y * 0.06, 0.08, 0.35)), true, -1.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_basketball(bp, br)
	draw_net()
	draw_rim(true)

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
	var ball0 := ball_screen_aim()
	draw_line(ball0, ball0 - u * 0.5, Color(1, 1, 1, 0.6), 4.0)
	if u.length() < 30.0 or u.y > -10.0:
		return
	# fiziğin aynısıyla yolun ilk kısmını hesapla (çarpışmasız)
	var p := release_point()
	var v := launch_velocity(u)
	var total := 0.75 + dist * 0.075
	var steps := 14
	for k in range(1, steps + 1):
		var tt := total * 0.62 * k / steps
		var q := p + v * tt + Vector3(0, -0.5 * G * tt * tt, 0)
		var f := float(k) / steps
		draw_circle(w2s(q), lerpf(6.0, 3.0, f), Color(1, 1, 1, lerpf(0.9, 0.3, f)), true, -1.0, true)
	var ratio := u.length() / MAX_PULL
	var bar := Rect2(ball0.x + 46, ball0.y - 120, 16, 140)
	draw_rect(bar, Color(0, 0, 0, 0.45))
	draw_rect(Rect2(bar.position.x, bar.end.y - bar.size.y * ratio, bar.size.x, bar.size.y * ratio), Color("3ddc84").lerp(Color("ff4d4d"), ratio))
	draw_rect(bar, Color(1, 1, 1, 0.6), false, 2.0)
	draw_string(font, Vector2(bar.position.x - 20, bar.position.y - 8), "%d%%" % int(ratio * 100), HORIZONTAL_ALIGNMENT_CENTER, 56, 16, Color.WHITE)


func draw_rim(front: bool) -> void:
	var pts := PackedVector2Array()
	var a0 := 0.0 if front else PI
	for i in range(33):
		var a := a0 + PI * i / 32.0
		pts.append(w2s(HOOP + Vector3(cos(a) * RIM_R, 0, sin(a) * RIM_R)))
	draw_polyline(pts, Color("ff6a1a") if front else Color("c2410c"), 4.0, true)


func draw_net() -> void:
	var w := sin(Time.get_ticks_msec() * 0.03) * 0.03 * net_wobble
	var n := 14
	var col := Color(1, 1, 1, 0.75)
	var rings: Array = []
	for k in range(4):
		var f := k / 3.0
		var r := RIM_R * lerpf(1.0, 0.6, f)
		var y := HOOP.y - f * 0.42 - net_wobble * 0.05 * f
		var ring := PackedVector2Array()
		for i in range(n):
			var a := TAU * i / n
			ring.append(w2s(Vector3(HOOP.x + cos(a) * r + w * f, y, HOOP.z + sin(a) * r)))
		rings.append(ring)
	for i in range(n):
		var a := TAU * i / n
		if sin(a) < -0.2:
			continue
		var line := PackedVector2Array()
		for k in range(4):
			line.append(rings[k][i])
		draw_polyline(line, col, 1.3, true)
	for k in range(1, 4):
		var ring: PackedVector2Array = rings[k]
		var front := PackedVector2Array()
		for i in range(n / 2 + 1):
			front.append(ring[i % n])
		draw_polyline(front, col, 1.2, true)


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
