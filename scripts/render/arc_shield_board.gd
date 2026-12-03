class_name ArcShieldBoard
extends Node2D

## One standing arc shield's pane, unrolled flat, drawn into its own viewport
## and wrapped round the arc as a curved wall by ArcShieldBoards.

## The pane's size, in world px: the arc's length by its height.
var size := Vector2.ZERO
var now := 0
var seed := 0


func _draw() -> void:
	if size != Vector2.ZERO:
		ArcShield.pane(self, size, now, seed)
