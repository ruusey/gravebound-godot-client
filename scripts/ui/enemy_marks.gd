class_name EnemyMarks
extends Control

## The small icons under an enemy for what can't be done to it: a shield while it can't
## be hurt, else one violet icon for each status it is immune to.
##
## A pack of immune minions used to stack word chips over every head. These are a row
## of 9 pixel icons under the body instead, collected each frame and drawn in one canvas
## item, as EnemyBars does. An invulnerable enemy shows the shield alone, since nothing
## can be put on it anyway.

const INVINCIBLE := 6
## Any status without an icon of its own.
const OTHER := -1
const GRID := 9
## Screen pixels an icon pixel takes.
const SCALE := 2.0
const SIDE := GRID * SCALE
const GAP := 2.0
## Below the body's square.
const DROP := 2.0
const NONE: Array[int] = []
const SHIELD_ONLY: Array[int] = [INVINCIBLE]

## One letter a pixel, see INKS; '.' is clear.
const ART := {
	INVINCIBLE: [
		"KKKKKKKKK",
		"K###ooooK",
		"K#W#ooooK",
		"K#W#ooooK",
		"K###ooooK",
		"K###ooooK",
		".K##oooK.",
		"..K#ooK..",
		"...KKK...",
	],
	# A bolt.
	2: [
		".KKKKKKK.",
		"KPPPWWPPK",
		"KPPWWPPPK",
		"KPWWPPPPK",
		"KPWWWWPPK",
		"KPPPWWPPK",
		"KPPWWPPPK",
		"KPPWPPPPK",
		".KKKKKKK.",
	],
	# A star.
	3: [
		".KKKKKKK.",
		"KPPPWPPPK",
		"KPPPWPPPK",
		"KWWWWWWWK",
		"KPWWWWWPK",
		"KPPWWWPPK",
		"KPWWPWWPK",
		"KPWPPPWPK",
		".KKKKKKK.",
	],
	# A spiral.
	11: [
		".KKKKKKK.",
		"KPWWWWPPK",
		"KWPPPPWPK",
		"KWPWWPPWK",
		"KWPWPWPWK",
		"KWPPPWPWK",
		"KPWWWPPWK",
		"KPPPPWWPK",
		".KKKKKKK.",
	],
	# An hourglass.
	15: [
		".KKKKKKK.",
		"KPWWWWWPK",
		"KPPWWWPPK",
		"KPPPWPPPK",
		"KPPPWPPPK",
		"KPPWPWPPK",
		"KPWPWPWPK",
		"KPWWWWWPK",
		".KKKKKKK.",
	],
	# Arrows pointing down.
	21: [
		".KKKKKKK.",
		"KWPPPPPWK",
		"KPWPPPWPK",
		"KPPWPWPPK",
		"KWPPWPPWK",
		"KPWPPPWPK",
		"KPPWPWPPK",
		"KPPPWPPPK",
		".KKKKKKK.",
	],
	# A cross.
	OTHER: [
		".KKKKKKK.",
		"KPPPPPPPK",
		"KPWPPPWPK",
		"KPPWPWPPK",
		"KPPPWPPPK",
		"KPPWPWPPK",
		"KPWPPPWPK",
		"KPPPPPPPK",
		".KKKKKKK.",
	],
}
const INKS := {
	"K": Color("120a1c"), "P": Color("8a34c4"), "W": Color("fff4ff"),
	"#": Color("7fd4ff"), "o": Color("3f8fe0"),
}

static var _textures := {}

var _icons: Array[Texture2D] = []
var _at := PackedVector2Array()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_preset(Control.PRESET_FULL_RECT)


## The icons an enemy earns, by status id.
static func of(effects: Array, immune: Array) -> Array[int]:
	for raw in effects:
		if int(raw) == INVINCIBLE:
			return SHIELD_ONLY
	if immune.is_empty():
		return NONE
	var marks: Array[int] = []
	for raw in immune:
		var id := int(raw)
		if id < 0:
			continue
		var mark: int = id if ART.has(id) else OTHER
		if not marks.has(mark):
			marks.append(mark)
	return marks


func begin() -> void:
	_icons.clear()
	_at.clear()


## A row under the enemy whose square on screen is `width` across from `at`.
func add(at: Vector2, width: float, marks: Array[int]) -> void:
	var span := marks.size() * (SIDE + GAP) - GAP
	var corner := (at + Vector2((width - span) * 0.5, width + DROP)).round()
	for mark in marks:
		_icons.append(texture_for(mark))
		_at.append(corner)
		corner.x += SIDE + GAP


func finish() -> void:
	queue_redraw()


func count() -> int:
	return _at.size()


static func texture_for(mark: int) -> Texture2D:
	if not _textures.has(mark):
		var rows: Array = ART[mark]
		var image := Image.create(GRID, GRID, false, Image.FORMAT_RGBA8)
		for y in GRID:
			for x in GRID:
				image.set_pixel(x, y, INKS.get(String(rows[y])[x], Color.TRANSPARENT))
		_textures[mark] = ImageTexture.create_from_image(image)
	return _textures[mark]


func _draw() -> void:
	for i in _at.size():
		draw_texture_rect(_icons[i], Rect2(_at[i], Vector2(SIDE, SIDE)), false)
