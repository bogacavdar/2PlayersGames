extends Node2D
# Hava Hokeyi — telefon masaya konur, iki oyuncu karşılıklı oynar.
# Alt yarı 1. oyuncu, üst yarı 2. oyuncu (ya da bilgisayar). Çoklu dokunma
# desteklenir: iki parmak aynı anda kendi tokmağını sürer. 7 gole ilk
# ulaşan kazanır.

const W := 720.0
const H := 1280.0
const L := 36.0          # masa sol kenarı
const RT := 684.0        # masa sağ kenarı
const TOP := 60.0
const BOT := 1220.0
const MID := (TOP + BOT) / 2.0
const GOAL_W := 310.0
const PUCK_R := 30.0
const MALLET_R := 48.0
const MAX_PUCK := 2600.0
const PUCK_FRICTION := 0.35
const WALL_REST := 0.9
const SUBSTEPS := 8
const WIN_SCORE := 7

enum State { PLAY, GOAL, OVER }

var font: Font
var puck := Vector2(W / 2.0, MID)
var puck_v := Vector2.ZERO
var mallets: Array = [Vector2(W / 2.0, BOT - 150), Vector2(W / 2.0, TOP + 150)]
var mallet_prev: Array = [Vector2(W / 2.0, BOT - 150), Vector2(W / 2.0, TOP + 150)]
var mallet_v: Array = [Vector2.ZERO, Vector2.ZERO]
var targets: Array = [Vector2(W / 2.0, BOT - 150), Vector2(W / 2.0, TOP + 150)]
var touches := {}        # dokunma indeksi -> oyuncu
var score: Array = [0, 0]
var state: int = State.PLAY
var timer := 0.0
var last_scorer := -1
var winner := -1
var paused := false
var cpu := [false, false]
var difficulty := 1

var pause_rect := Rect2(W - 92, MID - 40, 80, 80)
var table_tex: Texture2D = preload("res://assets/hokey_masa.png")
var shade_tex: Texture2D = preload("res://assets/top_golge.png")
var pause_items := ["Devam Et", "Yeniden Başla", "Menü"]


func _ready() -> void:
	font = ThemeDB.fallback_font
	center_on_screen()
	get_viewport().size_changed.connect(center_on_screen)
	cpu[1] = Global.vs_cpu
	difficulty = Global.difficulty
	reset_match()


func reset_match() -> void:
	score = [0, 0]
	winner = -1
	paused = false
	touches.clear()
	place_puck(-1)
	mallets = [Vector2(W / 2.0, BOT - 150), Vector2(W / 2.0, TOP + 150)]
	mallet_prev = mallets.duplicate()
	targets = mallets.duplicate()
	state = State.PLAY


func place_puck(conceded_by: int) -> void:
	# Golü yiyen oyuncunun yarısından başlar.
	puck_v = Vector2.ZERO
	if conceded_by == 0:
		puck = Vector2(W / 2.0, MID + 160)
	elif conceded_by == 1:
		puck = Vector2(W / 2.0, MID - 160)
	else:
		puck = Vector2(W / 2.0, MID)


func player_name(i: int) -> String:
	if cpu[i]:
		return "Bilgisayar"
	return "%d. Oyuncu" % (i + 1)


# ---------------------------------------------------------------- dokunma

# Telefonun en-boy oranı farklıysa oyun alanı ekranın ortasında durur.
func center_on_screen() -> void:
	position = ((get_viewport_rect().size - Vector2(W, H)) / 2.0).floor()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		var p := t.position - position
		if t.pressed:
			if state == State.OVER or paused:
				tap_menu(p)
				return
			if pause_rect.has_point(p):
				paused = true
				touches.clear()
				return
			var who := 0 if p.y > MID else 1
			if cpu[who]:
				return
			touches[t.index] = who
			targets[who] = p
		else:
			touches.erase(t.index)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if touches.has(d.index):
			targets[touches[d.index]] = d.position - position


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
	return Rect2(150, 540 + i * 120, 420, 96)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if state == State.OVER:
			Global.go("res://mode_menu.tscn")
		else:
			paused = not paused


# ---------------------------------------------------------------- fizik

