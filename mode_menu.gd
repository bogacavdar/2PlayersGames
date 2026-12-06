extends Control
# Hava hokeyi, penaltı ve basketbol için ortak menü: 2 kişi ya da
# bilgisayara karşı, gerekirse zorluk seçimi.

const GAMES := {
	"hockey": {
		"title": "Hava Hokeyi",
		"sub": "7 gole ilk ulaşan kazanır",
		"image": "res://assets/kapak_hokey.png",
		"scene": "res://hockey.tscn",
		"two_needs_diff": false,
		"diff_label": "Bilgisayarın zorluğu",
	},
	"penalty": {
		"title": "Penaltı Atışı",
		"sub": "Yapay zeka kaleciye karşı 5'er atış",
		"image": "res://assets/kapak_penalti.png",
		"scene": "res://penalty.tscn",
		"two_needs_diff": true,
		"diff_label": "Kalecinin zorluğu",
	},
	"basket": {
		"title": "Basket Atışı",
		"sub": "Aynı yerden sırayla atış, çok basket atan kazanır",
		"image": "res://assets/kapak_basket.png",
		"scene": "res://basket.tscn",
		"two_needs_diff": false,
		"diff_label": "Bilgisayarın zorluğu",
	},
}

var page := "mode"
var pending_cpu := false


func _ready() -> void:
	show_page("mode")


func info() -> Dictionary:
	return GAMES.get(Global.menu_game, GAMES["hockey"])


func show_page(p: String) -> void:
	page = p
	Global.clear_children(self)
	var g := info()
	if p == "mode":
		Global.build_menu(self, g["title"], g["sub"], [
			["2 Kişi", func(): _choose(false), true],
			["Bilgisayara Karşı", func(): _choose(true), true],
			["Ana Menü", func(): Global.go("res://main_menu.tscn"), true],
		], g["image"])
	else:
		var items: Array = []
		for i in range(4):
			var d := i
			items.append([Global.DIFFICULTY_NAMES[i], func(): _start(pending_cpu, d), true])
		items.append(["Geri", func(): show_page("mode"), true])
		Global.build_menu(self, g["title"], g["diff_label"], items, g["image"])


func _choose(cpu: bool) -> void:
	pending_cpu = cpu
	if cpu or info()["two_needs_diff"]:
		show_page("diff")
	else:
		_start(false)


func _start(cpu: bool, diff: int = 1) -> void:
	Global.vs_cpu = cpu
	Global.difficulty = diff
	Global.go(info()["scene"])


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if page == "diff":
			show_page("mode")
		else:
			Global.go("res://main_menu.tscn")
