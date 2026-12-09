class_name LanguageRow
extends HBoxContainer

## The language picker, in the options and on the login screen: every language
## under its own name, so a player who landed in the wrong one can still find
## theirs. Both pickers share GameSettings, so a choice made before signing in
## carries into the game. Kept the moment it changes; the interface switches at once.

var settings: GameSettings
var picker: OptionButton


func _init(game_settings: GameSettings) -> void:
	settings = game_settings
	add_theme_constant_override("separation", 8)
	add_child(HudWidgets.label("Language", 14, Color(0.85, 0.85, 0.85)))
	picker = OptionButton.new()
	# Each name stays in its own language whatever the interface is in.
	picker.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for code in GameLanguage.NAMES:
		picker.add_item(GameLanguage.NAMES[code])
		picker.set_item_metadata(picker.item_count - 1, code)
	add_child(picker)
	refresh()
	picker.item_selected.connect(_picked)
	if settings != null:
		settings.language_changed.connect(_show)


func refresh() -> void:
	_show(GameLanguage.current())


func _show(code: String) -> void:
	for index in picker.item_count:
		if picker.get_item_metadata(index) == code:
			picker.select(index)


func _picked(index: int) -> void:
	if settings != null:
		settings.set_language(String(picker.get_item_metadata(index)))
