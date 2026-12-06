extends Node2D
# Penaltı Atışı — sırayla 5'er atış, eşitlikte seri penaltı.
# Şutçu topa dokunup kaleye doğru kaydırır: parmağın bıraktığı yer hedef,
# kaydırma hızı şutun hızı, yolu eğri çizmek falso verir.
# Kaleci olan oyuncu kalenin önüne dokunup sürükleyerek kaleciyi uçurur.

const W := 720.0
const H := 1280.0
const POST_L := 150.0       # direklerin iç kenarı
const POST_R := 570.0
const BAR_Y := 310.0        # üst direğin alt kenarı
const GROUND := 560.0       # kale çizgisi
const SPOT := Vector2(360, 1040)
const BALL_R := 26.0
const KEEPER_HOME := Vector2(360, 478)
const KEEPER_REACH := 55.0

enum State { READY, FLIGHT, RESULT, OVER }

var font: Font
var state: int = State.READY
var paused := false
var cpu := [false, false]
var difficulty := 1

var results: Array = [[], []]   # her oyuncunun atış sonuçları (true = gol)
var shooter := 0
var winner := -1

# şut
var swipe: Array = []
var swipe_t0 := 0.0
var swipe_touch := -1
var ball_start := SPOT
var ball_target := SPOT
var ball_curve := 0.0
var flight_time := 0.7
var t := 0.0
var outcome := ""
var result_timer := 0.0
var cpu_timer := 0.0

# kaleci
var keeper := KEEPER_HOME
var keeper_target := KEEPER_HOME
var keeper_touch := -1
var cpu_keeper_delay := -1.0

var pause_rect := Rect2(W - 86, 26, 70, 70)
var field_tex: Texture2D = preload("res://assets/penalti_saha.png")
var shade_tex: Texture2D = preload("res://assets/top_golge.png")
var pause_items := ["Devam Et", "Yeniden Başla", "Menü"]
var colors := [Color("e03131"), Color("1f6feb")]


func _ready() -> void:
	font = ThemeDB.fallback_font
	center_on_screen()
	get_viewport().size_changed.connect(center_on_screen)
	cpu[1] = Global.vs_cpu
	difficulty = Global.difficulty
	reset_match()


func reset_match() -> void:
	results = [[], []]
	shooter = 0
	winner = -1
	paused = false
	new_kick()


func new_kick() -> void:
	state = State.READY
	t = 0.0
	outcome = ""
	swipe.clear()
	swipe_touch = -1
	keeper_touch = -1
	keeper = KEEPER_HOME
	keeper_target = KEEPER_HOME
	ball_start = SPOT
	ball_target = SPOT
	cpu_timer = 1.1
	cpu_keeper_delay = -1.0


func keeper_player() -> int:
	return 1 - shooter


func pname(i: int) -> String:
	if cpu[i]:
		return "Bilgisayar"
	return "%d. Oyuncu" % (i + 1)


func goals(i: int) -> int:
	var g := 0
	for r in results[i]:
		if r:
			g += 1
	return g


# ---------------------------------------------------------------- dokunma

# Telefonun en-boy oranı farklıysa oyun alanı ekranın ortasında durur.
func center_on_screen() -> void:
	position = ((get_viewport_rect().size - Vector2(W, H)) / 2.0).floor()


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
			swipe.append(d.position - position)
		elif d.index == keeper_touch:
			keeper_target = clamp_keeper(d.position - position)


func touch_down(idx: int, p: Vector2) -> void:
	if state == State.OVER or paused:
		tap_menu(p)
		return
	if pause_rect.has_point(p):
		paused = true
		return
	if state == State.READY and not cpu[shooter] and p.distance_to(SPOT) < 140.0 and swipe_touch == -1:
		swipe_touch = idx
		swipe = [p]
		swipe_t0 = Time.get_ticks_msec() / 1000.0
		return
	if (state == State.READY or state == State.FLIGHT) and not cpu[keeper_player()] and p.y < 760.0 and p.y > 150.0:
		keeper_touch = idx
		keeper_target = clamp_keeper(p)