func _physics_process(delta: float) -> void:
	if paused or state == State.OVER:
		return
	if state == State.GOAL:
		timer -= delta
		if timer <= 0.0:
			state = State.PLAY
		return
	for i in range(2):
		if cpu[i]:
			targets[i] = cpu_target(i, delta)
	var dt := delta / SUBSTEPS
	for i in range(2):
		mallet_prev[i] = mallets[i]
	for s in range(SUBSTEPS):
		move_mallets(dt, delta)
		step_puck(dt)
		if state != State.PLAY:
			break
	for i in range(2):
		mallet_v[i] = (mallets[i] - mallet_prev[i]) / delta
	air_nudge(delta)


func clamp_mallet(i: int, p: Vector2) -> Vector2:
	var x := clampf(p.x, L + MALLET_R, RT - MALLET_R)
	var y: float
	if i == 0:
		y = clampf(p.y, MID + MALLET_R, BOT - MALLET_R)
	else:
		y = clampf(p.y, TOP + MALLET_R, MID - MALLET_R)
	return Vector2(x, y)


func move_mallets(dt: float, _frame: float) -> void:
	for i in range(2):
		var target: Vector2 = clamp_mallet(i, targets[i])
		var cur: Vector2 = mallets[i]
		# Parmağı takip eder ama ışınlanmaz; çok hızlı darbe de sınırlı.
		var max_step := (cpu_speed() if cpu[i] else 5200.0) * dt
		mallets[i] = cur + (target - cur).limit_length(max_step)


var stuck_time := 0.0
var stuck_anchor := Vector2.ZERO
var cpu_retreat: Array = [0.0, 0.0]


# Disk duvar dibinde aynı küçük alanda kalıyorsa (dursa da, tokmakla duvar
# arasında sekip dursa da) takılmış sayılır: gerçek masadaki hava akımı gibi
# ortaya doğru itilir, bilgisayar da bir an geri çekilip yol verir.
func air_nudge(delta: float) -> void:
	for i in range(2):
		cpu_retreat[i] = maxf(cpu_retreat[i] - delta, 0.0)
	var near_wall := puck.x < L + PUCK_R + 60.0 or puck.x > RT - PUCK_R - 60.0 or puck.y < TOP + PUCK_R + 60.0 or puck.y > BOT - PUCK_R - 60.0
	if near_wall and puck.distance_to(stuck_anchor) < 50.0:
		stuck_time += delta
	else:
		stuck_anchor = puck
		stuck_time = 0.0
	if stuck_time > 1.0:
		var c := Vector2(W / 2.0, MID + (-180.0 if puck.y < MID else 180.0))
		puck_v = (c - puck).normalized() * 520.0
		stuck_time = 0.0
		stuck_anchor = puck
		var side := 1 if puck.y < MID else 0
		cpu_retreat[side] = 0.6


func step_puck(dt: float) -> void:
	puck_v -= puck_v * PUCK_FRICTION * dt
	puck += puck_v * dt

	var in_goal_x := absf(puck.x - W / 2.0) < GOAL_W / 2.0 - PUCK_R * 0.3
	# Yan duvarlar
	if puck.x < L + PUCK_R:
		puck.x = L + PUCK_R
		puck_v.x = absf(puck_v.x) * WALL_REST
	elif puck.x > RT - PUCK_R:
		puck.x = RT - PUCK_R
		puck_v.x = -absf(puck_v.x) * WALL_REST
	# Üst/alt duvarlar ve kaleler
	if puck.y < TOP + PUCK_R:
		if in_goal_x:
			if puck.y < TOP - PUCK_R:
				goal(0)
				return
		else:
			puck.y = TOP + PUCK_R
			puck_v.y = absf(puck_v.y) * WALL_REST
	elif puck.y > BOT - PUCK_R:
		if in_goal_x:
			if puck.y > BOT + PUCK_R:
				goal(1)
				return
		else:
			puck.y = BOT - PUCK_R
			puck_v.y = -absf(puck_v.y) * WALL_REST

	# Tokmaklar
	for i in range(2):
		var m: Vector2 = mallets[i]
		var d := puck - m
		var dist := d.length()
		var min_d := PUCK_R + MALLET_R
		if dist < min_d and dist > 0.001:
			var n := d / dist
			puck = m + n * min_d
			var mv: Vector2 = (mallets[i] - mallet_prev[i]) / maxf(dt * SUBSTEPS, 0.0001)
			var rel := puck_v - mv
			var vn := rel.dot(n)
			if vn < 0.0:
				rel -= n * vn * 1.85
				puck_v = rel + mv * 0.9
			if puck_v.length() > MAX_PUCK:
				puck_v = puck_v.limit_length(MAX_PUCK)
			# Disk duvarla tokmak arasında sıkışmasın: duvar diski geri iterse
			# tokmak geri çekilir.
			var in_mouth := absf(puck.x - W / 2.0) < GOAL_W / 2.0
			puck.x = clampf(puck.x, L + PUCK_R, RT - PUCK_R)
			if not in_mouth:
				puck.y = clampf(puck.y, TOP + PUCK_R, BOT - PUCK_R)
			if puck.distance_to(mallets[i]) < min_d - 0.5:
				mallets[i] = clamp_mallet(i, puck - n * min_d)


