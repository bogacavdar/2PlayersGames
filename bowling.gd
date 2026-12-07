extends Node2D
# Bowling — iki oyuncu (ya da oyuncu ve bilgisayar) sırayla 10 frame oynar.
# Atış: topa dokunup pist boyunca yukarı kaydır. Dokunduğun yer topun pistteki
# başlangıç yeri, kaydırma yönü nişan, kaydırma hızı topun hızı, yolu eğri
# çizmek topa falso (hook) verir. Standart bowling puanı: strike ve spare.
#
# Fizik metre cinsinden, yukarıdan bakan 2B düzlemde (x: pist eni, z: pist
# boyu) çözülür; ekrana perspektifle çizilir.

const W := 720.0
const H := 1280.0
const LANE_HALF := 0.533
const GUTTER := 0.62           # oluk merkezi
const WALL := 0.92             # pin alanı yan duvarları
const HEAD_PIN_Z := 18.29
const PIT_Z := 19.7
const BALL_R := 0.109
const PIN_R := 0.06
const PIN_H := 0.38
const BALL_M := 7.0
const PIN_M := 1.5
const F := 1575.0              # kamera odak uzaklığı (px)
const CAM_H := 1.4
const HORIZON := 250.0

enum State { AIM, ROLL, SETTLE, RESULT, OVER }

class Pin:
	var pos: Vector2           # (x, z) metre
	var vel := Vector2.ZERO
	var down := false
	var gone := false          # çukura düştü
	var spin := 0.0
	func _init(p: Vector2) -> void:
		pos = p

var font: Font
var bg_tex: Texture2D = preload("res://assets/bowling_arka.png")
var shade_tex: Texture2D = preload("res://assets/top_golge.png")
var colors := [Color("e03131"), Color("1f6feb")]
var pause_rect := Rect2(W - 86, 150, 70, 70)
var pause_items := ["Devam Et", "Yeniden Başla", "Menü"]

var state: int = State.AIM
var paused := false
var cpu := [false, false]
var difficulty := 1
var player := 0
var rolls: Array = [[], []]    # her oyuncunun devirdiği lobut sayıları
var frame_i: Array = [0, 0]
var roll_in_frame := 0
var winner := -1

var pins: Array = []
var ball := Vector2(0, 0.3)
var ball_v := Vector2.ZERO
var hook := 0.0
var in_gutter := false
var start_x := 0.0
var cam_z := -3.0
var settle_t := 0.0
var result_t := 0.0
var message := ""
var standing_before := 10
var cpu_timer := 0.0

var swipe: Array = []
var swipe_t0 := 0.0
var swipe_touch := -1


func _ready() -> void:
	font = ThemeDB.fallback_font
	center_on_screen()
	get_viewport().size_changed.connect(center_on_screen)
	cpu[1] = Global.vs_cpu
	difficulty = Global.difficulty
	reset_match()


func center_on_screen() -> void:
	position = ((get_viewport_rect().size - Vector2(W, H)) / 2.0).floor()


func pname(i: int) -> String:
	if cpu[i]:
		return "Bilgisayar"
	return "%d. Oyuncu" % (i + 1)


func reset_match() -> void:
	rolls = [[], []]
	frame_i = [0, 0]
	player = 0
	winner = -1
	paused = false
	new_frame()


func new_frame() -> void:
	roll_in_frame = 0
	rack_pins()
	new_roll()


func rack_pins() -> void:
	pins.clear()
	var dz := 0.2638
	for row in range(4):
		for k in range(row + 1):
			var x := (k - row / 2.0) * 0.3048
			pins.append(Pin.new(Vector2(x, HEAD_PIN_Z + row * dz)))


func new_roll() -> void:
	state = State.AIM
	ball = Vector2(0, 0.3)
	ball_v = Vector2.ZERO
	in_gutter = false
	hook = 0.0
	swipe.clear()
	swipe_touch = -1
	settle_t = 0.0
	message = ""
	cpu_timer = 1.2
	standing_before = standing()


