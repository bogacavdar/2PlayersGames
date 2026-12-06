extends Node2D
# Bilardo Düellosu — iki kişilik, aynı telefonda sırayla oynanan 8 top bilardo.
# Tüm fizik ve çizim bu dosyada; snooker gibi yeni modlar için kurallar
# end_shot() içinde, masa ölçüleri sabitlerde toplanmıştır.

class Ball:
	var num: int
	var pos: Vector2
	var vel: Vector2 = Vector2.ZERO
	var active: bool = true

	func _init(n: int, p: Vector2) -> void:
		num = n
		pos = p

const W := 720.0
const H := 1280.0
const R := 14.0
const X0 := 135.0
const X1 := 585.0
const Y0 := 190.0
const Y1 := 1090.0
const RAIL := 30.0
const POCKET_R := 25.0
const MOUTH := 34.0
const SIDE_MOUTH := 24.0
const FRICTION := 200.0
const DAMPING := 0.25
const CUSHION := 0.78
const BALL_REST := 0.96
const MAX_SPEED := 2300.0
const SUBSTEPS := 8
const MIDX := (X0 + X1) / 2.0
const MIDY := (Y0 + Y1) / 2.0
const HEAD_Y := Y1 - 225.0
const FOOT_Y := Y0 + 225.0

enum State { AIM, MOVING, OVER }

var colors: Array = [
	Color("f7f5ee"), Color("ffcc00"), Color("1e5bff"), Color("ef2b2b"),
	Color("8e3ad6"), Color("ff7a00"), Color("14b04a"), Color("8a2a14"), Color("111111"),
]
# Alt kontrol paneli: vuruş noktası (falso), istaka eğimi, görünüm düğmesi
# Ekran düzeni: üstte ince oyuncu çubuğu, altta kontrol paneli, arada masa
# ekrana sığacak en büyük boyutta (uzun telefonlarda daha büyük).
var layout_h := 1280.0
var hud_h := 104.0
var panel_y := 1128.0
var base_xf := Transform2D.IDENTITY
var spin_center := Vector2(84, 1196)
var power_rect := Rect2(140, 1120, 380, 50)
var fine_l_rect := Rect2(540, 1200, 82, 60)
var fine_r_rect := Rect2(628, 1200, 82, 60)
var spin_r := 46.0
var elev_rect := Rect2(176, 1196, 300, 20)
var view_rect := Rect2(520, 1150, 182, 104)
var spin := Vector2.ZERO        # x: sağ/sol falso, y: ekranda aşağı = alttan vuruş
var elev := 0.0                 # istaka eğimi, derece (0 = düz, 85 = dikey pike)
var view_aim := false           # true: kamera vuruş hizasına döner
var view_t := 0.0
var xf := Transform2D.IDENTITY
var pull_d0 := 0.0
var last_x := 0.0
var last_p := Vector2.ZERO
var press_p := Vector2.ZERO
var aim_moved := false
const AIM_FINE := 0.0008           # parmak pikseli başına radyan (≈0,05°)
const FINE_STEP := 0.00087         # ◀ ▶ bir dokunuş = 0,05°
var fine_hold := 0.0
var shot_dir := Vector2.UP
var follow_pending := 0.0
var side_pending := 0.0
var masse_acc := 0.0
var restart_rect := Rect2(150, 690, 420, 90)
var over_menu_rect := Rect2(150, 800, 420, 90)
var pause_rect := Rect2(648, 8, 64, 64)
var pause_items := ["Devam Et", "Yeni Oyun", "Ana Menü"]
var paused := false
var font: Font
var cpu: Array = [false, false]   # bilgisayar oyuncu mu?
var difficulty := 1
var cpu_timer := 0.0

var balls: Array = []
var cue: Ball
var pockets: Array = []
var state: int = State.AIM
var current := 0
var groups: Array = [0, 0]  # 0 = açık masa, 1 = düz (1-7), 2 = parçalı (9-15)
var is_break := true
var ball_in_hand := true
var aim_dir := Vector2.UP
var power := 0.0
var dragging := ""
var message := ""
var winner := -1

var first_hit := -1
var pocketed: Array = []
var shot_on_eight := false


var table_tex: Texture2D = preload("res://assets/bilardo_masa.png")
var shade_tex: Texture2D = preload("res://assets/top_golge.png")


func _ready() -> void:
	font = ThemeDB.fallback_font
	center_on_screen()
	get_viewport().size_changed.connect(center_on_screen)
	pockets = [
		Vector2(X0 - 6, Y0 - 6), Vector2(X1 + 6, Y0 - 6),
		Vector2(X0 - 12, MIDY), Vector2(X1 + 12, MIDY),
		Vector2(X0 - 6, Y1 + 6), Vector2(X1 + 6, Y1 + 6),
	]
	cpu = [false, Global.vs_cpu]
	difficulty = Global.difficulty
	var resumed := false
	if Global.continue_game:
		resumed = load_game()
	Global.continue_game = false
	if not resumed:
		new_game()


func new_game() -> void:
	balls.clear()
	cue = Ball.new(0, Vector2(MIDX, HEAD_Y + 110))
	balls.append(cue)

	var spots: Array = []
	var dy := R * 2.0 * 0.866 + 0.6
	for row in range(5):
		for i in range(row + 1):
			var x := MIDX + (i - row / 2.0) * (R * 2.0 + 0.6)
			var y := FOOT_Y - row * dy
			spots.append(Vector2(x, y))

	var solids: Array = [1, 2, 3, 4, 5, 6, 7]
	var stripes: Array = [9, 10, 11, 12, 13, 14, 15]
	solids.shuffle()
	stripes.shuffle()
	var nums: Array = []
	nums.resize(15)
	nums[4] = 8
	if randf() < 0.5:
		nums[10] = solids.pop_back()
		nums[14] = stripes.pop_back()
	else:
		nums[10] = stripes.pop_back()
		nums[14] = solids.pop_back()
	var rest: Array = solids + stripes
	rest.shuffle()
	for i in range(15):
		if nums[i] == null:
			nums[i] = rest.pop_back()
		balls.append(Ball.new(nums[i], spots[i]))

	state = State.AIM
	current = 0
	groups = [0, 0]
	is_break = true
	ball_in_hand = true
	aim_dir = Vector2.UP
	power = 0.0
	dragging = ""
	winner = -1
	paused = false
	message = "Açılış: %s" % pname(current)
	cpu_timer = 1.2
	save_game()


