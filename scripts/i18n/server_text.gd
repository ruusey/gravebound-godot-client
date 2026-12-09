class_name ServerText
extends RefCounted

## The game server's chat lines and floating text in the chosen language.
##
## The server writes in English. A line with values in it also comes with its
## template and values (GameMessage on the server): {"t": template, "a": values},
## the values named ({player}) or, for data text written with %s, in order, each
## plain text or another {"t", "a"}. Templates, and lines without values, are
## looked up by the hash of their English among every translation in the catalog,
## so a boss's line from the enemy data translates the same as the server's own.

## source hash -> translated text.
var _by_source := {}


func apply(entries: Dictionary) -> void:
	_by_source.clear()
	for key in entries:
		var entry: Variant = entries[key]
		if entry is Dictionary and entry.has("source") and entry.has("text"):
			_by_source[String(entry["source"])] = String(entry["text"])


func reset() -> void:
	_by_source.clear()


## How `english` reads in the chosen language, rebuilt from `localized` when the
## server sent one; the English when anything is missing or does not fit.
func shown(english: String, localized: String = "") -> String:
	if _by_source.is_empty():
		return english
	if localized != "":
		var node: Variant = JSON.parse_string(localized)
		var rendered: Variant = _render(node) if node is Dictionary else null
		return english if rendered == null else String(rendered)
	return translated(english)


func translated(english: String) -> String:
	if not _has_words(english):
		return english
	return String(_by_source.get(ContentTranslation.source_hash(english), english))


## The text of one node, or null when it cannot be filled.
func _render(node: Variant) -> Variant:
	if not node is Dictionary:
		return String(node) if node is String else null
	var template := translated(String(node.get("t", "")))
	var values: Variant = node.get("a")
	if values is Dictionary:
		var named := {}
		for name in values:
			var value: Variant = _render(values[name])
			if value == null:
				return null
			named[name] = value
		return template.format(named)
	if values is Array:
		var ordered := []
		for item in values:
			var value: Variant = _render(item)
			if value == null:
				return null
			ordered.append(value)
		var slots := template.replace("%d", "%s")
		if slots.count("%s") != ordered.size():
			return null
		return slots % ordered
	return template


static func _has_words(text: String) -> bool:
	for i in text.length() - 1:
		if _is_letter(text.unicode_at(i)) and _is_letter(text.unicode_at(i + 1)):
			return true
	return false


static func _is_letter(code: int) -> bool:
	return (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or code > 191
