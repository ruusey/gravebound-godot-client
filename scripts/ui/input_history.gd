class_name InputHistory
extends RefCounted

## The last few lines a text field sent, newest first, for stepping back
## through with the arrow keys as a shell does. Stepping off the newest end
## returns the draft that was being typed when the stepping began.

const DEFAULT_CAPACITY := 10

var capacity := DEFAULT_CAPACITY
var _lines: Array[String] = []
## How far back the field is showing: -1 is the draft, 0 the newest line.
var _at := -1
var _draft := ""


func _init(size := DEFAULT_CAPACITY) -> void:
	capacity = maxi(1, size)


## Remembers a sent line. A repeat of the newest line is kept once.
func record(line: String) -> void:
	reset()
	if line.strip_edges() == "":
		return
	if not _lines.is_empty() and _lines[0] == line:
		return
	_lines.push_front(line)
	if _lines.size() > capacity:
		_lines.resize(capacity)


## The line one step further back, or `current` unchanged at the oldest.
## `current` is the field's text, kept as the draft when stepping starts.
func older(current: String) -> String:
	if _lines.is_empty():
		return current
	if _at == -1:
		_draft = current
	_at = mini(_at + 1, _lines.size() - 1)
	return _lines[_at]


## The line one step nearer now; past the newest, the draft.
func newer(current: String) -> String:
	if _at == -1:
		return current
	_at -= 1
	return _draft if _at == -1 else _lines[_at]


## Back to the draft end, as when the field opens or sends.
func reset() -> void:
	_at = -1
	_draft = ""


func size() -> int:
	return _lines.size()