# ---------------------------------------------------------------- kayıt
# Kayıt yalnızca toplar durmuşken alınır (her vuruş sonunda, beyaz top
# yerleştirilince ve uygulama arka plana atılınca). Vuruş sırasında
# uygulama kapanırsa oyun o vuruştan hemen önceki hâline döner.

func save_game() -> void:
	if state == State.OVER:
		Global.delete_save(Global.BILLIARDS_SAVE)
		return
	if state != State.AIM:
		return
	var bl: Array = []
	for b in balls:
		var bb: Ball = b
		bl.append({"n": bb.num, "x": bb.pos.x, "y": bb.pos.y, "a": bb.active})
	Global.write_save(Global.BILLIARDS_SAVE, {
		"v": 1,
		"current": current,
		"groups": groups,
		"is_break": is_break,
		"ball_in_hand": ball_in_hand,
		"aim": [aim_dir.x, aim_dir.y],
		"message": message,
		"cpu": cpu,
		"difficulty": difficulty,
		"balls": bl,
	})


func load_game() -> bool:
	var d: Dictionary = Global.read_save(Global.BILLIARDS_SAVE)
	if d.is_empty() or int(d.get("v", 0)) != 1:
		return false
	var bl = d.get("balls")
	if typeof(bl) != TYPE_ARRAY or bl.size() != 16:
		return false
	var loaded: Array = []
	var new_cue: Ball = null
	for e in bl:
		if typeof(e) != TYPE_DICTIONARY:
			return false
		var b := Ball.new(int(e.get("n", -1)), Vector2(float(e.get("x", 0)), float(e.get("y", 0))))
		b.active = bool(e.get("a", true))
		if b.num < 0 or b.num > 15:
			return false
		if b.num == 0:
			new_cue = b
		loaded.append(b)
	if new_cue == null:
		return false
	balls = loaded
	cue = new_cue
	cue.active = true
	var g = d.get("groups", [0, 0])
	groups = [int(g[0]), int(g[1])]
	current = clampi(int(d.get("current", 0)), 0, 1)
	is_break = bool(d.get("is_break", false))
	ball_in_hand = bool(d.get("ball_in_hand", false))
	var a = d.get("aim", [0, -1])
	aim_dir = Vector2(float(a[0]), float(a[1])).normalized()
	if aim_dir == Vector2.ZERO:
		aim_dir = Vector2.UP
	state = State.AIM
	power = 0.0
	dragging = ""
	winner = -1
	paused = false
	var c = d.get("cpu", [false, false])
	cpu = [bool(c[0]), bool(c[1])]
	difficulty = clampi(int(d.get("difficulty", 1)), 0, 3)
	cpu_timer = 1.2
	message = "Kaldığın yerden devam. Sıra: %s" % pname(current)
	return true


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if state == State.OVER:
			go_menu()
		else:
			paused = not paused
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		save_game()


func pause_item_rect(i: int) -> Rect2:
	return Rect2(150, 520 + i * 120, 420, 96)


# Telefonun en-boy oranı farklıysa oyun alanı ekranın ortasında durur.
func center_on_screen() -> void:
	var vs := get_viewport_rect().size
	position = Vector2(floorf((vs.x - W) / 2.0), 0.0)
	layout_h = maxf(vs.y, 900.0)
	panel_y = layout_h - 196.0
	spin_center = Vector2(72, panel_y + 82)
	power_rect = Rect2(140, panel_y + 40, 380, 50)
	elev_rect = Rect2(140, panel_y + 136, 380, 16)
	view_rect = Rect2(540, panel_y + 18, 170, 52)
	fine_l_rect = Rect2(540, panel_y + 82, 82, 60)
	fine_r_rect = Rect2(628, panel_y + 82, 82, 60)
	# masa (kenarlarıyla) taban çizimde x 99..621, y 154..1126
	var top := hud_h + 4.0
	var bottom := panel_y - 6.0
	var sc := minf((W - 8.0) / 522.0, (bottom - top) / 972.0)
	var center := Vector2(W / 2.0, (top + bottom) / 2.0)
	base_xf = Transform2D.IDENTITY.translated(-Vector2(360, 640)).scaled(Vector2(sc, sc)).translated(center)


func pname(i: int) -> String:
	if cpu[i]:
		return "Bilgisayar"
	return "%d. Oyuncu" % (i + 1)


func group_of(n: int) -> int:
	if n >= 1 and n <= 7:
		return 1
	if n >= 9 and n <= 15:
		return 2
	return 0


func remaining(g: int) -> int:
	var c := 0
	for b in balls:
		var bb: Ball = b
		if bb.active and group_of(bb.num) == g:
			c += 1
	return c


func find_ball(n: int) -> Ball:
	for b in balls:
		var bb: Ball = b
		if bb.num == n:
			return bb
	return null


# ---------------------------------------------------------------- fizik

