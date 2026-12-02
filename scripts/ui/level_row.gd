class_name LevelRow
extends HBoxContainer

## One of the Graphics tab's lighting sliders (GameSettings.LEVELS): its label, a
## slider over the level's range and the level as a percentage. Applied and kept
## the moment it moves, so the scene changes under the open options.

const STEP := 0.05
const TEXT := Color(0.85, 0.85, 0.85)

var settings: GameSettings
var key: String
var slider: HSlider
var value_label: Label


func _init(game_settings: GameSettings, level_key: String) -> void:
	settings = game_settings
	key = level_key
	var range: Array = GameSettings.LEVELS[key]
	add_theme_constant_override("separation", 6)
	tooltip_text = String(range[4])
	var name_label := HudWidgets.label(String(range[0]), 13, TEXT)
	name_label.custom_minimum_size = Vector2(145, 0)
	name_label.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(name_label)
	slider = HSlider.new()
	slider.min_value = float(range[2])
	slider.max_value = float(range[3])
	slider.step = STEP
	slider.custom_minimum_size = Vector2(80, 0)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(slider)
	value_label = HudWidgets.label("", 13, TEXT)
	value_label.custom_minimum_size = Vector2(40, 0)
	add_child(value_label)
	refresh()
	slider.value_changed.connect(_moved)


## At what the settings say now.
func refresh() -> void:
	var value := settings.level(key) if settings != null else float(GameSettings.LEVELS[key][1])
	slider.set_value_no_signal(value)
	value_label.text = text_for(value)


static func text_for(value: float) -> String:
	return "%d%%" % roundi(value * 100.0)


func _moved(value: float) -> void:
	value_label.text = text_for(value)
	if settings != null:
		settings.set_level(key, value)
