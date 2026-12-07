class_name CosmeticEffectLayer
extends Node2D

## One side of the players' Auras (CosmeticEffects): the half drawn under the bodies, or the
## half over them. WorldRenderer places one of each around the entity layer.

var effects: CosmeticEffects
var under := false
var drawn := 0


func _draw() -> void:
	drawn = 0 if effects == null or effects.content == null else effects.draw(self, under, ViewRect.of(self))