func _process(delta: float) -> void:
	if dragging == "fine_l" or dragging == "fine_r":
		fine_hold += delta
		if fine_hold > 0.35:
			# basılı tutunca yavaşça, sonra biraz hızlanarak döner
			var rate := 0.6 if fine_hold < 1.5 else 2.5   # derece/saniye
			aim_dir = aim_dir.rotated(deg_to_rad(rate) * delta * (-1.0 if dragging == "fine_l" else 1.0))
	var target := 1.0 if (view_aim and state == State.AIM and not paused) else 0.0
	view_t = move_toward(view_t, target, delta * 3.0)
	var e_t := smoothstep(0.0, 1.0, view_t)
	var sc := base_xf.get_scale().x
	var aim_xf := Transform2D.IDENTITY.translated(-cue.pos).rotated(-PI / 2.0 - aim_dir.angle()).scaled(Vector2(sc, sc) * 1.25).translated(Vector2(W / 2.0, panel_y - 240.0))
	xf = base_xf if e_t <= 0.0 else base_xf.interpolate_with(aim_xf, e_t)
	queue_redraw()


func _physics_process(delta: float) -> void:
	if paused:
		return
	if state == State.AIM and cpu[current]:
		cpu_timer -= delta
		if cpu_timer <= 0.0:
			cpu_play()
		return
	if state != State.MOVING:
		return
	var dt := delta / SUBSTEPS
	for s in range(SUBSTEPS):
		step(dt)
	for b in balls:
		var bb: Ball = b
		if bb.active and bb.vel != Vector2.ZERO:
			return
	end_shot()


func step(dt: float) -> void:
	for b in balls:
		var bb: Ball = b
		if not bb.active:
			continue
		var sp := bb.vel.length()
		if sp > 0.0:
			var ns := maxf(0.0, sp - FRICTION * dt - sp * DAMPING * dt)
			if ns < 5.0:
				bb.vel = Vector2.ZERO
			else:
				bb.vel = bb.vel * (ns / sp)
		# Masse: eğik istaka + yan falso beyaz topa kavis çizdirir.
		if bb == cue and masse_acc != 0.0 and bb.vel != Vector2.ZERO:
			var vd := bb.vel.normalized()
			bb.vel += Vector2(-vd.y, vd.x) * masse_acc * dt
			masse_acc -= masse_acc * 1.4 * dt
		bb.pos += bb.vel * dt
		if walls(bb) and bb == cue and side_pending != 0.0:
			# Yan falso banttan dönüş açısını değiştirir; her bantta yarıya iner.
			bb.vel = bb.vel.rotated(side_pending * 0.35)
			side_pending *= 0.5
		check_pocket(bb)

	var n := balls.size()
	for i in range(n):
		var a: Ball = balls[i]
		if not a.active:
			continue
		for j in range(i + 1, n):
			var c: Ball = balls[j]
			if not c.active:
				continue
			var d := c.pos - a.pos
			var dist := d.length()
			if dist < 2.0 * R and dist > 0.0001:
				var nrm := d / dist
				var overlap := 2.0 * R - dist
				a.pos -= nrm * overlap * 0.5
				c.pos += nrm * overlap * 0.5
				var rel := (a.vel - c.vel).dot(nrm)
				if rel > 0.0:
					var imp := nrm * rel * (1.0 + BALL_REST) * 0.5
					a.vel -= imp
					c.vel += imp
					if a == cue or c == cue:
						masse_acc *= 0.3
						# Üstten vuruş topu peşinden götürür, alttan vuruş geri çeker.
						if follow_pending != 0.0:
							cue.vel += shot_dir * follow_pending * rel * 0.75
							follow_pending = 0.0
				if first_hit == -1:
					if a.num == 0:
						first_hit = c.num
					elif c.num == 0:
						first_hit = a.num


func walls(b: Ball) -> bool:
	var p := b.pos
	var in_corner := (p.x < X0 + MOUTH or p.x > X1 - MOUTH) and (p.y < Y0 + MOUTH or p.y > Y1 - MOUTH)
	if in_corner:
		return false
	var hit := false
	var in_side := absf(p.y - MIDY) < SIDE_MOUTH
	if not in_side:
		if p.x < X0 + R:
			b.pos.x = X0 + R
			b.vel.x = absf(b.vel.x) * CUSHION
			hit = true
		elif p.x > X1 - R:
			b.pos.x = X1 - R
			b.vel.x = -absf(b.vel.x) * CUSHION
			hit = true
	if p.y < Y0 + R:
		b.pos.y = Y0 + R
		b.vel.y = absf(b.vel.y) * CUSHION
		hit = true
	elif p.y > Y1 - R:
		b.pos.y = Y1 - R
		b.vel.y = -absf(b.vel.y) * CUSHION
		hit = true
	return hit


func check_pocket(b: Ball) -> void:
	if not b.active:
		return
	var p := b.pos
	var out := p.x < X0 - R or p.x > X1 + R or p.y < Y0 - R or p.y > Y1 + R
	var hit := out
	if not hit:
		for pk in pockets:
			if p.distance_to(pk) < POCKET_R:
				hit = true
				break
	if hit:
		b.active = false
		b.vel = Vector2.ZERO
		pocketed.append(b.num)


func overlaps(p: Vector2, ignore: Ball) -> bool:
	for b in balls:
		var bb: Ball = b
		if bb == ignore or not bb.active:
			continue
		if bb.pos.distance_to(p) < 2.0 * R + 1.0:
			return true
	return false


func find_free(p: Vector2, ignore: Ball) -> Vector2:
	var q := p
	for k in range(60):
		var off := (k / 2 + 1) * (2.0 * R + 2.0)
		if not overlaps(q, ignore):
			return q
		q = p + Vector2(0, -off if k % 2 == 0 else off)
		q.y = clampf(q.y, Y0 + R, Y1 - R)
	return q


# ---------------------------------------------------------------- kurallar