func standing() -> int:
	var n := 0
	for p in pins:
		var pp: Pin = p
		if not pp.down and not pp.gone:
			n += 1
	return n


# ---------------------------------------------------------------- perspektif

func proj(x: float, z: float, h: float = 0.0) -> Vector2:
	var d := maxf(z - cam_z, 0.3)
	return Vector2(W / 2.0 + F * x / d, HORIZON + F * (CAM_H - h) / d)


func px_per_m(z: float) -> float:
	return F / maxf(z - cam_z, 0.3)


func unproj_x(sx: float, z: float) -> float:
	return (sx - W / 2.0) * maxf(z - cam_z, 0.3) / F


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
			touch_move(d.position - position)


# Kontroller (çizerek atış yok):
#  - topa dokun, geriye (aşağı) çek ve bırak: çekme yönünün tersi nişan,
#    çekme uzunluğu hız; pistte topun yolu noktalarla görünür
#  - topun yanında, pistin altında sağa-sola kaydır: başlangıç yerini değiştir
#  - alttaki Falso çubuğu topun sonda ne kadar kıvrılacağını belirler
var touch_mode := ""
var pull_start := Vector2.ZERO
var pull_now := Vector2.ZERO
var hook_set := 0.0
var hook_rect := Rect2(150, 1212, 420, 24)


func ball_screen() -> Vector2:
	return proj(ball.x, ball.y, BALL_R)


func touch_down(idx: int, p: Vector2) -> void:
	if state == State.OVER or paused:
		tap_menu(p)
		return
	if pause_rect.has_point(p):
		paused = true
		return
	if state != State.AIM or cpu[player] or swipe_touch != -1:
		return
	if cam_z > -2.9:
		cam_z = -3.0   # kamera henüz dönmediyse hemen başa al
	if hook_rect.grow(18).has_point(p):
		swipe_touch = idx
		touch_mode = "hook"
		touch_move(p)
		return
	if p.distance_to(ball_screen()) < 90.0:
		swipe_touch = idx
		touch_mode = "pull"
		pull_start = p
		pull_now = p
	elif p.y > 780.0 and p.y < 1160.0:
		swipe_touch = idx
		touch_mode = "move"
		touch_move(p)


func touch_move(p: Vector2) -> void:
	if touch_mode == "pull":
		pull_now = p
	elif touch_mode == "move":
		ball.x = clampf(unproj_x(p.x, ball.y), -LANE_HALF + BALL_R + 0.02, LANE_HALF - BALL_R - 0.02)
	elif touch_mode == "hook":
		hook_set = clampf((p.x - hook_rect.get_center().x) / (hook_rect.size.x / 2.0), -1.0, 1.0)
		if absf(hook_set) < 0.08:
			hook_set = 0.0


func pull_vector() -> Vector2:
	return (pull_start - pull_now).limit_length(260.0)


# çekişten atış: yön (radyan), hız (m/s)
func pull_to_shot(u: Vector2) -> Vector2:
	var angle := atan2(u.x, -u.y) * 0.08
	var mps := lerpf(5.0, 10.0, clampf((u.length() - 30.0) / 230.0, 0.0, 1.0))
	return Vector2(angle, mps)


func touch_up(idx: int, p: Vector2) -> void:
	if idx != swipe_touch:
		return
	swipe_touch = -1
	var mode := touch_mode
	touch_mode = ""
	if mode != "pull":
		return
	pull_now = p
	var u := pull_vector()
	if u.length() < 30.0 or u.y > -10.0:
		return
	var sh := pull_to_shot(u)
	roll(ball.x, sh.x, sh.y, hook_set)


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


# ---------------------------------------------------------------- fizik

func roll(x: float, angle: float, mps: float, hk: float) -> void:
	start_x = x
	ball = Vector2(x, 0.3)
	ball_v = Vector2(sin(angle), cos(angle)) * mps
	hook = hk
	state = State.ROLL


