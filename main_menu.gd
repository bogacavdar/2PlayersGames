extends Control
# Ana menü: uygulamadaki iki kişilik oyunlar burada seçilir.


func _ready() -> void:
	Global.build_menu(self, "Oyun Salonu", "İki kişilik oyunlar", [
		["Bilardo", func(): Global.go("res://billiards_menu.tscn"), true],
		["Hava Hokeyi", func(): _mode_menu("hockey"), true],
		["Penaltı Atışı", func(): _mode_menu("penalty"), true],
		["Çıkış", func(): get_tree().quit(), true],
	])


func _mode_menu(game: String) -> void:
	Global.menu_game = game
	Global.go("res://mode_menu.tscn")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		get_tree().quit()