func legal_target(n: int) -> bool:
	if is_break:
		return n != 0
	var g: int = groups[current]
	if g == 0:
		return n != 8
	if remaining(g) == 0:
		return n == 8
	return group_of(n) == g


func shoot() -> void:
	# Eğik istaka topu biraz daha yavaş gönderir ama falsoyu güçlendirir.
	var en := elev / 85.0
	var speed := MAX_SPEED * power * (1.0 - en * 0.35)
	cue.vel = aim_dir * speed
	shot_dir = aim_dir
	follow_pending = -spin.y * (0.8 + en * 0.7)
	side_pending = spin.x
	masse_acc = spin.x * pow(en, 1.5) * speed * 1.4 if en > 0.25 else 0.0
	first_hit = -1
	pocketed.clear()
	var g: int = groups[current]
	shot_on_eight = g != 0 and remaining(g) == 0
	state = State.MOVING
	ball_in_hand = false
	power = 0.0
	message = ""


func end_shot() -> void:
	state = State.AIM
	var g: int = groups[current]
	var foul := false
	var reason := ""
	var scratched := pocketed.has(0)
	var eight_in := pocketed.has(8)

	if scratched:
		foul = true
		reason = "Beyaz top deliğe girdi"
	elif first_hit == -1:
		foul = true
		reason = "Hiçbir topa vurulmadı"
	elif not is_break:
		if g == 0:
			if first_hit == 8:
				foul = true
				reason = "Önce 8 numaraya vuruldu"
		elif shot_on_eight:
			if first_hit != 8:
				foul = true
				reason = "Önce 8 numaraya vurmalıydın"
		elif group_of(first_hit) != g:
			foul = true
			reason = "Önce kendi grubuna vurmalıydın"

	if eight_in:
		if is_break:
			var e := find_ball(8)
			e.active = true
			e.vel = Vector2.ZERO
			e.pos = find_free(Vector2(MIDX, FOOT_Y), e)
		else:
			if shot_on_eight and not foul:
				game_over(current, "8 numarayı soktu, oyunu kazandı!")
			else:
				game_over(1 - current, "Rakip 8 numarayı kurala aykırı soktu.")
			return

	var first_obj := -1
	for nb in pocketed:
		if nb == 0 or nb == 8:
			continue
		if first_obj == -1:
			first_obj = nb

	if g == 0 and not is_break and not foul and first_obj != -1:
		groups[current] = group_of(first_obj)
		groups[1 - current] = 3 - group_of(first_obj)
		g = groups[current]

	var mine := 0
	for nb in pocketed:
		if nb == 0 or nb == 8:
			continue
		if g == 0 or group_of(nb) == g:
			mine += 1

	is_break = false
	spin = Vector2.ZERO
	elev = 0.0
	masse_acc = 0.0
	follow_pending = 0.0
	side_pending = 0.0

	if scratched:
		cue.active = true
		cue.vel = Vector2.ZERO
		cue.pos = find_free(Vector2(MIDX, HEAD_Y + 110), cue)

	if foul:
		current = 1 - current
		ball_in_hand = true
		message = "Faul: %s. Top %s elinde." % [reason, pname(current)]
	elif mine > 0:
		message = "Güzel! %s devam ediyor." % pname(current)
	else:
		current = 1 - current
		message = "Sıra: %s" % pname(current)
	cpu_timer = 1.1
	save_game()


func game_over(w: int, reason: String) -> void:
	state = State.OVER
	winner = w
	message = reason
	save_game()


func go_menu() -> void:
	Global.menu_game = "billiards"
	Global.go("res://mode_menu.tscn")


# ---------------------------------------------------------------- bilgisayar
# Her yasal top ve her cep için "hayalet top" nişanı hesaplanır: beyaz topun
# yolu ve hedef topun cebe giden yolu boş mu, kesme açısı ne kadar dar?
# En iyi vuruş seçilir; zorluk düştükçe nişana daha çok hata eklenir.

const CPU_AIM_ERR := [0.040, 0.022, 0.011, 0.004]   # radyan
const CPU_PICK := [4, 3, 2, 1]                        # en iyi kaç vuruş arasından seçer


func path_clear(a: Vector2, b: Vector2, skip: Array, clearance: float) -> bool:
	for o in balls:
		var ob: Ball = o
		if not ob.active or skip.has(ob):
			continue
		var cp := Geometry2D.get_closest_point_to_segment(ob.pos, a, b)
		if cp.distance_to(ob.pos) < clearance:
			return false
	return true


func shot_options(from: Vector2) -> Array:
	var opts: Array = []
	var center := Vector2(MIDX, MIDY)
	for o in balls:
		var b: Ball = o
		if not b.active or b == cue or not legal_target(b.num):
			continue
		for pk in pockets:
			var pp: Vector2 = pk
			var tp: Vector2 = pp + (center - pp).normalized() * 10.0
			var obj_dir := (tp - b.pos).normalized()
			var ghost := b.pos - obj_dir * 2.0 * R
			if ghost.x < X0 + R or ghost.x > X1 - R or ghost.y < Y0 + R or ghost.y > Y1 - R:
				continue
			var cue_vec := ghost - from
			var dc := cue_vec.length()
			if dc < 1.0:
				continue
			var cut := absf(cue_vec.normalized().angle_to(obj_dir))
			if cut > deg_to_rad(72.0):
				continue
			if not path_clear(from, ghost, [cue, b], 2.0 * R + 1.0):
				continue
			if not path_clear(b.pos, tp, [cue, b], 2.0 * R - 1.0):
				continue
			var dobj := b.pos.distance_to(tp)
			var score := pow(cos(cut), 2.0) * 1000.0 / (dc + dobj * 1.6 + 120.0)
			if b.num != 8:
				var eight := find_ball(8)
				if eight != null and eight.active and eight.pos.distance_to(b.pos) < 5.0 * R:
					score *= 0.3
			var pw := clampf((dc + dobj / maxf(cos(cut), 0.35)) / 1600.0 + 0.16, 0.22, 0.8)
			opts.append({"dir": cue_vec.normalized(), "power": pw, "score": score})
	opts.sort_custom(func(x, y): return x["score"] > y["score"])
	return opts


