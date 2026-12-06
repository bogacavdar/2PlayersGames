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


# items: [[yazı, Callable ya da null, etkin_mi], ...]
func build_menu(parent: Control, title: String, subtitle: String, items: Array) -> void:
	parent.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("0e1a14")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 22)
	center.add_child(box)

	var t := Label.new()
	t.text = title
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 58)
	t.add_theme_color_override("font_color", Color("f5c518"))
	box.add_child(t)
	if subtitle != "":
		var st := Label.new()
		st.text = subtitle
		st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		st.add_theme_font_size_override("font_size", 24)
		st.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
		box.add_child(st)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 40)
	box.add_child(gap)

	for it in items:
		var b := Button.new()
		b.text = it[0]
		b.custom_minimum_size = Vector2(460, 100)
		b.add_theme_font_size_override("font_size", 34)
		b.disabled = not it[2]
		if it[1] is Callable:
			b.pressed.connect(it[1])
		box.add_child(b)
