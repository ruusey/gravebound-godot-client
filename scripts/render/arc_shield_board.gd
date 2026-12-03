class_name ArcShieldBoard
extends Node2D

## One standing arc shield's canvas in the 2.5D view, drawn into its own
## viewport and shown on a camera-facing sprite by ArcShieldBoards.

## How far the curtain reaches left and right of its middle, in world px.
var extent := Vector2.ZERO
var now := 0


func _draw() -> void:
	if extent != Vector2.ZERO:
		ArcShield.raised(self, extent, now)
