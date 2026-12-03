class_name ChatInput
extends LineEdit

## The line the player types into, shown only while they are typing.
##
## The web client's gestures: Enter sends what is there and closes, Enter on
## an empty line just closes, Escape discards and closes, and losing focus
## -- a click on the world -- closes too. While it is open every polled key
## belongs to it; Screens.captures_keyboard is how the input tickers know.
## Up and Down step through the last lines sent (messages and commands alike).

signal sent(text: String)

const PLACEHOLDER := "say something -- Enter sends, Esc closes, Up for history"

var history := InputHistory.new()


func _ready() -> void:
	visible = false
	placeholder_text = PLACEHOLDER
	text_submitted.connect(_on_submitted)
	gui_input.connect(_on_gui_input)
	focus_exited.connect(close)


## `prefill` seeds the line (e.g. "/" so typing slash opens straight into a command)
## with the caret placed after it.
func open(prefill: String = "") -> void:
	history.reset()
	visible = true
	grab_focus()
	if prefill != "":
		text = prefill
		caret_column = text.length()


## Hiding releases focus, which calls back in here; the guard makes that a
## no-op rather than a loop.
func close() -> void:
	if not visible:
		return
	text = ""
	visible = false


func is_open() -> bool:
	return visible


func _on_submitted(line: String) -> void:
	if line.strip_edges() != "":
		history.record(line)
		sent.emit(line)
	close()


func _on_gui_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed):
		return
	match event.keycode:
		KEY_ESCAPE:
			accept_event()
			close()
		KEY_UP:
			accept_event()
			_show(history.older(text))
		KEY_DOWN:
			accept_event()
			_show(history.newer(text))


func _show(line: String) -> void:
	text = line
	caret_column = text.length()
