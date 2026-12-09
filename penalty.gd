extends Node2D
# Penaltı Atışı — iki oyuncu (ya da oyuncu ve bilgisayar) sırayla yapay zeka
# kaleciye penaltı atar. 5'er atış, eşitlikte seri penaltı.
# Şut: topa dokunup kaleye doğru kaydır. Parmağın bıraktığı yer hedef,
# kaydırma hızı şutun hızı, yolu eğri çizmek falso verir.
# Kalecinin vuruş alanı çizimiyle birebir aynı: top kaleciye değerse gol olmaz.

const W := 720.0
const H := 1280.0
const POST_L := 150.0       # direklerin iç kenarı
const POST_R := 570.0
const BAR_Y := 310.0        # üst direğin alt kenarı
const GROUND := 560.0       # kale çizgisi
const SPOT := Vector2(360, 1040)
const BALL_R := 26.0
const BALL_END_SCALE := 0.42
const KEEPER_SCALE := 0.74       # kale 7.32 m ise kaleci ~2 m boyunda
const KEEPER_HOME := Vector2(360, 499)

enum State { READY, FLIGHT, RESULT, OVER }

# Kaleci zorlukları: tepki süresi (sn), tahmin hatası (px), hız (px/sn)
var k_delay := [0.42, 0.37, 0.32, 0.28]
var k_error := [140.0, 105.0, 80.0, 60.0]
var k_speed := [180.0, 230.0, 270.0, 310.0]

var font: Font
var state: int = State.READY
var paused := false
var cpu := [false, false]       # şutçular: bilgisayar mı?
var difficulty := 1             # kaleci (ve bilgisayar şutçu) zorluğu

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
var ball_stop := SPOT           # top kaleciye/direğe çarptığı yer
var ball_stop_scale := 1.0
var deflect := Vector2.ZERO
var result_age := 0.0

# kaleci
var keeper := KEEPER_HOME
var keeper_target := KEEPER_HOME
var keeper_delay := -1.0
var idle_t := 0.0
var idle_x := 360.0           # şuttan önce kalecinin kale çizgisinde gezindiği yer
var idle_change := 0.0
var guessed := false          # şut anında bir köşeye erkenden atladı mı
const K_GUESS := [0.30, 0.24, 0.18, 0.12]   # erken tahmin olasılığı (zorluğa göre)

var pause_rect := Rect2(W - 86, 26, 70, 70)
var field_tex: Texture2D = preload("res://assets/penalti_saha.png")
var shade_tex: Texture2D = preload("res://assets/top_golge.png")
var pause_items := ["Devam Et", "Yeniden Başla", "Menü"]
var colors := [Color("e03131"), Color("1f6feb")]
var kit := Color("c6f432")


func _ready() -> void:
	font = ThemeDB.fallback_font
	center_on_screen()
	get_viewport().size_changed.connect(center_on_screen)
	cpu[1] = Global.vs_cpu
	difficulty = Global.difficulty
	reset_match()


# Telefonun en-boy oranı farklıysa oyun alanı ekranın ortasında durur.
func center_on_screen() -> void:
	position = ((get_viewport_rect().size - Vector2(W, H)) / 2.0).floor()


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
	keeper = KEEPER_HOME
	keeper_target = KEEPER_HOME
	keeper_delay = -1.0
	ball_start = SPOT
	ball_target = SPOT
	cpu_timer = 1.1
	result_age = 0.0
	# her atışta şutçunun ayarları sıfırlanır
	aim = Vector2(360, 430)
	curve_set = 0.0
	touch_mode = ""
	pull_start = Vector2.ZERO
	pull_now = Vector2.ZERO
	# kaleci yeniden hazır duruşa
	idle_change = 0.0
	idle_x = KEEPER_HOME.x
	guessed = false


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
#  - kalede nişangâhı sürükle: şutun gideceği yer
#  - topa dokun, geriye çek ve bırak: çekme uzunluğu şutun gücü; güç arttıkça
#    şut hızlanır ama isabet biraz azalır
#  - alttaki Falso çubuğu topun havada ne kadar kavis çizeceğini belirler
var touch_mode := ""
var aim := Vector2(360, 430)
var pull_start := Vector2.ZERO
var pull_now := Vector2.ZERO
var curve_set := 0.0
var curve_rect := Rect2(170, 1238, 380, 24)


