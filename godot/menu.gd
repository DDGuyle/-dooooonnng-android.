extends Control
var stance := 1
var opponent := 0
var status: Label
var quality := 1
var fps_mode := 1
var control_mode := 0
func _ready():
	var bg = ColorRect.new()
	bg.color = Color("#101014")
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin = MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","right","top","bottom"]:
		margin.add_theme_constant_override("margin_"+side, 32)
	var col = VBoxContainer.new()
	margin.add_child(col)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 12)
	var logo = TextureRect.new()
	logo.texture = preload("res://icon.svg")
	logo.custom_minimum_size = Vector2(0,160)
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	col.add_child(logo)
	var title = Label.new()
	title.text = "DOOOONNNG!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color",Color("#f3d87c"))
	col.add_child(title)
	var subtitle = Label.new()
	subtitle.text = "БОКС ОТ ПЕРВОГО ЛИЦА"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(subtitle)
	var cfg = ConfigFile.new()
	cfg.load("user://settings.cfg")
	stance = int(cfg.get_value("boxing","stance",1))
	opponent = int(cfg.get_value("boxing","opponent",0))
	add_choice(col,"Твоя стойка",["Правша — левая рука впереди","Левша — правая рука впереди"],0 if stance == 1 else 1,_select_stance)
	add_choice(col,"Стойка противника",["Случайная","Правша","Левша"],opponent,_select_opponent)
	quality = clampi(int(cfg.get_value("graphics","quality",1)),0,2)
	fps_mode = clampi(int(cfg.get_value("graphics","fps",1)),0,1)
	add_choice(col,"Графика",["Экономная — 75%","Сбалансированная — 85%","Высокая — 100%"],quality,_select_quality)
	add_choice(col,"Частота кадров",["30 FPS","60 FPS"],fps_mode,_select_fps)
	control_mode = clampi(int(cfg.get_value("controls","mode",0)),0,1)
	add_choice(col,"Управление",["Датчики движения","Сенсорный экран"],control_mode,_select_controls)
	var play = Button.new()
	play.text = "НА РИНГ"
	play.custom_minimum_size.y = 90
	col.add_child(play)
	play.pressed.connect(_start_fight)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(status)
func add_choice(col: VBoxContainer, caption: String, choices: Array, selected: int, callback: Callable):
	var label = Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size",30)
	col.add_child(label)
	var option = OptionButton.new()
	option.custom_minimum_size.y = 76
	option.add_theme_font_size_override("font_size",24)
	for item in choices:
		option.add_item(item)
	option.select(selected)
	option.item_selected.connect(callback)
	col.add_child(option)
func save_settings():
	var cfg = ConfigFile.new()
	cfg.set_value("boxing","stance",stance)
	cfg.set_value("boxing","opponent",opponent)
	cfg.set_value("graphics","quality",quality)
	cfg.set_value("graphics","fps",fps_mode)
	cfg.set_value("controls","mode",control_mode)
	cfg.save("user://settings.cfg")

func _start_fight():
	save_settings()
	get_tree().change_scene_to_file("res://fight.tscn")

func _select_stance(i: int):
	stance = 1 if i == 0 else -1
	save_settings()
func _select_opponent(i: int):
	opponent = i
	save_settings()

func _select_quality(i: int):
	quality = i
	save_settings()
func _select_fps(i: int):
	fps_mode = i
	save_settings()

func _select_controls(i: int):
	control_mode = i
	save_settings()
