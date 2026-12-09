extends Control
# Ana menü: her oyun resimli bir kart; karta dokununca oyun açılır.

const GAMES := [
	["Bilardo", "8 top · sırayla", "res://assets/kapak_bilardo.png", "res://mode_menu.tscn", "billiards", Color("1d7a46")],
	["Hava Hokeyi", "Karşılıklı · aynı anda", "res://assets/kapak_hokey.png", "res://mode_menu.tscn", "hockey", Color("1f5fbf")],
	["Penaltı Atışı", "Yapay zeka kaleciye karşı", "res://assets/kapak_penalti.png", "res://mode_menu.tscn", "penalty", Color("2f8f46")],
	["Basket Atışı", "Yandan görünüm · çek ve bırak", "res://assets/kapak_basket.png", "res://mode_menu.tscn", "basket", Color("c25a12")],
	["Bowling", "10 frame · strike ve spare", "res://assets/kapak_bowling.png", "res://mode_menu.tscn", "bowling", Color("7b3fbf")],
	["Tetris", "8 mod · iki kişi ve bilgisayara karşı", "res://assets/kapak_tetris.png", "res://tetris.tscn", "", Color("b264f0")],
]


func _ready() -> void:
	var box := Global.menu_page(self, "Oyun Salonu", "İki kişilik oyunlar")
	for g in GAMES:
		box.add_child(make_card(g))


func make_card(g: Array) -> Control:
	var card := Button.new()
	card.custom_minimum_size = Vector2(0, 150)
	var accent: Color = g[5]
	card.add_theme_stylebox_override("normal", Global.style_box(Color(0, 0, 0, 0.35), accent, 26, 3))
	card.add_theme_stylebox_override("hover", Global.style_box(Color(0, 0, 0, 0.25), Global.GOLD, 26, 4))
	card.add_theme_stylebox_override("pressed", Global.style_box(Color(0, 0, 0, 0.5), Global.GOLD, 26, 4))
	card.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	card.pressed.connect(func(): open_game(g))

	var pic := TextureRect.new()
	pic.texture = load(g[2])
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(pic)
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)

	# alt kısımda yazı şeridi
	var strip := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.62)
	sb.corner_radius_bottom_left = 20
	sb.corner_radius_bottom_right = 20
	strip.add_theme_stylebox_override("panel", sb)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(strip)
	strip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	strip.offset_left = 8
	strip.offset_right = -8
	strip.offset_bottom = -8
	strip.offset_top = -100

	var name_l := Label.new()
	name_l.text = g[0]
	name_l.add_theme_font_size_override("font_size", 38)
	name_l.add_theme_color_override("font_color", Color.WHITE)
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(name_l)
	name_l.position = Vector2(24, 6)
	var sub_l := Label.new()
	sub_l.text = g[1]
	sub_l.add_theme_font_size_override("font_size", 22)
	sub_l.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	sub_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(sub_l)
	sub_l.position = Vector2(26, 52)
	var arrow := Label.new()
	arrow.text = "OYNA ›"
	arrow.add_theme_font_size_override("font_size", 26)
	arrow.add_theme_color_override("font_color", Global.GOLD)
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(arrow)
	arrow.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	arrow.position.x -= 36
	return card


func open_game(g: Array) -> void:
	if g[4] != "":
		Global.menu_game = g[4]
	Global.go(g[3])


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		get_tree().quit()
