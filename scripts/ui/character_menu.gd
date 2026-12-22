class_name CharacterMenu
extends MenuButton

## The picked character's "..." menu on the character screen.

signal share_requested()

const SHARE := 0


func _ready() -> void:
	text = "..."
	tooltip_text = "More"
	flat = false
	get_popup().add_item("Share character build", SHARE)
	get_popup().id_pressed.connect(func(id: int) -> void:
		if id == SHARE:
			share_requested.emit())
	TouchSize.grow(self)
