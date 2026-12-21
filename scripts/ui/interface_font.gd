class_name InterfaceFont
extends RefCounted

## The typeface the whole interface draws in: the pixel game font, or, with the Graphics
## tab's "Plain text font" on, the plain Open Sans the game already carries for prose.
##
## Every control falls back to the project's game font (game_font.tres), so switching
## that one shared FontVariation's base font switches all the text at once; the small
## phone fonts made from it are retuned in place (PhoneLayout.retune_small_fonts).

const PIXEL := preload("res://assets/fonts/gravebound-pixel.ttf")
const PIXEL_SPACE := -5


## The shared game font, looked up by path: a preloaded constant can be a copy of its own
## rather than the instance the theme and every control hold.
static func game() -> FontVariation:
	return load(PhoneLayout.GAME_FONT)


static func use_plain(on: bool) -> void:
	var font := game()
	var base: Font = HudWidgets.TEXT_FONT if on else PIXEL
	if font.base_font == base:
		return
	font.base_font = base
	# The pixel font's spaces are wide; the plain font's are not.
	font.spacing_space = 0 if on else PIXEL_SPACE
	PhoneLayout.retune_small_fonts()


static func is_plain() -> bool:
	return game().base_font != PIXEL
