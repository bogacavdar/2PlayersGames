extends Control
# Bilardo menüsü: yarım kalan oyuna devam, yeni oyun, ana menüye dönüş.


func _ready() -> void:
	var can_continue: bool = Global.has_save(Global.BILLIARDS_SAVE)
	Global.build_menu(self, "Bilardo", "8 top · iki kişi · sırayla", [
		["Devam Et", _continue, can_continue],
		["Yeni Oyun", _new_game, true],
		["Ana Menü", func(): Global.go("res://main_menu.tscn"), true],
	], "res://assets/kapak_bilardo.png")


func _continue() -> void:
	Global.continue_game = true
	Global.go("res://billiards.tscn")


func _new_game() -> void:
	Global.continue_game = false
	Global.delete_save(Global.BILLIARDS_SAVE)
	Global.go("res://billiards.tscn")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		Global.go("res://main_menu.tscn")