func cpu_place_cue() -> void:
	var best_pos := cue.pos
	var best := -1.0
	for k in range(80):
		var miny := HEAD_Y + R if is_break else Y0 + R
		var p := Vector2(randf_range(X0 + R, X1 - R), randf_range(miny, Y1 - R))
		if overlaps(p, cue):
			continue
		var opts := shot_options(p)
		var sc: float = opts[0]["score"] if opts.size() > 0 else 0.0
		if sc > best:
			best = sc
			best_pos = p
	cue.pos = best_pos


func cpu_play() -> void:
	spin = Vector2.ZERO
	elev = 0.0
	if ball_in_hand and not is_break:
		cpu_place_cue()
	if is_break:
		aim_dir = (Vector2(MIDX + randf_range(-5.0, 5.0), FOOT_Y) - cue.pos).normalized()
		power = 1.0
		shoot()
		return
	var opts := shot_options(cue.pos)
	if opts.size() > 0:
		var pick: Dictionary = opts[randi() % mini(CPU_PICK[difficulty], opts.size())]
		aim_dir = (pick["dir"] as Vector2).rotated(randfn(0.0, CPU_AIM_ERR[difficulty]))
		power = pick["power"]
		# zor seviyede topu bıraktığı yere göre hafif alttan/üstten vurur
		if difficulty >= 2:
			spin = Vector2(0, randf_range(-0.3, 0.3))
	else:
		# Sokacak vuruş yoksa en yakın yasal topa düzgünce dokun (faul yapma).
		var target: Ball = null
		for o in balls:
			var b: Ball = o
			if b.active and b != cue and legal_target(b.num) and path_clear(cue.pos, b.pos, [cue, b], 2.0 * R - 2.0):
				if target == null or cue.pos.distance_to(b.pos) < cue.pos.distance_to(target.pos):
					target = b
		if target == null:
			for o in balls:
				var b2: Ball = o
				if b2.active and b2 != cue and legal_target(b2.num):
					target = b2
					break
		if target == null:
			aim_dir = Vector2.UP
		else:
			aim_dir = (target.pos - cue.pos).normalized().rotated(randfn(0.0, CPU_AIM_ERR[difficulty]))
		power = 0.5
	shoot()


# ---------------------------------------------------------------- dokunma

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := make_input_local(event) as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			press(mb.position)
		else:
			release()
	elif event is InputEventMouseMotion and dragging != "":
		var mm := make_input_local(event) as InputEventMouseMotion
		drag(mm.position)


func press(p: Vector2) -> void:
	if paused:
		for i in range(pause_items.size()):
			if pause_item_rect(i).has_point(p):
				if i == 0:
					paused = false
				elif i == 1:
					new_game()
				else:
					save_game()
					go_menu()
		return
	if state == State.OVER:
		if restart_rect.has_point(p):
			new_game()
		elif over_menu_rect.has_point(p):
			go_menu()
		return
	if pause_rect.has_point(p):
		paused = true
		dragging = ""
		return
	if view_rect.has_point(p):
		view_aim = not view_aim
		return
	if state != State.AIM or cpu[current]:
		return
	if fine_l_rect.has_point(p) or fine_r_rect.has_point(p):
		dragging = "fine_l" if fine_l_rect.has_point(p) else "fine_r"
		aim_dir = aim_dir.rotated(FINE_STEP * (-1.0 if dragging == "fine_l" else 1.0))
		fine_hold = 0.0
		return
	if power_rect.grow(16).has_point(p):
		dragging = "power"
		drag(p)
		return
	if p.distance_to(spin_center) < spin_r + 18.0:
		dragging = "spin"
		drag(p)
		return
	if elev_rect.grow(22).has_point(p):
		dragging = "elev"
		drag(p)
		return
	if p.y > panel_y or p.y < hud_h:
		return
	var w := xf.affine_inverse() * p
	var v := w - cue.pos
	var behind := -v.dot(aim_dir)
	var lateral := absf(v.cross(aim_dir))
	if ball_in_hand and v.length() < R * 2.8:
		dragging = "cue"
	elif behind > R and behind < 460.0 and lateral < 46.0:
		# İstakayı arka tarafından tutup çevirmek: istaka parmağı izler,
		# nişan istakanın baktığı yöndür; parmak çizgiyi kapatmaz.
		dragging = "steer"
	else:
		# Nişan: parmak kaydıkça nişan yavaşça döner (parmak çizgiyi kapatmaz).
		# Kaydırmadan tek dokunuş, nişanı kabaca o noktaya çevirir.
		dragging = "aim"
		last_p = p
		press_p = p
		aim_moved = false