# Topun pist üzerindeki hareketi (lobutlar olmadan da kullanılır: yapay zeka
# nişanı bununla hesaplar).
func ball_step(p: Vector2, v: Vector2, hk: float, gutter: bool, dt: float) -> Array:
	if not gutter and p.y > 7.0 and p.y < HEAD_PIN_Z:
		# kuru arka bölümde falso topu kıvırır
		v.x += hk * 1.9 * dt
	v -= v.normalized() * 0.25 * dt
	p += v * dt
	if not gutter and absf(p.x) > LANE_HALF + BALL_R * 0.3 and p.y < HEAD_PIN_Z - 0.4:
		gutter = true
	if gutter:
		p.x = signf(p.x) * GUTTER
		v.x = 0.0
	return [p, v, gutter]


func _physics_process(delta: float) -> void:
	if paused or state == State.OVER:
		return
	step(delta)


func step(delta: float) -> void:
	if state == State.AIM:
		cam_z = move_toward(cam_z, -3.0, delta * 20.0)
		if cpu[player]:
			cpu_timer -= delta
			if cpu_timer <= 0.0:
				cpu_roll()
		return
	if state == State.ROLL or state == State.SETTLE:
		var n := 8
		var dt := delta / n
		for s in range(n):
			physics(dt)
		var target_cam := clampf(ball.y - 3.2, -3.0, 12.6)
		if state == State.SETTLE:
			target_cam = 12.6
		cam_z = move_toward(cam_z, maxf(target_cam, cam_z), delta * 30.0)
		if state == State.ROLL and (ball.y > PIT_Z or ball_v.length() < 0.2):
			state = State.SETTLE
			settle_t = 0.0
		if state == State.SETTLE:
			settle_t += delta
			var moving := false
			for p in pins:
				var pp: Pin = p
				if not pp.gone and pp.vel.length() > 0.05:
					moving = true
			if (not moving and settle_t > 0.8) or settle_t > 3.0:
				finish_roll()
	elif state == State.RESULT:
		result_t -= delta
		if result_t <= 0.0:
			advance()


func physics(dt: float) -> void:
	if ball.y <= PIT_Z + 1.0:
		var r := ball_step(ball, ball_v, hook, in_gutter, dt)
		ball = r[0]
		ball_v = r[1]
		in_gutter = r[2]
	# lobutlar
	for p in pins:
		var pp: Pin = p
		if pp.gone:
			continue
		var sp := pp.vel.length()
		if sp > 0.0:
			pp.vel = pp.vel * maxf(sp - 2.4 * dt, 0.0) / sp
		pp.pos += pp.vel * dt
		pp.spin += pp.vel.length() * dt * 6.0
		if absf(pp.pos.x) > WALL:
			pp.pos.x = signf(pp.pos.x) * WALL
			pp.vel.x *= -0.5
			pp.down = true
		if pp.pos.y > PIT_Z or (absf(pp.pos.x) > LANE_HALF + 0.05 and pp.pos.y < HEAD_PIN_Z - 0.2):
			pp.gone = true
			pp.down = true
	# top - lobut
	if not in_gutter:
		for p in pins:
			var pp: Pin = p
			if pp.gone:
				continue
			collide(ball, ball_v, BALL_R, BALL_M, pp, true)
	# lobut - lobut
	for i in range(pins.size()):
		var a: Pin = pins[i]
		if a.gone:
			continue
		for j in range(i + 1, pins.size()):
			var b: Pin = pins[j]
			if b.gone:
				continue
			var d := b.pos - a.pos
			var dist := d.length()
			var md := PIN_R * 2.0
			if dist < md and dist > 0.0001:
				var nrm := d / dist
				var ov := md - dist
				a.pos -= nrm * ov * 0.5
				b.pos += nrm * ov * 0.5
				var rel := (a.vel - b.vel).dot(nrm)
				if rel > 0.0:
					var imp := nrm * rel * 0.9
					a.vel -= imp
					b.vel += imp
					if rel > 0.35:
						a.down = true
						b.down = true


