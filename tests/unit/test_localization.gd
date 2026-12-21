extends GutTest

## Which language a player gets, the data service's translations laid over the
## content, and the picker in the options.

const PATH := "user://test_language_settings.cfg"
const DATADIR := "res://tests/fixtures/datadir"

var locale_before := ""


func before_each():
	locale_before = TranslationServer.get_locale()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func after_each():
	TranslationServer.set_locale(locale_before)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func test_a_saved_choice_beats_steam_and_the_system():
	assert_eq(GameLanguage.resolve("de", "fr", "ru_RU"), "de")
	assert_eq(GameLanguage.resolve("", "fr", "ru_RU"), "fr")
	assert_eq(GameLanguage.resolve("", "", "ru_RU"), "ru")
	assert_eq(GameLanguage.resolve("", "", "ja_JP"), "en")


func test_a_regional_locale_falls_under_its_language():
	assert_eq(GameLanguage.supported("es_MX"), "es")
	assert_eq(GameLanguage.supported("pt"), "pt_BR")
	assert_eq(GameLanguage.supported("pt_PT"), "pt_BR")
	assert_eq(GameLanguage.supported("fr-CA"), "fr")
	assert_eq(GameLanguage.supported("it_IT"), "")


func test_a_translation_replaces_only_english_it_was_made_from():
	var content := GameData.new()
	assert_true(await content.load_from(FileContentSource.new(ProjectSettings.globalize_path(DATADIR)), "es"))
	assert_eq(content.items[100]["name"], "Arco corto")
	# Translated from English the item no longer has, so its own English stays.
	assert_eq(content.items[101]["name"], "Scattergun")


func test_switching_back_to_english_restores_the_text():
	var content := GameData.new()
	await content.load_from(FileContentSource.new(ProjectSettings.globalize_path(DATADIR)), "es")
	await content.use_language("en")
	assert_eq(content.items[100]["name"], "Short Bow")
	await content.use_language("es")
	assert_eq(content.items[100]["name"], "Arco corto")


func test_a_language_with_nothing_served_keeps_the_english():
	var content := GameData.new()
	await content.load_from(FileContentSource.new(ProjectSettings.globalize_path(DATADIR)), "ru")
	assert_eq(content.items[100]["name"], "Short Bow")


func test_a_key_reaches_into_lists():
	var library := ContentLibrary.new()
	library.maps = {7: {"dialogueTriggers": [{"header": "Hi", "text": "Press R to skip."}]}}
	var english := "Press R to skip."
	var applied := ContentTranslation.new().apply(library, {
		"maps.json:7:dialogueTriggers.0.text": {"source": ContentTranslation.source_hash(english), "text": "Pulsa R para saltar."},
		"maps.json:7:dialogueTriggers.3.text": {"source": "0000000000", "text": "nothing there"},
		"quests.json:1:name": {"source": "0000000000", "text": "not loaded by the client"},
	})
	assert_eq(applied, 1)
	assert_eq(library.maps[7]["dialogueTriggers"][0]["text"], "Pulsa R para saltar.")


func test_picking_a_language_is_kept_and_switches_the_interface():
	var settings := GameSettings.new()
	settings.load_from(PATH)
	var row := LanguageRow.new(settings)
	add_child_autofree(row)
	var picked := []
	settings.language_changed.connect(func(code: String) -> void: picked.append(code))
	for index in row.picker.item_count:
		if row.picker.get_item_metadata(index) == "fr":
			row.picker.item_selected.emit(index)
	assert_eq(picked, ["fr"])
	var reloaded := GameSettings.new()
	reloaded.load_from(PATH)
	assert_eq(reloaded.language, "fr")


func test_the_picker_lists_each_language_by_its_own_name():
	var row := LanguageRow.new(null)
	add_child_autofree(row)
	assert_eq(row.picker.item_count, GameLanguage.NAMES.size())
	assert_eq(row.picker.auto_translate_mode, Node.AUTO_TRANSLATE_MODE_DISABLED)
	GameLanguage.apply("de")
	row.refresh()
	assert_eq(row.picker.get_item_text(row.picker.selected), "Deutsch")


func test_interface_text_translates_through_the_translation_server():
	var english := "Inventory full: %d items"
	var entries := {
		"ui-text.json:aa:text": {"source": ContentTranslation.source_hash(english), "text": "Inventario lleno: %d objetos"},
		"ui-text.json:bb:text": {"source": "0000000000", "text": "Obsoleto"},
	}
	var interface_text := UiTranslation.new()
	assert_eq(interface_text.apply("es", {"aa": english, "bb": "Changed since"}, entries), 1)
	TranslationServer.set_locale("es")
	assert_eq(TranslationServer.translate(english) % 3, "Inventario lleno: 3 objetos")
	assert_eq(String(TranslationServer.translate("Changed since")), "Changed since")
	interface_text.remove()
	assert_eq(String(TranslationServer.translate(english)), english)


