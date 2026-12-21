class_name UiTranslation
extends RefCounted

## The interface's own text in the chosen language, as a TranslationServer catalog.
##
## ui-text.json (written by tools/ui_strings.py) lists the interface's English by
## id; the data service translates it with the rest of the game data, under keys
## "ui-text.json:<id>:text". Labels and buttons translate themselves from the
## catalog, and tr() covers sentences with values formatted in. An entry made
## from different English than this build's is skipped, so that text stays English.

const FILE := "ui-text.json"

var _translation: Translation = null


## Swaps in `code`'s catalog: the English `texts` (id -> English) with the
## translations in `entries`. Returns how many strings it translates.
func apply(code: String, texts: Dictionary, entries: Dictionary) -> int:
	remove()
	if code == GameLanguage.ENGLISH:
		return 0
	_translation = Translation.new()
	_translation.locale = code
	for id in texts:
		var english := String(texts[id])
		var entry: Variant = entries.get("%s:%s:text" % [FILE, id])
		if entry is Dictionary and String(entry.get("source", "")) == ContentTranslation.source_hash(english):
			_translation.add_message(english, _spaced_as(english, String(entry.get("text", english))))
	TranslationServer.add_translation(_translation)
	_refresh_interface()
	return _translation.get_message_list().size()


## A translation comes back trimmed; a fragment appended to a line (" at the centre")
## needs the English's leading and trailing spaces.
static func _spaced_as(english: String, translated: String) -> String:
	var lead := english.substr(0, english.length() - english.lstrip(" ").length())
	var trail := english.substr(english.rstrip(" ").length())
	return lead + translated.lstrip(" ").rstrip(" ") + trail


func remove() -> void:
	if _translation != null:
		TranslationServer.remove_translation(_translation)
		_translation = null
		_refresh_interface()


## Controls only re-translate their text when told, and a catalog added after the
## locale was set does not tell them.
static func _refresh_interface() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.propagate_notification(Node.NOTIFICATION_TRANSLATION_CHANGED)


## id -> English, from ui-text.json's contents.
static func texts_from(parsed: Variant) -> Dictionary:
	var texts := {}
	if parsed is Dictionary and parsed.get("texts") is Array:
		for entry in parsed["texts"]:
			if entry is Dictionary:
				texts[String(entry.get("id", ""))] = String(entry.get("text", ""))
	return texts
