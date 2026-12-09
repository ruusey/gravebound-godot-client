class_name ContentTranslation
extends RefCounted

## Puts one language's translation of the game data over the English in ContentLibrary.
##
## The data service keeps translations-<code>.json: entries keyed "file:id:path"
## ("game-items.json:3943:description"), each {source, text}, where source is the
## first 10 hex digits of the SHA-1 of the English it was translated from. An
## entry whose English has changed since is skipped, so edited English shows
## until it is translated again. The English is remembered, so switching to
## another language, or back to English, needs no reload.

const HASH_LENGTH := 10
## Content read outside ContentLibrary.SOURCES: file -> [library table, id field].
const EXTRA_TABLES := {
	"dungeons.json": ["dungeons", "dungeonId"],
	"terrains.json": ["terrains", "terrainId"],
}

## key -> [container, field, English]; the container is the Dictionary or Array holding it.
var _originals := {}


static func catalog_file(code: String) -> String:
	return "translations-%s.json" % code


## The hash an entry's source has to equal for it to still fit `english`.
static func source_hash(english: String) -> String:
	return english.sha1_text().left(HASH_LENGTH)


## Restores the English, then puts `entries` over it. Returns how many texts changed.
func apply(library: ContentLibrary, entries: Dictionary) -> int:
	reset()
	for key in entries:
		var entry: Variant = entries[key]
		if not entry is Dictionary:
			continue
		var slot := _slot(library, String(key))
		if slot.is_empty():
			continue
		var english := String(slot[0][slot[1]])
		if source_hash(english) != String(entry.get("source", "")):
			continue
		_originals[key] = [slot[0], slot[1], english]
		slot[0][slot[1]] = String(entry.get("text", english))
	return _originals.size()


func reset() -> void:
	for key in _originals:
		var original: Array = _originals[key]
		original[0][original[1]] = original[2]
	_originals.clear()


## The container and field a key names, or [] when it names nothing this client loads.
static func _slot(library: ContentLibrary, key: String) -> Array:
	var parts := key.split(":", true, 2)
	if parts.size() != 3:
		return []
	var table_of: Variant = ContentLibrary.SOURCES.get(parts[0], EXTRA_TABLES.get(parts[0]))
	if table_of == null or not parts[1].is_valid_int():
		return []
	var table: Dictionary = library.get(table_of[0])
	var node: Variant = table.get(int(parts[1]))
	var steps := parts[2].split(".")
	for index in steps.size():
		var step := steps[index]
		var last := index == steps.size() - 1
		if node is Dictionary and node.has(step):
			if last:
				return [node, step] if node[step] is String else []
			node = node[step]
		elif node is Array and step.is_valid_int() and int(step) >= 0 and int(step) < node.size():
			if last:
				return [node, int(step)] if node[int(step)] is String else []
			node = node[int(step)]
		else:
			return []
	return []
