extends Control
# Ana menü: uygulamadaki iki kişilik oyunlar burada seçilir.


func _ready() -> void:
	Global.build_menu(self, "Oyun Salonu", "İki kişilik oyunlar", [
		["Bilardo", func(): Global.go("res://billiards_menu.tscn"), true],
		["Hava Hokeyi (yakında)", null, false],
		["Penaltı Atışı (yakında)", null, false],
		["Çıkış", func(): get_tree().quit(), true],
	])


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		get_tree().quit()