func collide(_p: Vector2, _v: Vector2, r: float, m: float, pin: Pin, is_ball: bool) -> void:
	var d := pin.pos - ball
	var dist := d.length()
	var md := r + PIN_R
	if dist >= md or dist < 0.0001:
		return
	var nrm := d / dist
	pin.pos = ball + nrm * md
	var rel := (ball_v - pin.vel).dot(nrm)
	if rel <= 0.0:
		return
	var e := 0.75
	var j := (1.0 + e) * rel / (1.0 / m + 1.0 / PIN_M)
	if is_ball:
		ball_v -= nrm * j / m
	pin.vel += nrm * j / PIN_M
	pin.down = true


func finish_roll() -> void:
	var knocked := standing_before - standing()
	rolls[player].append(knocked)
	Global.vibrate(60 if knocked >= 5 else 25)
	var f: int = frame_i[player]
	var left := standing()
	if f < 9:
		if roll_in_frame == 0 and left == 0:
			message = "STRIKE!"
		elif roll_in_frame == 1 and left == 0:
			message = "SPARE!"
		elif in_gutter and knocked == 0:
			message = "Oluk!"
		else:
			message = "%d lobut" % knocked
	else:
		message = "STRIKE!" if knocked == 10 else ("SPARE!" if left == 0 and roll_in_frame > 0 and knocked > 0 else "%d lobut" % knocked)
	state = State.RESULT
	result_t = 1.4


# Frame bitti mi, sonra kim atacak?
func advance() -> void:
	var f: int = frame_i[player]
	var left := standing()
	var frame_done := false
	if f < 9:
		frame_done = roll_in_frame == 1 or left == 0
	else:
		var fr := frame_rolls(player, 9)
		if fr.size() == 3:
			frame_done = true
		elif fr.size() == 2:
			frame_done = fr[0] + fr[1] < 10
	if not frame_done:
		roll_in_frame += 1
		if left == 0:
			rack_pins()
		else:
			for p in pins:
				var pp: Pin = p
				if pp.down:
					pp.gone = true
		new_roll()
		return
	frame_i[player] += 1
	if frame_i[0] >= 10 and frame_i[1] >= 10:
		var a := total(0)
		var b := total(1)
		winner = 0 if a > b else (1 if b > a else -1)
		state = State.OVER
		return
	player = 1 - player
	new_frame()


# ---------------------------------------------------------------- puan

func frame_rolls(pl: int, f: int) -> Array:
	# Oyuncunun atışlarını frame'lere böl
	var rs: Array = rolls[pl]
	var i := 0
	for k in range(f):
		if i >= rs.size():
			return []
		if rs[i] == 10:
			i += 1
		else:
			i += 2
	if f < 9:
		if i >= rs.size():
			return []
		if rs[i] == 10:
			return [10]
		return rs.slice(i, mini(i + 2, rs.size()))
	return rs.slice(i, rs.size())


func frame_scores(pl: int) -> Array:
	var rs: Array = rolls[pl]
	var out: Array = []
	var i := 0
	var sum := 0
	for f in range(10):
		if i >= rs.size():
			break
		if f == 9:
			var rest := rs.slice(i)
			var need := 3 if (rest.size() >= 1 and rest[0] == 10) or (rest.size() >= 2 and rest[0] + rest[1] == 10) else 2
			if rest.size() < need:
				break
			for v in rest:
				sum += v
			out.append(sum)
			break
		if rs[i] == 10:
			if i + 2 >= rs.size():
				break
			sum += 10 + rs[i + 1] + rs[i + 2]
			out.append(sum)
			i += 1
		else:
			if i + 1 >= rs.size():
				break
			if rs[i] + rs[i + 1] == 10:
				if i + 2 >= rs.size():
					break
				sum += 10 + rs[i + 2]
			else:
				sum += rs[i] + rs[i + 1]
			out.append(sum)
			i += 2
	return out


func total(pl: int) -> int:
	var fs := frame_scores(pl)
	# biten frame'lerin puanı + henüz puanlanamayan atışların ham değeri
	var t := 0 if fs.is_empty() else int(fs[fs.size() - 1])
	return t