func drag(p: Vector2) -> void:
	var w := xf.affine_inverse() * p
	if dragging == "power":
		power = clampf((p.x - power_rect.position.x) / power_rect.size.x, 0.0, 1.0)
	elif dragging == "steer":
		var d := cue.pos - w
		if d.length() > R * 2.5:
			aim_dir = d.normalized()
	elif dragging == "spin":
		var o := (p - spin_center) / (spin_r * 0.8)
		spin = o.limit_length(1.0)
		if spin.length() < 0.12:
			spin = Vector2.ZERO
	elif dragging == "elev":
		elev = clampf((p.x - elev_rect.position.x) / elev_rect.size.x, 0.0, 1.0) * 85.0
	elif dragging == "aim":
		if p.distance_to(press_p) > 10.0:
			aim_moved = true
		if aim_moved:
			var delta := p - last_p
			if view_t >= 0.5:
				# Vuruş hizası görünümünde nişan hep yukarı bakar: sağa-sola kaydır.
				aim_dir = aim_dir.rotated(delta.x * AIM_FINE)
			else:
				# Tepeden görünümde nişana dik yönde kaydırmak nişanı döndürür.
				var perp := Vector2(-aim_dir.y, aim_dir.x)
				aim_dir = aim_dir.rotated(delta.dot(perp) * AIM_FINE)
		last_p = p
	elif dragging == "cue":
		var miny := HEAD_Y + R if is_break else Y0 + R
		var q := Vector2(clampf(w.x, X0 + R, X1 - R), clampf(w.y, miny, Y1 - R))
		if not overlaps(q, cue):
			cue.pos = q


func release() -> void:
	if dragging == "power":
		if power > 0.04:
			shoot()
		else:
			power = 0.0
	elif dragging == "cue":
		save_game()
	elif dragging == "aim" and not aim_moved and view_t < 0.5:
		var d := xf.affine_inverse() * press_p - cue.pos
		if d.length() > 6.0:
			aim_dir = d.normalized()
	dragging = ""


# ---------------------------------------------------------------- çizim

func _draw() -> void:
	draw_rect(Rect2(-2000, -2000, W + 4000, H + 4000), Color("0e1a14"))
	draw_set_transform_matrix(xf)
	draw_table()
	if state == State.AIM and dragging != "cue":
		draw_aim()
	for b in balls:
		var bb: Ball = b
		if bb.active:
			draw_ball(bb.pos, bb.num, R)
	if state == State.AIM:
		if ball_in_hand:
			draw_arc(cue.pos, R + 6, 0, TAU, 32, Color(1, 1, 1, 0.5), 2.0)
		if dragging != "cue":
			draw_cue_stick()
	draw_set_transform_matrix(Transform2D.IDENTITY)
	draw_hud()
	draw_controls()
	if state == State.OVER:
		draw_over()
	elif paused:
		draw_pause()


func draw_pause() -> void:
	draw_rect(Rect2(-2000, -2000, W + 4000, 6000), Color(0, 0, 0, 0.7))
	draw_string(font, Vector2(0, 450), "Duraklatıldı", HORIZONTAL_ALIGNMENT_CENTER, W, 48, Color("f5c518"))
	for i in range(pause_items.size()):
		var r := pause_item_rect(i)
		draw_rect(r, Color("1d7a46"))
		draw_rect(r, Color.WHITE, false, 3.0)
		draw_string(font, Vector2(r.position.x, r.position.y + 60), pause_items[i], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 32, Color.WHITE)
	draw_string(font, Vector2(0, 930), "Oyun her vuruştan sonra otomatik kaydedilir.", HORIZONTAL_ALIGNMENT_CENTER, W, 18, Color(1, 1, 1, 0.6))


func draw_table() -> void:
	draw_texture(table_tex, Vector2.ZERO)
	if is_break:
		draw_line(Vector2(X0, HEAD_Y), Vector2(X1, HEAD_Y), Color(1, 1, 1, 0.22), 2.0)


func draw_ball(p: Vector2, n: int, r: float) -> void:
	draw_circle(p + Vector2(r * 0.12, r * 0.16), r, Color(0, 0, 0, 0.28), true, -1.0, true)
	if n <= 8:
		draw_circle(p, r, colors[n], true, -1.0, true)
	else:
		draw_circle(p, r, colors[0], true, -1.0, true)
		draw_colored_polygon(stripe_poly(p, r), colors[n - 8])
	if n > 0:
		draw_circle(p, r * 0.56, Color.WHITE, true, -1.0, true)
		var fs := int(r * 0.92)
		draw_string(font, Vector2(p.x - r, p.y + fs * 0.36), str(n), HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, fs, Color.BLACK)
	draw_texture_rect(shade_tex, Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(1, 1, 1, 0.6))