func goal(scorer: int) -> void:
	score[scorer] += 1
	last_scorer = scorer
	Global.vibrate(60)
	if score[scorer] >= WIN_SCORE:
		winner = scorer
		state = State.OVER
		return
	state = State.GOAL
	timer = 1.2
	place_puck(1 - scorer)


# ---------------------------------------------------------------- bilgisayar

func cpu_speed() -> float:
	return [650.0, 1000.0, 1450.0, 2000.0][difficulty]


func cpu_target(i: int, _delta: float) -> Vector2:
	if cpu_retreat[i] > 0.0:
		return Vector2(W / 2.0, TOP + 120.0 if i == 1 else BOT - 120.0)
	# Üst yarıdaki bilgisayar (i == 1) ya da test için alt yarı (i == 0).
	var own_goal_y := TOP if i == 1 else BOT
	var dir_to_own := -1.0 if i == 1 else 1.0
	# Orta çizgideki disk iki tarafın da erişiminde: ikisi de saldırabilir.
	var in_own_half := (puck.y < MID + PUCK_R + 10.0) if i == 1 else (puck.y > MID - PUCK_R - 10.0)
	var home := Vector2(W / 2.0, own_goal_y + (110.0 if i == 1 else -110.0))
	var opp_goal := Vector2(W / 2.0, BOT if i == 1 else TOP)
	# Zorluk arttıkça diskin nereye gideceğini daha ileriden tahmin eder.
	var look: float = [0.0, 0.08, 0.16, 0.24][difficulty]
	var pred := puck + puck_v * look
	if in_own_half:
		var coming := puck_v.y * dir_to_own > 0.0
		if coming and puck_v.length() > 900.0 and difficulty < 3:
			# Hızlı gelen diski kalenin önünde karşıla.
			return Vector2(lerpf(W / 2.0, pred.x, 0.7), home.y)
		# Diskin arkasına geçip rakip kaleye doğru vur.
		# Her seferinde kalenin farklı bir noktasına nişan alır.
		var aim_x := W / 2.0 + sin(Time.get_ticks_msec() * 0.0013 + i * 2.0) * GOAL_W * 0.4
		var attack_dir := (Vector2(aim_x, opp_goal.y) - pred).normalized()
		var behind := pred - attack_dir * (PUCK_R + MALLET_R - 6.0)
		var m: Vector2 = mallets[i]
		if clamp_mallet(i, behind).distance_to(behind) > 8.0:
			# Disk duvara/köşeye dayalı, arkasına geçilemiyor: yandan,
			# masanın ortasına doğru vur ki duvardan kurtulsun.
			var to_center := signf(W / 2.0 - pred.x)
			if to_center == 0.0:
				to_center = 1.0
			var side := pred - Vector2(to_center, 0.0) * (PUCK_R + MALLET_R + 4.0)
			if clamp_mallet(i, side).distance_to(side) > 8.0:
				# Köşede: alttan/üstten çapraz vur.
				side = pred - Vector2(-to_center * 0.6, dir_to_own).normalized() * (PUCK_R + MALLET_R + 4.0)
			if m.distance_to(side) < 14.0 or (pred - m).length() < PUCK_R + MALLET_R + 6.0:
				return pred + (pred - side).normalized() * 50.0
			return side
		if (m.y - pred.y) * dir_to_own < 0.0:
			# Tokmak diskin önündeyse önce yandan dolaş.
			return Vector2(pred.x + (80.0 if m.x < pred.x else -80.0), pred.y + dir_to_own * 90.0)
		if (pred - m).length() < PUCK_R + MALLET_R + 20.0:
			return pred + attack_dir * 40.0
		return behind
	# Disk rakip yarıdaysa kaleyi savun.
	var x := lerpf(W / 2.0, pred.x, [0.35, 0.45, 0.55, 0.65][difficulty])
	return Vector2(x, home.y)