func touch_up(idx: int, p: Vector2) -> void:
	if idx == keeper_touch:
		keeper_touch = -1
	if idx != swipe_touch:
		return
	swipe_touch = -1
	swipe.append(p)
	var start: Vector2 = swipe[0]
	var v := p - start
	if v.length() < 70.0 or v.y > -40.0:
		swipe.clear()
		return
	var dur := maxf(Time.get_ticks_msec() / 1000.0 - swipe_t0, 0.05)
	var speed := v.length() / dur
	# Parmağın çizdiği yolun düz çizgiden sapması = falso
	var dir := v.normalized()
	var dev := 0.0
	for q in swipe:
		var off: float = (q - start).cross(dir)
		if absf(off) > absf(dev):
			dev = off
	var target := p
	if target.y > GROUND - 15.0:
		# Kaleye kadar kaydırmadıysa aynı yönde yerden giden şut.
		var k := (start.y - (GROUND - 15.0)) / -dir.y
		target = start + dir * k
	var ft := clampf(lerpf(0.95, 0.42, (speed - 500.0) / 2600.0), 0.42, 0.95)
	kick(target, clampf(-dev * 1.6, -170.0, 170.0), ft)


func clamp_keeper(p: Vector2) -> Vector2:
	return Vector2(clampf(p.x, POST_L - 20.0, POST_R + 20.0), clampf(p.y, BAR_Y + 10.0, KEEPER_HOME.y))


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


# ---------------------------------------------------------------- oyun akışı

func kick(target: Vector2, curve: float, ft: float) -> void:
	ball_target = target
	ball_curve = curve
	flight_time = ft
	t = 0.0
	state = State.FLIGHT
	if cpu[keeper_player()]:
		cpu_keeper_delay = [0.30, 0.27, 0.24, 0.20][difficulty]


func ball_pos(tt: float) -> Vector2:
	var base := ball_start.lerp(ball_target, tt)
	var d := (ball_target - ball_start).normalized()
	return base + Vector2(-d.y, d.x) * ball_curve * sin(PI * tt)


func _physics_process(delta: float) -> void:
	if paused or state == State.OVER:
		return
	if state == State.READY and cpu[shooter]:
		cpu_timer -= delta
		if cpu_timer <= 0.0:
			cpu_kick()
	if cpu[keeper_player()] and state == State.FLIGHT and cpu_keeper_delay >= 0.0:
		cpu_keeper_delay -= delta
		if cpu_keeper_delay < 0.0:
			var err: float = [150.0, 115.0, 85.0, 60.0][difficulty]
			keeper_target = clamp_keeper(ball_target + Vector2(randf_range(-err, err), randf_range(-err, err) * 0.6))
	# kaleci hareketi
	# Kaleci köşelere ancak erken davranırsa yetişir.
	var ks: float = [180.0, 210.0, 240.0, 270.0][difficulty] if cpu[keeper_player()] else 440.0
	keeper = keeper + (keeper_target - keeper).limit_length(ks * delta)

	if state == State.FLIGHT:
		t += delta / flight_time
		if t >= 1.0:
			t = 1.0
			resolve()
	elif state == State.RESULT:
		result_timer -= delta
		if result_timer <= 0.0:
			next_turn()


func cpu_kick() -> void:
	var miss: float = [0.12, 0.08, 0.05, 0.03][difficulty]
	var x: float
	var y: float
	if randf() < miss:
		# dışarı ya da üstten
		if randf() < 0.5:
			x = POST_L - 40.0 if randf() < 0.5 else POST_R + 40.0
			y = randf_range(BAR_Y + 40.0, GROUND - 20.0)
		else:
			x = randf_range(POST_L, POST_R)
			y = BAR_Y - 40.0
	else:
		# Köşeye nişan alır; zorluk arttıkça köşeye daha yakın vurur.
		var side := -1.0 if randf() < 0.5 else 1.0
		var high := randf() < 0.6
		var corner := Vector2(360.0 + side * 185.0, 340.0 if high else 538.0)
		var sc: float = [110.0, 85.0, 60.0, 40.0][difficulty]
		x = corner.x - side * randf() * sc
		y = corner.y + (1.0 if high else -1.0) * randf() * sc * 0.6
	var ft: float = [0.8, 0.68, 0.58, 0.5][difficulty]
	kick(Vector2(x, y), randf_range(-60.0, 60.0), ft)


func resolve() -> void:
	var p := ball_target
	var saved := keeper.distance_to(p) < KEEPER_REACH + BALL_R * 0.42
	var inside := p.x > POST_L and p.x < POST_R and p.y > BAR_Y and p.y < GROUND + 5.0
	var near_post := absf(p.x - POST_L) < 12.0 or absf(p.x - POST_R) < 12.0 or (absf(p.y - BAR_Y) < 12.0 and p.x > POST_L - 12.0 and p.x < POST_R + 12.0)
	var scored := false
	if near_post and p.y > BAR_Y - 12.0:
		outcome = "Direk!"
	elif not inside:
		outcome = "Dışarı!"
	elif saved:
		outcome = "Kurtardı!"
	else:
		outcome = "GOL!"
		scored = true
	results[shooter].append(scored)
	Global.vibrate(80 if scored else 40)
	state = State.RESULT
	result_timer = 1.5