# ---------------------------------------------------------------- bilgisayar

const CPU_ANGLE_ERR := [0.0060, 0.0040, 0.0025, 0.0012]
const CPU_SPEED_ERR := [0.9, 0.6, 0.4, 0.2]


# Lobutsuz atış simülasyonu: top lobut sırasına geldiğinde x nerede?
func predict_x(x: float, angle: float, mps: float, hk: float) -> float:
	var p := Vector2(x, 0.3)
	var v := Vector2(sin(angle), cos(angle)) * mps
	var g := false
	var dt := 1.0 / 60.0
	for k in range(4000):
		var r := ball_step(p, v, hk, g, dt)
		p = r[0]
		v = r[1]
		g = r[2]
		if p.y >= HEAD_PIN_Z:
			break
	return 99.0 if g else p.x


func cpu_roll() -> void:
	# hedef: tüm lobutlar ayaktaysa "cep" (1 ve 3 arası), değilse ayakta
	# kalanların ortası
	var target_x := 0.07
	var target_z := HEAD_PIN_Z
	if standing() < 10:
		var sx := 0.0
		var n := 0
		var minz := 99.0
		for p in pins:
			var pp: Pin = p
			if not pp.down and not pp.gone:
				sx += pp.pos.x
				n += 1
				minz = minf(minz, pp.pos.y)
		if n > 0:
			target_x = sx / n
			target_z = minz
	var x0 := randf_range(-0.15, 0.25)
	var hk := 0.35 if standing() == 10 else 0.0
	var mps := randf_range(7.5, 8.8)
	var best := 0.0
	var best_err := 99.0
	var a := -0.06
	while a <= 0.06:
		var px := predict_x(x0, a, mps, hk)
		var err := absf(px - target_x)
		if err < best_err:
			best_err = err
			best = a
		a += 0.0005
	var ang := best + randfn(0.0, CPU_ANGLE_ERR[difficulty])
	ball.x = x0
	roll(x0, ang, mps + randfn(0.0, CPU_SPEED_ERR[difficulty]), hk)


# ---------------------------------------------------------------- çizim

func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(-2000, -2000, W + 4000, H + 4000), Color("0e0a1e"))
	draw_texture(bg_tex, Vector2.ZERO)
	draw_lane()
	# derinliğe göre sırala: uzaktakiler önce
	var items: Array = []
	for p in pins:
		var pp: Pin = p
		if not pp.gone:
			items.append([pp.pos.y, pp])
	if ball.y < PIT_Z + 0.5:
		items.append([ball.y, null])
	items.sort_custom(func(x, y): return x[0] > y[0])
	for it in items:
		if it[1] == null:
			draw_ball_at()
		else:
			draw_pin(it[1])
	if touch_mode == "pull" and state == State.AIM:
		draw_aim_path()
	draw_hud()
	if state == State.RESULT and message != "":
		var big := message == "STRIKE!" or message == "SPARE!"
		draw_rect(Rect2(-2000, 900, W + 4000, 130), Color(0, 0, 0, 0.5))
		draw_string(font, Vector2(0, 990), message, HORIZONTAL_ALIGNMENT_CENTER, W, 70 if big else 48, Color("f5c518") if big else Color.WHITE)
	if state == State.OVER:
		var title := "Berabere!" if winner == -1 else "%s kazandı!" % pname(winner)
		overlay(title, "%d - %d" % [total(0), total(1)], ["Rövanş", "Menü"])
	elif paused:
		overlay("Duraklatıldı", "", pause_items)