func touch_down(idx: int, p: Vector2) -> void:
	if state == State.OVER or paused:
		tap_menu(p)
		return
	if pause_rect.has_point(p):
		paused = true
		return
	if state != State.READY or cpu[shooter] or swipe_touch != -1:
		return
	if curve_rect.grow(18).has_point(p):
		swipe_touch = idx
		touch_mode = "curve"
		touch_move(p)
	elif p.distance_to(SPOT) < 120.0:
		swipe_touch = idx
		touch_mode = "pull"
		pull_start = p
		pull_now = p
	elif p.y > 230.0 and p.y < 760.0:
		swipe_touch = idx
		touch_mode = "aim"
		touch_move(p)


func touch_move(p: Vector2) -> void:
	if touch_mode == "aim":
		aim = Vector2(clampf(p.x, POST_L - 50.0, POST_R + 50.0), clampf(p.y, BAR_Y - 50.0, GROUND - 12.0))
	elif touch_mode == "pull":
		pull_now = p
	elif touch_mode == "curve":
		curve_set = clampf((p.x - curve_rect.get_center().x) / (curve_rect.size.x / 2.0), -1.0, 1.0)
		if absf(curve_set) < 0.08:
			curve_set = 0.0


func pull_power() -> float:
	var u := pull_start - pull_now
	if u.y > -10.0:
		return 0.0
	return clampf((u.length() - 30.0) / 220.0, 0.0, 1.0)


func touch_up(idx: int, p: Vector2) -> void:
	if idx != swipe_touch:
		return
	swipe_touch = -1
	var mode := touch_mode
	touch_mode = ""
	if mode != "pull":
		return
	pull_now = p
	var pw := pull_power()
	if pw <= 0.02:
		return
	# güçlü şut hızlı ama biraz dağılır
	var spread := 6.0 + pw * pw * 34.0
	var target := aim + Vector2(randfn(0.0, spread), randfn(0.0, spread * 0.6))
	kick(target, curve_set * 150.0, lerpf(0.95, 0.42, pw))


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


# ---------------------------------------------------------------- şut ve kaleci

func kick(target: Vector2, curve: float, ft: float) -> void:
	ball_target = target
	ball_curve = curve
	flight_time = ft
	t = 0.0
	state = State.FLIGHT
	keeper_delay = k_delay[difficulty]
	# bazen kaleci şutu beklemeden bir köşeye erken atlar (doğru da olabilir yanlış da)
	guessed = randf() < K_GUESS[difficulty]
	if guessed:
		var side := -1.0 if randf() < 0.5 else 1.0
		keeper_target = Vector2(KEEPER_HOME.x + side * randf_range(110.0, 190.0), randf_range(BAR_Y + 40.0, KEEPER_HOME.y))
		keeper_delay = -1.0


func ball_pos(tt: float) -> Vector2:
	var base := ball_start.lerp(ball_target, tt)
	var d := (ball_target - ball_start).normalized()
	return base + Vector2(-d.y, d.x) * ball_curve * sin(PI * tt)


func ball_scale(tt: float) -> float:
	return lerpf(1.0, BALL_END_SCALE, tt)


# Kalecinin duruşu: yana uçtukça yatar, yükseldikçe kolları açılır.
func keeper_lean() -> float:
	var lift := keeper_lift()
	if state == State.READY:
		return clampf((keeper.x - idle_x) / 120.0, -0.2, 0.2)   # adım atarken hafif eğilir
	return clampf((keeper.x - KEEPER_HOME.x) / 170.0, -1.0, 1.0) * 1.4 * (1.0 - lift * 0.4)


func keeper_lift() -> float:
	return clampf((KEEPER_HOME.y - keeper.y) / 150.0, 0.0, 1.0)