# ---------------------------------------------------------------- çizim

func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(-2000, -2000, W + 4000, H + 4000), Color("0a1020"))
	draw_texture(table_tex, Vector2.ZERO)

	# disk
	draw_circle(puck + Vector2(2, 3), PUCK_R, Color(0, 0, 0, 0.12), true, -1.0, true)
	draw_circle(puck, PUCK_R, Color("1a1a1a"), true, -1.0, true)
	draw_arc(puck, PUCK_R - 7, 0, TAU, 48, Color("3a3a3a"), 3.0, true)
	draw_arc(puck, PUCK_R - 1.5, PI * 1.05, PI * 1.6, 16, Color(1, 1, 1, 0.35), 2.0, true)

	# tokmaklar
	var cols := [Color("e03131"), Color("1f6feb")]
	for i in range(2):
		var m: Vector2 = mallets[i]
		draw_circle(m + Vector2(2, 3), MALLET_R, Color(0, 0, 0, 0.12), true, -1.0, true)
		draw_circle(m, MALLET_R, cols[i], true, -1.0, true)
		draw_texture_rect(shade_tex, Rect2(m - Vector2(MALLET_R, MALLET_R), Vector2(MALLET_R, MALLET_R) * 2.0), false, Color(1, 1, 1, 0.45))
		draw_arc(m, MALLET_R - 1.0, 0, TAU, 64, cols[i].lightened(0.35), 2.0, true)
		draw_circle(m, MALLET_R * 0.5, cols[i].darkened(0.25), true, -1.0, true)
		draw_circle(m, MALLET_R * 0.38, cols[i].lightened(0.1), true, -1.0, true)

	# skorlar: alttaki oyuncu düz, üstteki ters okur
	draw_score(0, Vector2(120, MID + 70), 0.0)
	draw_score(1, Vector2(120, MID - 70), PI)

	# duraklat düğmesi
	draw_rect(pause_rect, Color(0, 0, 0, 0.08))
	draw_rect(pause_rect, Color(0, 0, 0, 0.35), false, 2.0)
	var c := pause_rect.get_center()
	draw_rect(Rect2(c.x - 13, c.y - 18, 9, 36), Color("1d3a5f"))
	draw_rect(Rect2(c.x + 4, c.y - 18, 9, 36), Color("1d3a5f"))

	if state == State.GOAL:
		var who := player_name(last_scorer)
		banner("GOL!", "%s  %d - %d" % [who, score[0], score[1]])
	if state == State.OVER:
		overlay("%s kazandı!" % player_name(winner), "%d - %d" % [score[0], score[1]], ["Rövanş", "Menü"])
	elif paused:
		overlay("Duraklatıldı", "", pause_items)


func draw_score(i: int, at: Vector2, rot: float) -> void:
	draw_set_transform(at, rot, Vector2.ONE)
	draw_string(font, Vector2(-60, 22), str(score[i]), HORIZONTAL_ALIGNMENT_CENTER, 120, 64, Color(0, 0, 0, 0.35))
	draw_string(font, Vector2(-80, 50), player_name(i), HORIZONTAL_ALIGNMENT_CENTER, 160, 18, Color(0, 0, 0, 0.45))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func banner(title: String, sub: String) -> void:
	draw_rect(Rect2(0, MID - 90, W, 180), Color(0, 0, 0, 0.55))
	draw_string(font, Vector2(0, MID - 10), title, HORIZONTAL_ALIGNMENT_CENTER, W, 64, Color("f5c518"))
	draw_string(font, Vector2(0, MID + 50), sub, HORIZONTAL_ALIGNMENT_CENTER, W, 28, Color.WHITE)


func overlay(title: String, sub: String, items: Array) -> void:
	draw_rect(Rect2(-2000, -2000, W + 4000, H + 4000), Color(0, 0, 0, 0.7))
	draw_string(font, Vector2(0, 430), title, HORIZONTAL_ALIGNMENT_CENTER, W, 48, Color("f5c518"))
	if sub != "":
		draw_string(font, Vector2(0, 490), sub, HORIZONTAL_ALIGNMENT_CENTER, W, 30, Color.WHITE)
	for i in range(items.size()):
		var r := menu_rect(i)
		draw_rect(r, Color("1f6feb"))
		draw_rect(r, Color.WHITE, false, 3.0)
		draw_string(font, Vector2(r.position.x, r.position.y + 60), items[i], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 32, Color.WHITE)