# Çekerken topun pistteki yolu (lobutlara kadar değil, yolun ilk 2/3'ü)
func draw_aim_path() -> void:
	var u := pull_vector()
	var b := ball_screen()
	draw_line(b, b - u, Color(1, 1, 1, 0.55), 4.0)
	if u.length() < 30.0 or u.y > -10.0:
		return
	var sh := pull_to_shot(u)
	var p := Vector2(ball.x, 0.3)
	var v := Vector2(sin(sh.x), cos(sh.x)) * sh.y
	var g := false
	var k := 0
	while p.y < 12.5 and k < 400:
		var r := ball_step(p, v, hook_set, g, 1.0 / 60.0)
		p = r[0]
		v = r[1]
		g = r[2]
		k += 1
		if k % 4 == 0:
			draw_circle(proj(p.x, p.y), maxf(px_per_m(p.y) * 0.03, 2.0), Color(1, 1, 1, 0.8), true, -1.0, true)
	var ratio := clampf((u.length() - 30.0) / 230.0, 0.0, 1.0)
	draw_string(font, b + Vector2(-80, 70), "Hız: %.1f m/sn" % sh.y, HORIZONTAL_ALIGNMENT_CENTER, 160, 20, Color.WHITE)


func lane_quad(x0: float, x1: float, z0: float, z1: float) -> PackedVector2Array:
	return PackedVector2Array([proj(x0, z0), proj(x1, z0), proj(x1, z1), proj(x0, z1)])


func draw_lane() -> void:
	var z0 := maxf(cam_z + 0.35, -1.0)
	var z1 := PIT_Z + 0.4
	# yan duvarlar ve oluklar
	draw_colored_polygon(lane_quad(-1.6, 1.6, z0, z1), Color("1b1530"))
	draw_colored_polygon(lane_quad(-GUTTER - 0.09, GUTTER + 0.09, z0, z1), Color("3a3f4a"))
	draw_colored_polygon(lane_quad(-LANE_HALF, LANE_HALF, z0, z1), Color("d9a66b"))
	# tahtalar
	for k in range(-19, 20):
		var x := k * LANE_HALF / 19.5
		var c := Color(0.55, 0.33, 0.15, 0.18 if k % 3 == 0 else 0.07)
		draw_line(proj(x, z0), proj(x, HEAD_PIN_Z - 0.5), c, 1.0)
	# pin alanı (daha açık)
	draw_colored_polygon(lane_quad(-LANE_HALF, LANE_HALF, HEAD_PIN_Z - 0.5, z1), Color("e8c08c"))
	# yağ parlaması
	draw_colored_polygon(lane_quad(-LANE_HALF, LANE_HALF, z0, 12.0), Color(1, 1, 1, 0.06))
	# faul çizgisi, noktalar ve oklar
	if z0 < 0.0:
		draw_line(proj(-LANE_HALF, 0), proj(LANE_HALF, 0), Color("c0392b"), 3.0)
	for k in range(-3, 4):
		var ax := k * 5.0 * LANE_HALF / 19.5
		var tip := proj(ax, 4.9)
		var l := proj(ax - 0.035, 4.45)
		var r := proj(ax + 0.035, 4.45)
		draw_colored_polygon(PackedVector2Array([tip, r, l]), Color("2b2b2b"))
		if z0 < 2.1:
			draw_circle(proj(ax, 2.1), maxf(px_per_m(2.1) * 0.012, 1.5), Color("2b2b2b"))
	# çukur ve arka perde
	var pit := lane_quad(-1.6, 1.6, PIT_Z, PIT_Z + 0.4)
	draw_colored_polygon(pit, Color("08060f"))
	var top_l := proj(-1.6, PIT_Z + 0.4, 1.2)
	var top_r := proj(1.6, PIT_Z + 0.4, 1.2)
	draw_colored_polygon(PackedVector2Array([top_l, top_r, proj(1.6, PIT_Z + 0.4), proj(-1.6, PIT_Z + 0.4)]), Color("120d24"))


func draw_ball_at() -> void:
	var c := proj(ball.x, ball.y, BALL_R)
	var r := BALL_R * px_per_m(ball.y)
	var g := proj(ball.x, ball.y)
	draw_set_transform(g, 0.0, Vector2(1.0, 0.3))
	draw_circle(Vector2.ZERO, r * 1.05, Color(0, 0, 0, 0.35))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var col: Color = colors[player]
	draw_circle(c, r, col.darkened(0.2))
	if state == State.AIM:
		for off in [Vector2(-0.22, -0.25), Vector2(0.22, -0.25), Vector2(0.0, 0.12)]:
			var o: Vector2 = off
			draw_circle(c + o * r, r * 0.11, Color(0, 0, 0, 0.7))
	draw_texture_rect(shade_tex, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false)


