class_name OrbitSpeedRow
extends HBoxContainer

## The 2.5D camera's rotation speed in the options: a slider from a quarter
## to three times the default turn rate, kept the moment it moves. Shown
## only while the 2.5D view is on, since nothing else turns the camera.

const MIN := 0.25
const MAX := 3.0
const STEP := 0.05

var settings: GameSettings
var slider: HSlider
var value_label: Label


func _init(game_settings: GameSettings) -> void:
	settings = game_settings
	add_theme_constant_override("separation", 8)
	add_child(HudWidgets.label("Camera rotation speed", 14, Color(0.85, 0.85, 0.85)))
	slider = HSlider.new()
	slider.min_value = MIN
	slider.max_value = MAX
	slider.step = STEP
	slider.custom_minimum_size = Vector2(160, 0)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(slider)
	value_label = HudWidgets.label("", 14, Color(0.85, 0.85, 0.85))
	value_label.custom_minimum_size = Vector2(48, 0)
	add_child(value_label)
	refresh()
	slider.value_changed.connect(_moved)


## Shown with the 2.5D view, and at what the settings say now.
func refresh() -> void:
	if settings == null:
		return
	visible = settings.is_on("view_25d")
	slider.set_value_no_signal(settings.orbit_speed)
	value_label.text = text_for(settings.orbit_speed)


static func text_for(speed: float) -> String:
	return "%sx" % DisplayScale.label(speed)


func _moved(value: float) -> void:
	value_label.text = text_for(value)
	if settings != null:
		settings.set_orbit_speed(value)
