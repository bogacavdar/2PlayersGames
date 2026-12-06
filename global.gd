extends Node
# Oyunlar arası ortak şeyler: kayıt dosyası yolu, sahne geçişleri, menü kurucu.

const BILLIARDS_SAVE := "user://bilardo_kayit.json"

var continue_game := false

# Hokey ve penaltı için: hangi oyun, kime karşı, hangi zorlukta
var menu_game := "hockey"          # "hockey" ya da "penalty"
var vs_cpu := false
var difficulty := 1                # 0 kolay, 1 normal, 2 zor, 3 çok zor
const DIFFICULTY_NAMES := ["Kolay", "Normal", "Zor", "Çok Zor"]


var vibration := true


func vibrate(ms: int) -> void:
	if vibration:
		Input.vibrate_handheld(ms)


func clear_children(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()


func has_save(path: String) -> bool:
	return FileAccess.file_exists(path)


func delete_save(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


# Önce geçici dosyaya yazar, sonra asıl dosyanın yerine koyar;
# yazma yarıda kesilirse eski kayıt bozulmaz.
func write_save(path: String, data: Dictionary) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	return DirAccess.rename_absolute(tmp, path) == OK


func read_save(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed


func go(scene: String) -> void:
	get_tree().change_scene_to_file(scene)


# ---------------------------------------------------------------- görünüm

const GOLD := Color("f5c518")


func style_box(bg: Color, border: Color, radius: int = 22, border_w: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 5)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	return sb


func style_button(b: Button, accent: Color = Color("1d7a46")) -> void:
	b.add_theme_stylebox_override("normal", style_box(accent, accent.lightened(0.25), 22, 2))
	b.add_theme_stylebox_override("hover", style_box(accent.lightened(0.1), GOLD, 22, 3))
	b.add_theme_stylebox_override("pressed", style_box(accent.darkened(0.2), GOLD, 22, 3))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("disabled", style_box(Color(1, 1, 1, 0.06), Color(1, 1, 1, 0.1), 22, 2))
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.3))
	b.add_theme_font_size_override("font_size", 34)


# Ekranın tamamını kaplayan arka plan + ortalanmış dikey kutu döndürür.
func menu_page(parent: Control, title: String, subtitle: String) -> VBoxContainer:
	parent.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := TextureRect.new()
	bg.texture = load("res://assets/menu_arka.png")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	parent.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	parent.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	margin.add_theme_constant_override("margin_top", 70)
	margin.add_theme_constant_override("margin_bottom", 40)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 20)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(box)

	var t := Label.new()
	t.text = title
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 64)
	t.add_theme_color_override("font_color", GOLD)
	t.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	t.add_theme_constant_override("shadow_offset_y", 4)
	box.add_child(t)
	if subtitle != "":
		var st := Label.new()
		st.text = subtitle
		st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		st.add_theme_font_size_override("font_size", 26)
		st.add_theme_color_override("font_color", Color(1, 1, 1, 0.65))
		box.add_child(st)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 24)
	box.add_child(gap)
	return box


# items: [[yazı, Callable ya da null, etkin_mi], ...]
func build_menu(parent: Control, title: String, subtitle: String, items: Array, image: String = "") -> void:
	var box := menu_page(parent, title, subtitle)
	if image != "":
		var pic := TextureRect.new()
		pic.texture = load(image)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.custom_minimum_size = Vector2(0, 300)
		pic.clip_contents = true
		box.add_child(pic)
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0, 10)
		box.add_child(gap)
	for it in items:
		var b := Button.new()
		b.text = it[0]
		b.custom_minimum_size = Vector2(0, 104)
		style_button(b)
		b.disabled = not it[2]
		if it[1] is Callable:
			b.pressed.connect(it[1])
		box.add_child(b)
