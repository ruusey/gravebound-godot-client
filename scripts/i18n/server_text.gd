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

## The catalog the game is showing, for UI code that holds no ServerText of its own.
static var current: ServerText = null
## Runs of digits a script line was built with ("3 effigies remain."), matched against
## a template with {0}, {1}... in their places.
static var _numbers: RegEx = null

## source hash -> translated text.
var _by_source := {}


## `english` in the chosen language, by its English.
static func of(english: String) -> String:
	return english if current == null else current.translated(english)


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
	if _by_source.is_empty() or not _has_words(english):
		return english
	var found: Variant = _by_source.get(ContentTranslation.source_hash(english))
	if found != null:
		return String(found)
	return _translated_with_numbers(english)


## Each name in a comma-joined list (a realm's modifiers) translated on its own.
static func list_of(joined: String) -> String:
	var parts := joined.split(",")
	for index in parts.size():
		var name := parts[index].strip_edges()
		if name != "":
			parts[index] = parts[index].replace(name, of(name))
	return ",".join(parts)


func _translated_with_numbers(english: String) -> String:
	if _numbers == null:
		_numbers = RegEx.create_from_string("[0-9][0-9,.]*[0-9]|[0-9]")
	var matches := _numbers.search_all(english)
	if matches.is_empty():
		return english
	var template := ""
	var values := {}
	var at := 0
	for index in matches.size():
		var number: RegExMatch = matches[index]
		template += english.substr(at, number.get_start() - at) + "{%d}" % index
		values[str(index)] = number.get_string()
		at = number.get_end()
	template += english.substr(at)
	var found: Variant = _by_source.get(ContentTranslation.source_hash(template))
	return english if found == null else String(found).format(values)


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
