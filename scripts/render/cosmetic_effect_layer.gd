class_name CosmeticEffectLayer
extends Node2D

## The players' Auras (CosmeticEffects), drawn under the bodies: whole in the flat view, or
## only what lies on the ground (`ground_only`) on the 2.5D floor, where AuraBoards stands
## the rest up.

var effects: CosmeticEffects
var ground_only := false
var drawn := 0


func _draw() -> void:
	if effects == null or effects.content == null:
		drawn = 0
	elif ground_only:
		drawn = effects.draw_ground(self, ViewRect.of(self))
	else:
		drawn = effects.draw(self, ViewRect.of(self))