# Kalecinin vücut parçaları, kendi koordinatlarında (çizim de bunları kullanır)
func keeper_parts() -> Dictionary:
	var lift := keeper_lift()
	var k := KEEPER_SCALE
	# hazır duruşta kollar yana açık ve hafifçe sallanır; uçarken iki kol da
	# başın üstünden uçtuğu yöne uzanır (vücutla birlikte döner)
	var stretch := clampf(absf(keeper_lean()) / 0.9 + lift * 0.6, 0.0, 1.0)
	var wave := sin(idle_t * 6.0) * 6.0 * (1.0 - stretch) if state == State.READY else 0.0
	var hand_y := (-92.0 + lift * 40.0) * k
	var open_l := Vector2(-74 * k, hand_y + wave * k)
	var open_r := Vector2(74 * k, hand_y - wave * k)
	var up_l := Vector2(-16 * k, -128 * k)
	var up_r := Vector2(16 * k, -128 * k)
	var hl := open_l.lerp(up_l, stretch)
	var hr := open_r.lerp(up_r, stretch)
	return {
		"body": Rect2(-28 * k, -52 * k, 56 * k, 84 * k),
		"legs": Rect2(-26 * k, 30 * k, 52 * k, 52 * k),
		"head": [Vector2(0, -72 * k), 21.0 * k],
		"arm_l": [Vector2(-28 * k, -42 * k), hl],
		"arm_r": [Vector2(28 * k, -42 * k), hr],
		"glove_l": [hl, 14.0 * k],
		"glove_r": [hr, 14.0 * k],
	}


func keeper_touches(p: Vector2, r: float) -> bool:
	var lp := (p - keeper).rotated(-keeper_lean())
	var parts := keeper_parts()
	for key in ["body", "legs"]:
		var rect: Rect2 = parts[key]
		var cp := Vector2(clampf(lp.x, rect.position.x, rect.end.x), clampf(lp.y, rect.position.y, rect.end.y))
		if cp.distance_to(lp) <= r:
			return true
	for key in ["head", "glove_l", "glove_r"]:
		var c: Array = parts[key]
		if lp.distance_to(c[0]) <= r + float(c[1]):
			return true
	for key in ["arm_l", "arm_r"]:
		var seg: Array = parts[key]
		var cp2 := Geometry2D.get_closest_point_to_segment(lp, seg[0], seg[1])
		if cp2.distance_to(lp) <= r + 8.0 * KEEPER_SCALE:
			return true
	return false


func hits_frame(p: Vector2, r: float) -> bool:
	# direkler (10 px kalınlık) ve üst direk
	var posts := [Rect2(POST_L - 10, BAR_Y - 10, 10, GROUND - BAR_Y + 10), Rect2(POST_R, BAR_Y - 10, 10, GROUND - BAR_Y + 10), Rect2(POST_L - 10, BAR_Y - 10, POST_R - POST_L + 20, 10)]
	for rect in posts:
		var rr: Rect2 = rect
		var cp := Vector2(clampf(p.x, rr.position.x, rr.end.x), clampf(p.y, rr.position.y, rr.end.y))
		if cp.distance_to(p) <= r:
			return true
	return false


func _physics_process(delta: float) -> void:
	if paused or state == State.OVER:
		return
	step(delta)