func next_turn() -> void:
	var w := decided()
	if w != -1:
		winner = w
		state = State.OVER
		return
	shooter = 1 - shooter
	new_kick()


func decided() -> int:
	var ta: int = results[0].size()
	var tb: int = results[1].size()
	var ga := goals(0)
	var gb := goals(1)
	if ta <= 5 and tb <= 5 and not (ta == 5 and tb == 5):
		if ga + (5 - ta) < gb:
			return 1
		if gb + (5 - tb) < ga:
			return 0
		return -1
	if ta == tb and ga != gb:
		return 0 if ga > gb else 1
	return -1


# ---------------------------------------------------------------- çizim

func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(-2000, -2000, W + 4000, 2000 + 300), Color("12182c"))
	draw_rect(Rect2(-2000, 300, W + 4000, 3000), Color("2f8f46"))
	draw_texture(field_tex, Vector2.ZERO)
	# file
	var net := Color(1, 1, 1, 0.25)
	draw_rect(Rect2(POST_L, BAR_Y - 40, POST_R - POST_L, GROUND - BAR_Y + 40), Color(0, 0, 0, 0.12))
	for i in range(15):
		var x := POST_L + (POST_R - POST_L) * i / 14.0
		draw_line(Vector2(x, BAR_Y - 40), Vector2(x, GROUND), net, 1.0)
	for i in range(9):
		var y := BAR_Y - 40 + (GROUND - BAR_Y + 40) * i / 8.0
		draw_line(Vector2(POST_L, y), Vector2(POST_R, y), net, 1.0)
	# direkler
	draw_rect(Rect2(POST_L - 10, BAR_Y - 10, 10, GROUND - BAR_Y + 10), Color.WHITE)
	draw_rect(Rect2(POST_R, BAR_Y - 10, 10, GROUND - BAR_Y + 10), Color.WHITE)
	draw_rect(Rect2(POST_L - 10, BAR_Y - 10, POST_R - POST_L + 20, 10), Color.WHITE)

	# kaleci top kaleden önce mi sonra mı çizilmeli: top yaklaşınca önde
	var bp := ball_pos(t) if state != State.READY else SPOT
	var bs := lerpf(1.0, 0.42, t) if state != State.READY else 1.0
	if t > 0.97 and outcome != "Kurtardı!":
		draw_ball(bp, bs)
		draw_keeper()
	else:
		draw_keeper()
		draw_ball(bp, bs)

	# şut yolu (parmak izi)
	if swipe.size() > 1:
		draw_polyline(PackedVector2Array(swipe), Color(1, 1, 1, 0.5), 4.0)

	draw_hud()

	if state == State.RESULT:
		var good := outcome == "GOL!"
		draw_rect(Rect2(0, 640, W, 140), Color(0, 0, 0, 0.5))
		draw_string(font, Vector2(0, 735), outcome, HORIZONTAL_ALIGNMENT_CENTER, W, 72, Color("f5c518") if good else Color.WHITE)
	if state == State.OVER:
		overlay("%s kazandı!" % pname(winner), "%d - %d" % [goals(0), goals(1)], ["Rövanş", "Menü"])
	elif paused:
		overlay("Duraklatıldı", "", pause_items)


func draw_ball(p: Vector2, s: float) -> void:
	var shadow_y := lerpf(SPOT.y, GROUND, t) if state != State.READY else SPOT.y
	draw_circle(Vector2(p.x, shadow_y + 6), BALL_R * s, Color(0, 0, 0, 0.25))
	draw_circle(p, BALL_R * s, Color.WHITE)
	draw_circle(p, BALL_R * s * 0.36, Color("222222"))
	for k in range(5):
		var a := TAU * k / 5.0 + t * 12.0
		draw_circle(p + Vector2(cos(a), sin(a)) * BALL_R * s * 0.72, BALL_R * s * 0.18, Color("222222"))
	draw_texture_rect(shade_tex, Rect2(p - Vector2(BALL_R, BALL_R) * s, Vector2(BALL_R, BALL_R) * 2.0 * s), false)


