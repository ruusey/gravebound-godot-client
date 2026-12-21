class_name ChatItemLinks
extends RefCounted

## The items a chat message mentions, so its row can draw each with its sprite.
##
## A full item name anywhere in the message counts, in any case, as a whole word, in
## English or the player's language; so does a name or an item id in brackets, "[300]".
## A bare number is left as text, so "300 fame" stays words. split() cuts the message into
## {"text": ...} and {"item_id": ...} pieces in order. The name index is built from the
## content on first use and again whenever the item table grows.

const MIN_NAME := 3
const MAX_ID_DIGITS := 6

var content: GameData
var _pattern: RegEx
var _by_name := {}
var _indexed := -1


func _init(game_data: GameData) -> void:
	content = game_data


func split(message: String) -> Array:
	_index()
	if _pattern == null or message == "":
		return [{"text": message}]
	var out: Array = []
	var at := 0
	for found in _pattern.search_all(message):
		var item_id := _item_of(found)
		if item_id < 0:
			continue
		if found.get_start() > at:
			out.append({"text": message.substr(at, found.get_start() - at)})
		out.append({"item_id": item_id})
		at = found.get_end()
	if at < message.length():
		out.append({"text": message.substr(at)})
	return out


## What a found item reads as: its name in the player's language.
func name_of(item_id: int) -> String:
	return ServerText.of(content.item_name(item_id))


func _item_of(found: RegExMatch) -> int:
	if found.get_string(1) != "":
		var item_id := int(found.get_string(1))
		return item_id if String(content.item_definition(item_id).get("name", "")).strip_edges() != "" else -1
	var name := found.get_string(2) if found.get_string(2) != "" else found.get_string(3)
	return int(_by_name.get(name.strip_edges().to_lower(), -1))


func _index() -> void:
	if content == null or content.library.items.size() == _indexed:
		return
	_indexed = content.library.items.size()
	_by_name.clear()
	for item_id in content.library.items:
		var english := String(content.library.items[item_id].get("name", "")).strip_edges()
		for name in [english, ServerText.of(english).strip_edges()]:
			if name.length() >= MIN_NAME:
				_by_name[name.to_lower()] = int(item_id)
	if _by_name.is_empty():
		_pattern = null
		return
	# Longest first, so "Greater Health Potion" wins over "Health Potion".
	var names: Array = _by_name.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length())
	var alternatives := PackedStringArray()
	for name in names:
		alternatives.append(_escaped(name))
	_pattern = RegEx.new()
	_pattern.compile("(?i)\\[(\\d{1,%d})\\]|\\[([^\\[\\]]{%d,80})\\]|(?<![\\p{L}\\p{N}_])(%s)(?![\\p{L}\\p{N}_])"
		% [MAX_ID_DIGITS, MIN_NAME, "|".join(alternatives)])


static func _escaped(text: String) -> String:
	var out := ""
	for character in text:
		if "\\.^$|?*+()[]{}/-#".contains(character):
			out += "\\"
		out += character
	return out