func step(delta: float) -> void:
	if state == State.READY and cpu[shooter]:
		cpu_timer -= delta
		if cpu_timer <= 0.0:
			cpu_kick()
	# kaleci
	idle_t += delta
	if state == State.READY:
		# şuttan önce kale çizgisinde sağa-sola adım atar, yerinde zıplar
		idle_change -= delta
		if idle_change <= 0.0:
			idle_change = randf_range(0.5, 1.2)
			idle_x = KEEPER_HOME.x + randf_range(-60.0, 60.0)
		keeper_target = Vector2(idle_x, KEEPER_HOME.y)
	elif state == State.FLIGHT and keeper_delay >= 0.0:
		keeper_delay -= delta
		if keeper_delay < 0.0:
			var err: float = k_error[difficulty]
			var guess := ball_target + Vector2(randf_range(-err, err), randf_range(-err, err) * 0.6)
			keeper_target = Vector2(clampf(guess.x, POST_L - 10.0, POST_R + 10.0), clampf(guess.y, BAR_Y + 30.0, KEEPER_HOME.y))
	if state == State.READY:
		keeper += (keeper_target - keeper).limit_length(150.0 * delta)
	elif state != State.RESULT:
		keeper += (keeper_target - keeper).limit_length(k_speed[difficulty] * delta)

	if state == State.FLIGHT:
		t = minf(t + delta / flight_time, 1.0)
		var bp := ball_pos(t)
		var br := BALL_R * ball_scale(t)
		# top kale çizgisine yaklaşınca kaleciye ya da direğe değiyor mu?
		if t > 0.95:
			if keeper_touches(bp, br):
				finish_kick("Kurtardı!", false, bp, (bp - keeper).normalized())
				return
			if hits_frame(bp, br) and t > 0.96:
				finish_kick("Direk!", false, bp, (SPOT - bp).normalized())
				return
		if t >= 1.0:
			var p := ball_target
			var inside := p.x > POST_L and p.x < POST_R and p.y > BAR_Y and p.y < GROUND + 5.0
			if inside:
				finish_kick("GOL!", true, p, Vector2.ZERO)
			else:
				finish_kick("Dışarı!", false, p, (p - SPOT).normalized())
	elif state == State.RESULT:
		result_timer -= delta
		result_age += delta
		if result_timer <= 0.0:
			next_turn()


func finish_kick(text: String, scored: bool, at: Vector2, dir: Vector2) -> void:
	outcome = text
	ball_stop = at
	ball_stop_scale = ball_scale(t)
	deflect = dir
	results[shooter].append(scored)
	Global.vibrate(80 if scored else 40)
	state = State.RESULT
	result_timer = 1.6
	result_age = 0.0


func cpu_kick() -> void:
	var miss: float = [0.12, 0.08, 0.05, 0.03][difficulty]
	var x: float
	var y: float
	if randf() < miss:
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
		var corner := Vector2(360.0 + side * 180.0, 345.0 if high else 535.0)
		var sc: float = [130.0, 100.0, 75.0, 50.0][difficulty]
		x = corner.x - side * randf() * sc
		y = corner.y + (1.0 if high else -1.0) * randf() * sc * 0.6
	var ft: float = [0.78, 0.66, 0.56, 0.48][difficulty]
	kick(Vector2(x, y), randf_range(-60.0, 60.0), ft)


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

	# topun yeri
	var bp := SPOT
	var bs := 1.0
	if state == State.FLIGHT:
		bp = ball_pos(t)
		bs = ball_scale(t)
	elif state == State.RESULT or state == State.OVER:
		bs = ball_stop_scale
		if outcome == "GOL!":
			bp = ball_stop + Vector2(0, minf(result_age, 0.3) * 60.0)
		else:
			bp = ball_stop + deflect * minf(result_age, 0.6) * 420.0
			bs = ball_stop_scale * (1.0 + minf(result_age, 0.6) * 0.6)
	var behind := (state == State.RESULT or state == State.OVER) and outcome == "GOL!"
	if behind:
		draw_ball(bp, bs)
		draw_keeper()
	else:
		draw_keeper()
		draw_ball(bp, bs)

	if state == State.READY and not cpu[shooter]:
		draw_aim()

	draw_hud()

	if state == State.RESULT:
		var good := outcome == "GOL!"
		draw_rect(Rect2(-2000, 640, W + 4000, 140), Color(0, 0, 0, 0.5))
		draw_string(font, Vector2(0, 735), outcome, HORIZONTAL_ALIGNMENT_CENTER, W, 72, Color("f5c518") if good else Color.WHITE)
	if state == State.OVER:
		overlay("%s kazandı!" % pname(winner), "%d - %d" % [goals(0), goals(1)], ["Rövanş", "Menü"])
	elif paused:
		overlay("Duraklatıldı", "", pause_items)