func draw_keeper() -> void:
	var col: Color = colors[keeper_player()]
	# uçarken yana yatar
	var lean := clampf((keeper.x - KEEPER_HOME.x) / 220.0, -1.0, 1.0) * 1.2
	var lift := clampf((KEEPER_HOME.y - keeper.y) / 150.0, 0.0, 1.0)
	lean *= 1.0 - lift * 0.5
	draw_set_transform(keeper, lean, Vector2.ONE)
	draw_rect(Rect2(-26, -50, 52, 80), col)                      # gövde
	draw_rect(Rect2(-24, 30, 20, 50), Color("222222"))           # bacaklar
	draw_rect(Rect2(4, 30, 20, 50), Color("222222"))
	draw_circle(Vector2(0, -68), 20, Color("e0b080"))            # kafa
	draw_line(Vector2(-26, -40), Vector2(-70, -90 + lift * 40), col, 14.0)   # kollar
	draw_line(Vector2(26, -40), Vector2(70, -90 + lift * 40), col, 14.0)
	draw_circle(Vector2(-70, -90 + lift * 40), 12, Color("f5c518"))         # eldivenler
	draw_circle(Vector2(70, -90 + lift * 40), 12, Color("f5c518"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func draw_hud() -> void:
	draw_rect(Rect2(-2000, -2000, W + 4000, 2120), Color(0, 0, 0, 0.55))
	for i in range(2):
		var y := 46.0 + i * 46.0
		draw_circle(Vector2(26, y - 8), 9, colors[i])
		draw_string(font, Vector2(44, y), pname(i), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)
		var rs: Array = results[i]
		var n: int = maxi(5, rs.size())
		var start: int = rs.size() - 5 if rs.size() > 5 else 0
		for k in range(5):
			var idx := start + k
			var c := Color(1, 1, 1, 0.2)
			if idx < rs.size():
				c = Color("3ddc84") if rs[idx] else Color("ff4d4d")
			draw_circle(Vector2(250 + k * 34, y - 8), 12, c)
		draw_string(font, Vector2(430, y), str(goals(i)), HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color("f5c518"))
		if n > 5 and i == 0:
			draw_string(font, Vector2(470, 70), "Seri penaltı", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.7))
	# duraklat
	draw_rect(pause_rect, Color(1, 1, 1, 0.08))
	draw_rect(pause_rect, Color(1, 1, 1, 0.4), false, 2.0)
	var c2 := pause_rect.get_center()
	draw_rect(Rect2(c2.x - 12, c2.y - 16, 8, 32), Color.WHITE)
	draw_rect(Rect2(c2.x + 4, c2.y - 16, 8, 32), Color.WHITE)
	# sıra ve ipucu
	if state == State.READY or state == State.FLIGHT:
		var info := "Şut: %s   ·   Kaleci: %s" % [pname(shooter), pname(keeper_player())]
		draw_rect(Rect2(-2000, 1150, W + 4000, 2000), Color(0, 0, 0, 0.35))
		draw_string(font, Vector2(0, 1190), info, HORIZONTAL_ALIGNMENT_CENTER, W, 22, Color.WHITE)
		var hint := ""
		if not cpu[shooter]:
			hint = "Topa dokun, kaleye doğru kaydır. Eğri çizersen falso alır."
		if not cpu[keeper_player()]:
			hint += ("\n" if hint != "" else "") + "Kaleci: kalenin önüne dokunup sürükle."
		var lines := hint.split("\n")
		for k in range(lines.size()):
			draw_string(font, Vector2(0, 1224 + k * 24), lines[k], HORIZONTAL_ALIGNMENT_CENTER, W, 17, Color(1, 1, 1, 0.75))


func overlay(title: String, sub: String, items: Array) -> void:
	draw_rect(Rect2(-2000, -2000, W + 4000, H + 4000), Color(0, 0, 0, 0.7))
	draw_string(font, Vector2(0, 470), title, HORIZONTAL_ALIGNMENT_CENTER, W, 48, Color("f5c518"))
	if sub != "":
		draw_string(font, Vector2(0, 535), sub, HORIZONTAL_ALIGNMENT_CENTER, W, 34, Color.WHITE)
	for i in range(items.size()):
		var r := menu_rect(i)
		draw_rect(r, Color("2f8f46"))
		draw_rect(r, Color.WHITE, false, 3.0)
		draw_string(font, Vector2(r.position.x, r.position.y + 60), items[i], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 32, Color.WHITE)