func test_interface_texts_are_read_by_id():
	var texts := UiTranslation.texts_from({"texts": [{"id": "aa", "text": "Play", "where": "login_screen"}]})
	assert_eq(texts, {"aa": "Play"})
	assert_eq(UiTranslation.texts_from(null), {})


func test_a_label_already_on_screen_picks_up_a_catalog_added_later():
	var label := Label.new()
	label.text = "Inventory full: %d items"
	add_child_autofree(label)
	TranslationServer.set_locale("es")
	await wait_process_frames(1)
	var english_width := label.get_minimum_size().x
	var interface_text := UiTranslation.new()
	interface_text.apply("es", {"aa": label.text}, {"ui-text.json:aa:text": {
		"source": ContentTranslation.source_hash(label.text), "text": "Inventario completamente lleno: %d objetos"}})
	await wait_process_frames(1)
	assert_gt(label.get_minimum_size().x, english_width)
	interface_text.remove()


func test_the_login_screen_picker_shares_the_setting_with_the_options():
	var settings := GameSettings.new()
	settings.load_from(PATH)
	var screen := LoginScreen.new()
	screen.settings = settings
	add_child_autofree(screen)
	var rows := screen.find_children("*", "LanguageRow", true, false)
	assert_eq(rows.size(), 1)
	var login_row: LanguageRow = rows[0]
	var options_row := LanguageRow.new(settings)
	add_child_autofree(options_row)
	for index in login_row.picker.item_count:
		if login_row.picker.get_item_metadata(index) == "de":
			login_row.picker.item_selected.emit(index)
	assert_eq(settings.language, "de")
	assert_eq(options_row.picker.get_item_metadata(options_row.picker.selected), "de")


func test_a_login_screen_without_settings_has_no_picker():
	var screen := LoginScreen.new()
	add_child_autofree(screen)
	assert_eq(screen.find_children("*", "LanguageRow", true, false).size(), 0)


func _server_text() -> ServerText:
	var text := ServerText.new()
	text.apply({
		"server-text.json:a:text": {"source": ContentTranslation.source_hash("{player} joined the game"),
			"text": "{player} se unió al juego"},
		"server-text.json:b:text": {"source": ContentTranslation.source_hash("DODGE"), "text": "ESQUIVA"},
		"realm-events.json:1:announceMessage": {"source": ContentTranslation.source_hash("A dragon wakes in %s!"),
			"text": "¡Un dragón despierta en %s!"},
		"terrains.json:2:zones.0.displayName": {"source": ContentTranslation.source_hash("Ashen Wastes"),
			"text": "Páramo Ceniciento"},
	})
	return text


func test_a_server_line_is_rebuilt_from_its_template_and_values():
	var shown := _server_text().shown("Ana joined the game",
		JSON.stringify({"t": "{player} joined the game", "a": {"player": "Ana"}}))
	assert_eq(shown, "Ana se unió al juego")


func test_data_text_with_ordered_values_translates_its_values_too():
	var shown := _server_text().shown("A dragon wakes in Ashen Wastes!",
		JSON.stringify({"t": "A dragon wakes in %s!", "a": [{"t": "Ashen Wastes"}]}))
	assert_eq(shown, "¡Un dragón despierta en Páramo Ceniciento!")


func test_a_line_without_values_translates_from_its_english():
	var text := _server_text()
	assert_eq(text.shown("DODGE"), "ESQUIVA")
	assert_eq(text.shown("-125"), "-125")
	assert_eq(text.shown("Not in the catalog"), "Not in the catalog")


func test_a_template_that_does_not_fit_its_values_falls_back_to_the_english():
	var shown := _server_text().shown("A dragon wakes in nowhere!",
		JSON.stringify({"t": "A dragon wakes in %s!", "a": []}))
	assert_eq(shown, "A dragon wakes in nowhere!")


func test_english_shows_what_the_server_sent():
	var text := ServerText.new()
	assert_eq(text.shown("Ana joined the game", JSON.stringify({"t": "{player} joined the game",
		"a": {"player": "Ana"}})), "Ana joined the game")


func test_only_the_game_lines_are_translated_not_player_chat():
	assert_true(ChatLog.from_game({"from": ChatLog.SYSTEM}))
	assert_true(ChatLog.from_game({"from": ChatLog.EVENT}))
	assert_false(ChatLog.from_game({"from": "Ana", "to": "Player", "message": "DODGE"}))
	assert_true(ChatLog.addressed_to({"from": "Training Dummy", "to": "Ana"}, "Ana"))
	assert_false(ChatLog.addressed_to({"from": "Bo", "to": "Player"}, "Ana"))
	assert_false(ChatLog.addressed_to({"from": "Bo", "to": ""}, ""))