func draw_aim() -> void:
	# nişangâh
	var c := Color("ffd43b")
	draw_arc(aim, 20, 0, TAU, 40, c, 3.0, true)
	draw_line(aim - Vector2(30, 0), aim - Vector2(10, 0), c, 3.0)
	draw_line(aim + Vector2(10, 0), aim + Vector2(30, 0), c, 3.0)
	draw_line(aim - Vector2(0, 30), aim - Vector2(0, 10), c, 3.0)
	draw_line(aim + Vector2(0, 10), aim + Vector2(0, 30), c, 3.0)
	# topun yolu (falso dahil)
	var d := (aim - SPOT).normalized()
	for k in range(1, 12):
		var tt := k / 12.0
		var q := SPOT.lerp(aim, tt) + Vector2(-d.y, d.x) * curve_set * 150.0 * sin(PI * tt)
		draw_circle(q, lerpf(6.0, 3.0, tt), Color(1, 1, 1, 0.55), true, -1.0, true)
	if touch_mode == "pull":
		var u := pull_start - pull_now
		draw_line(SPOT, SPOT - u.limit_length(250.0), Color(1, 1, 1, 0.6), 4.0)
		var pw := pull_power()
		var bar := Rect2(SPOT.x + 70, SPOT.y - 130, 18, 140)
		draw_rect(bar, Color(0, 0, 0, 0.45))
		draw_rect(Rect2(bar.position.x, bar.end.y - bar.size.y * pw, bar.size.x, bar.size.y * pw), Color("3ddc84").lerp(Color("ff4d4d"), pw))
		draw_rect(bar, Color(1, 1, 1, 0.6), false, 2.0)
		draw_string(font, Vector2(bar.position.x - 20, bar.position.y - 8), "%d%%" % int(pw * 100), HORIZONTAL_ALIGNMENT_CENTER, 58, 16, Color.WHITE)


func draw_ball(p: Vector2, s: float) -> void:
	var shadow_y := SPOT.y
	if state == State.FLIGHT:
		shadow_y = lerpf(SPOT.y, GROUND, t)
	elif state != State.READY:
		shadow_y = GROUND
	draw_circle(Vector2(p.x, shadow_y + 6), BALL_R * s, Color(0, 0, 0, 0.25))
	draw_circle(p, BALL_R * s, Color.WHITE)
	draw_circle(p, BALL_R * s * 0.36, Color("222222"))
	for k in range(5):
		var a := TAU * k / 5.0 + t * 12.0
		draw_circle(p + Vector2(cos(a), sin(a)) * BALL_R * s * 0.72, BALL_R * s * 0.18, Color("222222"))
	draw_texture_rect(shade_tex, Rect2(p - Vector2(BALL_R, BALL_R) * s, Vector2(BALL_R, BALL_R) * 2.0 * s), false)


