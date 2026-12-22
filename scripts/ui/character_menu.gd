class_name CharacterMenu
extends MenuButton

## The picked character's "..." menu on the character screen.

signal copy_requested()
signal open_requested()

const COPY := 0
const OPEN := 1


func _ready() -> void:
	text = "..."
	tooltip_text = "More"
	flat = false
	get_popup().add_item("Copy build link", COPY)
	get_popup().add_item("Open build page", OPEN)
	get_popup().id_pressed.connect(func(id: int) -> void:
		if id == COPY:
			copy_requested.emit()
		elif id == OPEN:
			open_requested.emit())
	TouchSize.grow(self)