func draw_pin(pp: Pin) -> void:
	var s := px_per_m(pp.pos.y)
	var base := proj(pp.pos.x, pp.pos.y)
	if not pp.down:
		# ayakta lobut: alttan yukarı daire yığını
		var w := PIN_R * s
		var hgt := PIN_H * s
		draw_set_transform(base, 0.0, Vector2(1.0, 0.3))
		draw_circle(Vector2.ZERO, w * 1.1, Color(0, 0, 0, 0.3))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var profile := [[0.0, 0.62], [0.12, 0.9], [0.3, 1.0], [0.48, 0.85], [0.62, 0.48], [0.72, 0.42], [0.84, 0.55], [0.95, 0.45]]
		for k in range(profile.size() - 1):
			var a0: Array = profile[k]
			var a1: Array = profile[k + 1]
			var h0: float = a0[0]
			var h1: float = a1[0]
			var w0: float = a0[1]
			var w1: float = a1[1]
			var y0 := base.y - h0 * hgt
			var y1 := base.y - h1 * hgt
			var pts := PackedVector2Array([
				Vector2(base.x - w0 * w, y0), Vector2(base.x + w0 * w, y0),
				Vector2(base.x + w1 * w, y1), Vector2(base.x - w1 * w, y1)])
			draw_colored_polygon(pts, Color("f4f1ea"))
		draw_circle(Vector2(base.x, base.y - 0.95 * hgt), w * 0.45, Color("f4f1ea"))
		draw_rect(Rect2(base.x - w * 0.46, base.y - 0.68 * hgt, w * 0.92, hgt * 0.04), Color("d62828"))
		draw_rect(Rect2(base.x - w * 0.44, base.y - 0.62 * hgt, w * 0.88, hgt * 0.035), Color("d62828"))
		draw_line(Vector2(base.x - w * 0.5, base.y - 0.1 * hgt), Vector2(base.x - w * 0.62, base.y - 0.45 * hgt), Color(1, 1, 1, 0.6), maxf(w * 0.12, 1.0))
	else:
		# devrilmiş lobut: yerde yatan kapsül
		var ang := pp.spin
		var dirv := Vector2(cos(ang), sin(ang) * 0.35)
		var plen := PIN_H * s * 0.9
		var a := base - dirv * plen * 0.5
		var b := base + dirv * plen * 0.5
		draw_line(a, b, Color("e6e1d6"), maxf(PIN_R * s * 1.4, 2.0))
		draw_circle(b, PIN_R * s * 0.55, Color("e6e1d6"))
		draw_line(a.lerp(b, 0.62), a.lerp(b, 0.66), Color("d62828"), maxf(PIN_R * s * 1.4, 2.0))