func stripe_poly(p: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var a0 := asin(0.55)
	for k in range(9):
		var a := lerpf(-a0, a0, k / 8.0)
		pts.append(p + Vector2(cos(a), sin(a)) * r)
	for k in range(9):
		var a := PI - a0 + (2.0 * a0) * k / 8.0
		pts.append(p + Vector2(cos(a), sin(a)) * r)
	return pts


func draw_aim() -> void:
	var o := cue.pos
	var d := aim_dir
	var best := INF
	var target: Ball = null
	for b in balls:
		var bb: Ball = b
		if bb == cue or not bb.active:
			continue
		var f := o - bb.pos
		var bq := f.dot(d)
		var cq := f.dot(f) - 4.0 * R * R
		var disc := bq * bq - cq
		if disc >= 0.0:
			var t := -bq - sqrt(disc)
			if t > 0.0 and t < best:
				best = t
				target = bb
	var tw := INF
	if d.x > 0.0001:
		tw = minf(tw, (X1 - R - o.x) / d.x)
	elif d.x < -0.0001:
		tw = minf(tw, (X0 + R - o.x) / d.x)
	if d.y > 0.0001:
		tw = minf(tw, (Y1 - R - o.y) / d.y)
	elif d.y < -0.0001:
		tw = minf(tw, (Y0 + R - o.y) / d.y)
	var t_end := minf(best, tw)
	var end := o + d * t_end
	var col := Color(1, 1, 1, 0.9)
	if target != null and t_end == best and not legal_target(target.num):
		col = Color(1, 0.35, 0.35, 0.95)
	var outline := Color(0, 0, 0, 0.45)
	draw_line(o, end, outline, 5.0)
	draw_line(o, end, col, 2.5)
	draw_arc(end, R, 0, TAU, 28, outline, 4.0)
	draw_arc(end, R, 0, TAU, 28, col, 2.0)
	if target != null and t_end == best:
		# hedef top: çarpınca gideceği yol, banda kadar
		var dir := (target.pos - end).normalized()
		var tgt_end := target.pos + dir * ray_to_rail(target.pos, dir)
		draw_line(target.pos, tgt_end, outline, 5.0)
		draw_line(target.pos, tgt_end, Color("ffd43b"), 2.5)
		# beyaz top: çarpmadan sonra teğet yönde gider (kısa gösterilir)
		var tang := d - dir * d.dot(dir)
		if tang.length() > 0.05:
			var td := tang.normalized()
			var cl := minf(ray_to_rail(end, td), 160.0 * tang.length() + 30.0)
			draw_line(end, end + td * cl, Color(1, 1, 1, 0.45), 2.0)


func ray_to_rail(o: Vector2, d: Vector2) -> float:
	var tw := 2000.0
	if d.x > 0.0001:
		tw = minf(tw, (X1 - R - o.x) / d.x)
	elif d.x < -0.0001:
		tw = minf(tw, (X0 + R - o.x) / d.x)
	if d.y > 0.0001:
		tw = minf(tw, (Y1 - R - o.y) / d.y)
	elif d.y < -0.0001:
		tw = minf(tw, (Y0 + R - o.y) / d.y)
	return maxf(tw, 0.0)


func draw_cue_stick() -> void:
	# Konik istaka: mavi tebeşirli uç, beyaz yüksük, akçaağaç gövde, koyu kabza
	var back := cue.pos - aim_dir * (R + 6 + power * 90.0)
	var length := 420.0
	var side := Vector2(-aim_dir.y, aim_dir.x)
	var tip_w := 3.2
	var butt_w := 7.0
	var pts := PackedVector2Array([
		back + side * tip_w, back - aim_dir * length + side * butt_w,
		back - aim_dir * length - side * butt_w, back - side * tip_w])
	draw_colored_polygon(pts, Color("e3c48f"))
	var bpts := PackedVector2Array([
		back - aim_dir * 250.0 + side * 5.6, back - aim_dir * length + side * butt_w,
		back - aim_dir * length - side * butt_w, back - aim_dir * 250.0 - side * 5.6])
	draw_colored_polygon(bpts, Color("3b2412"))
	draw_line(back - aim_dir * 250.0 + side * 5.8, back - aim_dir * 250.0 - side * 5.8, Color("f5c518"), 4.0)
	draw_line(back - aim_dir * 300.0 + side * 6.2, back - aim_dir * 300.0 - side * 6.2, Color("c9a227"), 2.0)
	draw_line(back - aim_dir * 3.0 + side * tip_w, back - aim_dir * 3.0 - side * tip_w, Color("2a6fd6"), 6.0)
	draw_line(back - aim_dir * 9.0 + side * tip_w, back - aim_dir * 9.0 - side * tip_w, Color("f4f1e8"), 6.0)
	# parlama çizgisi
	draw_line(back - aim_dir * 14.0 + side * 1.2, back - aim_dir * 240.0 + side * 2.6, Color(1, 1, 1, 0.25), 1.5)


func draw_hud() -> void:
	draw_rect(Rect2(-2000, -2000, W + 4000, 2000 + hud_h), Color("0b1510"))
	for i in range(2):
		var rect := Rect2(8 + i * 318, 8, 310, 64)
		var active := i == current and state != State.OVER
		draw_rect(rect, Color(1, 1, 1, 0.10 if active else 0.04))
		if active:
			draw_rect(rect, Color("f5c518"), false, 2.0)
		draw_string(font, rect.position + Vector2(10, 22), pname(i), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.WHITE)
		var g: int = groups[i]
		var label := "Açık masa"
		if g == 1:
			label = "Düz (1-7)"
		elif g == 2:
			label = "Parçalı (9-15)"
		draw_string(font, rect.position + Vector2(150, 21), label, HORIZONTAL_ALIGNMENT_RIGHT, 150, 13, Color(1, 1, 1, 0.7))
		if g != 0:
			var left: Array = []
			for b in balls:
				var bb: Ball = b
				if bb.active and group_of(bb.num) == g:
					left.append(bb.num)
			left.sort()
			if left.is_empty():
				draw_ball(rect.position + Vector2(20, 45), 8, 9)
				draw_string(font, rect.position + Vector2(36, 51), "Sıra 8 numarada", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
			else:
				for k in range(left.size()):
					draw_ball(rect.position + Vector2(20 + k * 21, 45), left[k], 9)
	draw_rect(pause_rect, Color(1, 1, 1, 0.06))
	draw_rect(pause_rect, Color(1, 1, 1, 0.35), false, 2.0)
	var c := pause_rect.get_center()
	draw_rect(Rect2(c.x - 11, c.y - 15, 8, 30), Color.WHITE)
	draw_rect(Rect2(c.x + 3, c.y - 15, 8, 30), Color.WHITE)
	draw_string(font, Vector2(0, hud_h - 12), message, HORIZONTAL_ALIGNMENT_CENTER, W, 16, Color("ffd166"))


func draw_controls() -> void:
	# Alt panel (kamera dönünce masanın üstünü örter)
	draw_rect(Rect2(-2000, panel_y, W + 4000, 2000), Color("0b1510"))
	draw_line(Vector2(-2000, panel_y), Vector2(W + 2000, panel_y), Color(1, 1, 1, 0.12), 2.0)

	# Vuruş noktası: beyaz topun neresine vurulacağı
	draw_circle(spin_center, spin_r, Color("f4f1e8"), true, -1.0, true)
	draw_arc(spin_center, spin_r, 0, TAU, 48, Color(0, 0, 0, 0.4), 2.0, true)
	draw_line(spin_center - Vector2(spin_r, 0), spin_center + Vector2(spin_r, 0), Color(0, 0, 0, 0.18), 1.0)
	draw_line(spin_center - Vector2(0, spin_r), spin_center + Vector2(0, spin_r), Color(0, 0, 0, 0.18), 1.0)
	draw_circle(spin_center + spin * spin_r * 0.8, 8, Color("e03131"), true, -1.0, true)
	draw_string(font, Vector2(spin_center.x - 60, panel_y + 146), "Falso", HORIZONTAL_ALIGNMENT_CENTER, 120, 14, Color(1, 1, 1, 0.6))

	# Güç çubuğu: sağa kaydır, bırakınca vurur
	draw_string(font, Vector2(power_rect.position.x, panel_y + 30), "GÜÇ: %d%%" % int(power * 100), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
	draw_string(font, Vector2(power_rect.position.x, panel_y + 30), "sağa kaydır, bırak = vuruş", HORIZONTAL_ALIGNMENT_RIGHT, power_rect.size.x, 14, Color(1, 1, 1, 0.55))
	draw_rect(power_rect, Color(1, 1, 1, 0.1))
	if power > 0.0:
		draw_rect(Rect2(power_rect.position, Vector2(power_rect.size.x * power, power_rect.size.y)), Color("3ddc84").lerp(Color("ff4d4d"), power))
	for k in range(1, 10):
		var tx := power_rect.position.x + power_rect.size.x * k / 10.0
		draw_line(Vector2(tx, power_rect.end.y - 10), Vector2(tx, power_rect.end.y), Color(1, 1, 1, 0.35), 1.0)
	draw_rect(power_rect, Color(1, 1, 1, 0.5), false, 2.0)

	# İstaka eğimi
	draw_string(font, Vector2(elev_rect.position.x, panel_y + 126), "İstaka eğimi: %d°" % int(round(elev)), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.85))
	var tip := "Düz" if elev < 15 else ("Masse" if elev < 70 else "Pike")
	draw_string(font, Vector2(elev_rect.position.x, panel_y + 126), tip, HORIZONTAL_ALIGNMENT_RIGHT, elev_rect.size.x, 14, Color(1, 1, 1, 0.6))
	draw_rect(elev_rect, Color(1, 1, 1, 0.15))
	draw_rect(Rect2(elev_rect.position, Vector2(elev_rect.size.x * elev / 85.0, elev_rect.size.y)), Color("f5c518"))
	var kx := elev_rect.position.x + elev_rect.size.x * elev / 85.0
	draw_circle(Vector2(kx, elev_rect.get_center().y), 12, Color.WHITE, true, -1.0, true)

	# Görünüm düğmesi
	draw_rect(view_rect, Color(1, 1, 1, 0.08))
	draw_rect(view_rect, Color(1, 1, 1, 0.4), false, 2.0)
	draw_string(font, Vector2(view_rect.position.x, view_rect.position.y + 33), "Vuruş hizası" if view_aim else "Tepeden görünüm", HORIZONTAL_ALIGNMENT_CENTER, view_rect.size.x, 17, Color("f5c518"))
	for side in [0, 1]:
		var r: Rect2 = fine_l_rect if side == 0 else fine_r_rect
		var on := dragging == ("fine_l" if side == 0 else "fine_r")
		draw_rect(r, Color(1, 1, 1, 0.22 if on else 0.08))
		draw_rect(r, Color(1, 1, 1, 0.4), false, 2.0)
		var c := r.get_center()
		var dx := -1.0 if side == 0 else 1.0
		draw_colored_polygon(PackedVector2Array([c + Vector2(dx * 12, 0), c + Vector2(-dx * 8, -12), c + Vector2(-dx * 8, 12)]), Color.WHITE)
	draw_string(font, Vector2(fine_l_rect.position.x, fine_l_rect.end.y + 16), "ince nişan", HORIZONTAL_ALIGNMENT_CENTER, fine_r_rect.end.x - fine_l_rect.position.x, 13, Color(1, 1, 1, 0.55))

	var hint := "İstakayı arkasından tutup çevir; masada kaydırınca nişan yavaş döner."
	if ball_in_hand and state == State.AIM:
		hint = "Top elinde: beyaz topu sürükleyip yerleştir."
	if cpu[current] and state == State.AIM:
		hint = "Bilgisayar düşünüyor..."
	draw_string(font, Vector2(0, panel_y + 182), hint, HORIZONTAL_ALIGNMENT_CENTER, W, 15, Color(1, 1, 1, 0.75))


func draw_over() -> void:
	draw_rect(Rect2(-2000, -2000, W + 4000, 6000), Color(0, 0, 0, 0.65))
	draw_string(font, Vector2(0, 560), "%s kazandı!" % pname(winner), HORIZONTAL_ALIGNMENT_CENTER, W, 48, Color("f5c518"))
	draw_string(font, Vector2(0, 620), message, HORIZONTAL_ALIGNMENT_CENTER, W, 22, Color.WHITE)
	draw_rect(restart_rect, Color("1d7a46"))
	draw_rect(restart_rect, Color.WHITE, false, 3.0)
	draw_string(font, Vector2(restart_rect.position.x, restart_rect.position.y + 56), "Rövanş", HORIZONTAL_ALIGNMENT_CENTER, restart_rect.size.x, 32, Color.WHITE)
	draw_rect(over_menu_rect, Color(1, 1, 1, 0.08))
	draw_rect(over_menu_rect, Color.WHITE, false, 3.0)
	draw_string(font, Vector2(over_menu_rect.position.x, over_menu_rect.position.y + 56), "Bilardo Menüsü", HORIZONTAL_ALIGNMENT_CENTER, over_menu_rect.size.x, 32, Color.WHITE)
