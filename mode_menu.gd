extends Control
# Hava hokeyi ve penaltı için ortak menü: 2 kişi ya da bilgisayara karşı,
# bilgisayara karşıysa zorluk seçimi.

var page := "mode"


func _ready() -> void:
	show_page("mode")


func game_title() -> String:
	return "Hava Hokeyi" if Global.menu_game == "hockey" else "Penaltı Atışı"


func game_image() -> String:
	return "res://assets/kapak_hokey.png" if Global.menu_game == "hockey" else "res://assets/kapak_penalti.png"


func game_scene() -> String:
	return "res://hockey.tscn" if Global.menu_game == "hockey" else "res://penalty.tscn"


func show_page(p: String) -> void:
	page = p
	Global.clear_children(self)
	if p == "mode":
		var sub := "7 gole ilk ulaşan kazanır" if Global.menu_game == "hockey" else "5'er atış, eşitlikte seri penaltı"
		Global.build_menu(self, game_title(), sub, [
			["2 Kişi", func(): _start(false), true],
			["Bilgisayara Karşı", func(): show_page("diff"), true],
			["Ana Menü", func(): Global.go("res://main_menu.tscn"), true],
		], game_image())
	else:
		var items: Array = []
		for i in range(4):
			var d := i
			items.append([Global.DIFFICULTY_NAMES[i], func(): _start(true, d), true])
		items.append(["Geri", func(): show_page("mode"), true])
		Global.build_menu(self, game_title(), "Zorluk seç", items, game_image())


func _start(cpu: bool, diff: int = 1) -> void:
	Global.vs_cpu = cpu
	Global.difficulty = diff
	Global.go(game_scene())


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if page == "diff":
			show_page("mode")
		else:
			Global.go("res://main_menu.tscn")
