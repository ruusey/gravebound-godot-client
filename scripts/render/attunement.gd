class_name Attunement
extends RefCounted

## Coloured light: an enemy shot flagged with a colour passes through a player attuned
## to it (the server's Attunement.java), and is drawn as a ghost for that player.

const ROSE := 52
const AZURE := 53
## How solid a shot that cannot hurt you is drawn.
const GHOST := 0.3


## The flag bits of the shots that spare a player with these effects; 0 for none.
static func spared_bits(effects: Array) -> int:
	var bits := 0
	if effects.has(ROSE):
		bits |= 1 << ProjectileKind.ROSE_LIGHT
	if effects.has(AZURE):
		bits |= 1 << ProjectileKind.AZURE_LIGHT
	return bits
