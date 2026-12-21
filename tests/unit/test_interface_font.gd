extends GutTest

## The Graphics tab's plain text font switch.


func after_each():
	InterfaceFont.use_plain(false)


func test_the_switch_starts_off_on_the_pixel_font():
	var settings := GameSettings.new()
	assert_false(settings.is_on("plain_font"))
	settings.apply()
	assert_false(InterfaceFont.is_plain())
	assert_eq(InterfaceFont.game().base_font, InterfaceFont.PIXEL)


func test_turning_it_on_puts_every_control_on_the_plain_font():
	var settings := GameSettings.new()
	settings.set_on("plain_font", true)
	assert_true(InterfaceFont.is_plain())
	assert_eq(InterfaceFont.game().base_font, HudWidgets.TEXT_FONT)
	assert_eq(InterfaceFont.game().spacing_space, 0)
	assert_eq(ThemeDB.fallback_font, InterfaceFont.game(), "the font every control falls back to")
	settings.set_on("plain_font", false)
	assert_eq(InterfaceFont.game().base_font, InterfaceFont.PIXEL)
	assert_eq(InterfaceFont.game().spacing_space, InterfaceFont.PIXEL_SPACE)


func test_the_small_phone_fonts_follow_it():
	var small: FontVariation = PhoneLayout.small_font(7)
	InterfaceFont.use_plain(true)
	assert_eq(small.base_font, HudWidgets.TEXT_FONT)
	InterfaceFont.use_plain(false)
	assert_eq(small.base_font, InterfaceFont.PIXEL)


func test_the_switch_is_on_the_graphics_tab():
	var panel := OptionsPanel.new()
	panel.setup(GameSettings.new(), null)
	add_child_autofree(panel)
	assert_true(panel.boxes.has("plain_font"))
	assert_eq(panel.boxes["plain_font"].text, "Plain text font")