func test_a_script_line_built_with_numbers_matches_its_numbered_template():
	var text := ServerText.new()
	text.apply({"server-text.json:c:text": {"source": ContentTranslation.source_hash("{0} effigies remain."),
		"text": "Quedan {0} efigies."}})
	assert_eq(text.translated("3 effigies remain."), "Quedan 3 efigies.")
	assert_eq(text.translated("12 spore pods remain."), "12 spore pods remain.")


func test_ui_code_reaches_the_shown_catalog_through_of():
	var before := ServerText.current
	ServerText.current = _server_text()
	assert_eq(ServerText.of("DODGE"), "ESQUIVA")
	assert_eq(ServerText.list_of("DODGE, Ashen Wastes, Unknown"), "ESQUIVA, Páramo Ceniciento, Unknown")
	ServerText.current = null
	assert_eq(ServerText.of("DODGE"), "DODGE")
	ServerText.current = before


func test_an_interaction_failure_is_rebuilt_from_its_template():
	var state := RealmState.new()
	state.server_text.apply({"server-text.json:d:text": {
		"source": ContentTranslation.source_hash("{player}'s party is full."),
		"text": "El grupo de {player} está lleno."}})
	state.apply_packet("InteractionPacket", {"kind": Interaction.Kind.PARTY, "event": Interaction.Event.FAILED,
		"otherName": "", "detail": "Ana's party is full.",
		"localized": JSON.stringify({"t": "{player}'s party is full.", "a": {"player": "Ana"}})})
	assert_eq(state.interactions.notices.back()["text"].contains("El grupo de Ana está lleno."), true)


## The interface in Spanish from `pairs` (English -> Spanish), until the returned catalog is removed.
func _interface(pairs: Dictionary) -> UiTranslation:
	var texts := {}
	var entries := {}
	for english in pairs:
		var id := ContentTranslation.source_hash(english)
		texts[id] = english
		entries["ui-text.json:%s:text" % id] = {"source": id, "text": pairs[english]}
	TranslationServer.set_locale("es")
	var interface := UiTranslation.new()
	interface.apply("es", texts, entries)
	return interface


func test_a_fragment_keeps_the_english_spaces_round_it():
	var interface := _interface({" at the centre": "en el centro", "Affix: ": "Afijo:"})
	assert_eq(tr(" at the centre"), " en el centro")
	assert_eq(tr("Affix: "), "Afijo: ")
	interface.remove()


func test_text_built_from_parts_is_translated():
	var interface := _interface({"Forge": "Forja", "Use Forge": "Usar forja", "COMPLETED": "COMPLETADA",
		"Tier %d": "Nivel %d", "Gem Effect: %s": "Efecto de gema: %s", GemCatalog.DESCRIPTIONS.values()[0]: "Descripcion",
		"%s wants to trade": "%s quiere comerciar", "%s XP": "%s de XP", "Slow": "Lento"})
	assert_eq(TileInteract.verb({"type": "forge"}), "Usar forja")
	assert_eq(QuestCard.status_text(AccountProgress.COMPLETE), "COMPLETADA")
	assert_eq(QuestCard.reward_text({"type": "EXPERIENCE", "amount": 1500}, GameData.new()), "1,500 de XP")
	assert_eq(GemCatalog.description(GemCatalog.DESCRIPTIONS.keys()[0]), "Descripcion")
	assert_eq(Interaction.fill("%s wants to trade", "Zed"), "Zed quiere comerciar")
	assert_eq(StatusChips.label_for(21), "Lento")
	interface.remove()


func test_captions_and_quests_already_shown_follow_the_language():
	var content := GameData.new()
	content.ready = true
	content.library.tiles = {300: {"tileId": 300, "interactionType": "forge"}}
	var state := RealmState.new(content)
	state.apply_packet("LoadMapPacket", {"realmId": 1, "tiles": [{"tileId": 300, "layer": 1, "xIndex": 5, "yIndex": 5}]})
	assert_eq(state.tiles.captions.values(), ["Forge"])
	state.progress.apply("QuestStatePacket", {"json": JSON.stringify({"quests": [{"id": 1, "cat": "BOSSES"}]})}, 0)
	var bosses := ContentTranslation.source_hash("BOSSES")
	content.server_text.apply({"x": {"source": bosses, "text": "JEFES"}})
	ServerText.current = content.server_text
	var interface := _interface({"Forge": "Forja"})
	content._caption_by_id.clear()
	content.language_applied.emit()
	assert_eq(state.tiles.captions.values(), ["Forja"])
	assert_eq(state.progress.quests[0]["cat"], "JEFES")
	interface.remove()
	ServerText.current = null