func draw_keeper() -> void:
	var parts := keeper_parts()
	draw_set_transform(keeper + Vector2(8, 11), keeper_lean(), Vector2.ONE)
	var shadow := Color(0, 0, 0, 0.18)
	draw_rect(parts["body"], shadow)
	var hop := Vector2(0, -absf(sin(idle_t * 7.0)) * 6.0) if state == State.READY else Vector2.ZERO
	draw_set_transform(keeper + hop, keeper_lean(), Vector2.ONE)
	var k := KEEPER_SCALE
	var legs: Rect2 = parts["legs"]
	draw_rect(Rect2(legs.position, Vector2(legs.size.x * 0.42, legs.size.y)), Color("1b1b1b"))
	draw_rect(Rect2(legs.position + Vector2(legs.size.x * 0.58, 0), Vector2(legs.size.x * 0.42, legs.size.y)), Color("1b1b1b"))
	for side in ["arm_l", "arm_r"]:
		var seg: Array = parts[side]
		draw_line(seg[0], seg[1], kit.darkened(0.15), 16.0 * k)
	var body: Rect2 = parts["body"]
	draw_rect(body, kit)
	draw_rect(Rect2(body.position, Vector2(body.size.x, 14 * k)), kit.darkened(0.25))
	draw_string(font, Vector2(body.position.x, 0), "1", HORIZONTAL_ALIGNMENT_CENTER, body.size.x, int(30 * k), Color(0, 0, 0, 0.6))
	var head: Array = parts["head"]
	draw_circle(head[0], head[1], Color("e0b080"))
	draw_circle(head[0] + Vector2(0, -8 * k), head[1] * 0.8, Color("3a2a1a"))
	for side in ["glove_l", "glove_r"]:
		var g: Array = parts[side]
		draw_circle(g[0], g[1], Color("ff7a1a"))
		draw_circle(g[0], g[1] * 0.55, Color("ffd08a"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func draw_hud() -> void:
	draw_rect(Rect2(-2000, -2000, W + 4000, 2120), Color(0, 0, 0, 0.55))
	for i in range(2):
		var y := 46.0 + i * 46.0
		draw_circle(Vector2(26, y - 8), 9, colors[i])
		draw_string(font, Vector2(44, y), pname(i), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)
		var rs: Array = results[i]
		var start: int = rs.size() - 5 if rs.size() > 5 else 0
		for k in range(5):
			var idx := start + k
			var c := Color(1, 1, 1, 0.2)
			if idx < rs.size():
				c = Color("3ddc84") if rs[idx] else Color("ff4d4d")
			draw_circle(Vector2(250 + k * 34, y - 8), 12, c)
		draw_string(font, Vector2(430, y), str(goals(i)), HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color("f5c518"))
	if results[0].size() > 5 or results[1].size() > 5:
		draw_string(font, Vector2(470, 70), "Seri penaltı", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.7))
	draw_rect(pause_rect, Color(1, 1, 1, 0.08))
	draw_rect(pause_rect, Color(1, 1, 1, 0.4), false, 2.0)
	var c2 := pause_rect.get_center()
	draw_rect(Rect2(c2.x - 12, c2.y - 16, 8, 32), Color.WHITE)
	draw_rect(Rect2(c2.x + 4, c2.y - 16, 8, 32), Color.WHITE)
	if state == State.READY or state == State.FLIGHT:
		draw_rect(Rect2(-2000, 1150, W + 4000, 2000), Color(0, 0, 0, 0.35))
		var info := "Sıra: %s   ·   Kaleci: %s" % [pname(shooter), Global.DIFFICULTY_NAMES[difficulty]]
		draw_string(font, Vector2(0, 1182), info, HORIZONTAL_ALIGNMENT_CENTER, W, 22, Color.WHITE)
		var hint := "Kalede nişanı sürükle. Topu geri çekip bırak: çekiş = güç."
		if cpu[shooter]:
			hint = "Bilgisayar atıyor..."
		draw_string(font, Vector2(0, 1212), hint, HORIZONTAL_ALIGNMENT_CENTER, W, 16, Color(1, 1, 1, 0.75))
		if not cpu[shooter] and state == State.READY:
			draw_rect(curve_rect, Color(1, 1, 1, 0.12))
			draw_line(Vector2(curve_rect.get_center().x, curve_rect.position.y), Vector2(curve_rect.get_center().x, curve_rect.end.y), Color(1, 1, 1, 0.4), 2.0)
			var kx := curve_rect.get_center().x + curve_set * curve_rect.size.x / 2.0
			draw_circle(Vector2(kx, curve_rect.get_center().y), 14, Color("ffd43b"), true, -1.0, true)
			draw_string(font, Vector2(curve_rect.position.x - 150, curve_rect.position.y + 19), "Falso ◀", HORIZONTAL_ALIGNMENT_RIGHT, 140, 16, Color(1, 1, 1, 0.75))
			draw_string(font, Vector2(curve_rect.end.x + 10, curve_rect.position.y + 19), "▶", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.75))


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