func draw_hud() -> void:
	draw_rect(Rect2(-2000, -2000, W + 4000, 2140), Color(0, 0, 0, 0.62))
	var box := 52.0
	var x0 := 128.0
	for pl in range(2):
		var y := 14.0 + pl * 62.0
		var active := pl == player and state != State.OVER
		draw_circle(Vector2(16, y + 26), 8, colors[pl])
		draw_string(font, Vector2(28, y + 24), pname(pl), HORIZONTAL_ALIGNMENT_LEFT, 100, 17, Color.WHITE if active else Color(1, 1, 1, 0.6))
		var fs := frame_scores(pl)
		for f in range(10):
			var r := Rect2(x0 + f * box, y, box - 2, 56)
			var on: bool = active and f == frame_i[pl]
			draw_rect(r, Color(1, 1, 1, 0.16 if on else 0.07))
			draw_rect(r, Color(1, 1, 1, 0.25), false, 1.0)
			var fr := frame_rolls(pl, f)
			var marks := roll_marks(fr, f == 9)
			for k in range(marks.size()):
				draw_string(font, Vector2(r.position.x + 2 + k * 16, r.position.y + 19), marks[k], HORIZONTAL_ALIGNMENT_CENTER, 16, 15, Color("f5c518") if marks[k] == "X" or marks[k] == "/" else Color.WHITE)
			if f < fs.size():
				draw_string(font, Vector2(r.position.x, r.position.y + 48), str(fs[f]), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 18, Color.WHITE)
		draw_string(font, Vector2(x0 + 10 * box + 2, y + 40), str(total(pl)), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("f5c518"))
	draw_rect(pause_rect, Color(1, 1, 1, 0.08))
	draw_rect(pause_rect, Color(1, 1, 1, 0.4), false, 2.0)
	var c2 := pause_rect.get_center()
	draw_rect(Rect2(c2.x - 12, c2.y - 16, 8, 32), Color.WHITE)
	draw_rect(Rect2(c2.x + 4, c2.y - 16, 8, 32), Color.WHITE)
	if state == State.AIM:
		draw_rect(Rect2(-2000, 1170, W + 4000, 2000), Color(0, 0, 0, 0.45))
		var info := "Frame %d · %s · %d. atış" % [mini(frame_i[player] + 1, 10), pname(player), roll_in_frame + 1]
		draw_string(font, Vector2(0, 1198), info, HORIZONTAL_ALIGNMENT_CENTER, W, 22, colors[player].lightened(0.35))
		var hint := "Topu tut, geri çek, bırak. Pistin altında kaydır: yer değiştir."
		if cpu[player]:
			hint = "Bilgisayar atıyor..."
		draw_string(font, Vector2(0, 1268), hint, HORIZONTAL_ALIGNMENT_CENTER, W, 16, Color(1, 1, 1, 0.75))
		if not cpu[player]:
			draw_rect(hook_rect, Color(1, 1, 1, 0.12))
			draw_line(Vector2(hook_rect.get_center().x, hook_rect.position.y), Vector2(hook_rect.get_center().x, hook_rect.end.y), Color(1, 1, 1, 0.4), 2.0)
			var kx := hook_rect.get_center().x + hook_set * hook_rect.size.x / 2.0
			draw_circle(Vector2(kx, hook_rect.get_center().y), 15, Color("f5c518"), true, -1.0, true)
			draw_string(font, Vector2(hook_rect.position.x - 140, hook_rect.position.y + 20), "Falso ◀", HORIZONTAL_ALIGNMENT_RIGHT, 130, 16, Color(1, 1, 1, 0.75))
			draw_string(font, Vector2(hook_rect.end.x + 10, hook_rect.position.y + 20), "▶", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.75))


func roll_marks(fr: Array, tenth: bool) -> Array:
	var out: Array = []
	for k in range(fr.size()):
		var v: int = fr[k]
		if v == 10 and (k == 0 or tenth and (out[k - 1] == "X" or out[k - 1] == "/")):
			out.append("X")
		elif k > 0 and out[k - 1] != "X" and out[k - 1] != "/" and int(fr[k - 1]) + v == 10:
			out.append("/")
		elif v == 0:
			out.append("-")
		else:
			out.append(str(v))
	return out


func overlay(title: String, sub: String, items: Array) -> void:
	draw_rect(Rect2(-2000, -2000, W + 4000, H + 4000), Color(0, 0, 0, 0.7))
	draw_string(font, Vector2(0, 470), title, HORIZONTAL_ALIGNMENT_CENTER, W, 48, Color("f5c518"))
	if sub != "":
		draw_string(font, Vector2(0, 535), sub, HORIZONTAL_ALIGNMENT_CENTER, W, 34, Color.WHITE)
	for i in range(items.size()):
		var r := menu_rect(i)
		draw_rect(r, Color("7b3fbf"))
		draw_rect(r, Color.WHITE, false, 3.0)
		draw_string(font, Vector2(r.position.x, r.position.y + 60), items[i], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 32, Color.WHITE)
