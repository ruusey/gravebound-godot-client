class_name FloatingLabels
extends RefCounted

## The labels pinned to the world that belong to no character: portal
## captions, and the combat numbers that float off a hit.
##
## Pooled Labels under the overlay's root -- captions by portal id, numbers
## by slot, as the web client's `_damageTextSlots` -- placed on whole screen
## pixels. The numbers have a layer of their own over the captions and over
## every tag made before this, so a head of status chips never hides one. A number is centred on the hit, fading and shrinking as it goes,
## which is what both references do: alpha from the life left, scale
## 0.8 + 0.4 of it.

const DAMAGE_SIZE := 24
const CAPTION_SIZE := 14

var captions := 0
var texts := 0
var tile_captions := 0

var _captions: ControlPool
var _graves: ControlPool
var _tile_captions: ControlPool
var _numbers: ControlPool


## Screen pixels between a caption and what it names.
const CAPTION_GAP := 4.0


## Screen pixels a one-line caption takes under what it names, gap included:
## what a grave's item grid steps down to clear its name.
static func caption_room() -> float:
	return CAPTION_GAP + ThemeDB.fallback_font.get_height(CAPTION_SIZE)

func _init(root: Control) -> void:
	var captions_layer := EntityOverlay.screen_layer()
	root.add_child(captions_layer)
	var numbers_layer := EntityOverlay.screen_layer()
	root.add_child(numbers_layer)
	_captions = ControlPool.new(captions_layer, func() -> Control: return _label(TagStyles.caption_label()))
	_graves = ControlPool.new(captions_layer, func() -> Control: return _label(TagStyles.caption_label()))
	_tile_captions = ControlPool.new(captions_layer, func() -> Control: return _label(TagStyles.caption_label()))
	_numbers = ControlPool.new(numbers_layer, func() -> Control: return _label(TagStyles.damage_label()), true)


## `over` places a number (its text entry -> screen point, or null behind the
## camera), `ground` the captions under portals and tiles (world point -> screen
## point) and `hang` a grave's caption under its art (world point, drop -> screen
## point), each in place of to_screen when given (the 2.5D view). `clear` moves a
## number's screen centre (its text entry, centre, half width -> centre) off what
## it would cover, in either view.
func show_all(state: RealmState, content: GameData, to_screen: Transform2D, view: Rect2,
		over := Callable(), ground := Callable(), hang := Callable(), clear := Callable()) -> void:
	captions = 0
	texts = 0
	tile_captions = 0
	if state != null:
		_show_captions(state, to_screen, view, ground)
		_show_graves(state, content, to_screen, view, hang)
		_show_tile_labels(state, to_screen, view, ground)
		_show_numbers(state, to_screen, view, over, clear)
	_captions.sweep()
	_graves.sweep()
	_tile_captions.sweep()
	_numbers.sweep()


static func number_scale(fade: float) -> float:
	return 0.8 + 0.4 * fade


## What a portal leads to, under it: the realm's name and its badge, and
## for the one you are standing on the web client's whole card, boxed.
## targetLabel is empty on a portal with no realm behind it (the vault, an
## exit), and those get no caption at all.
func _show_captions(state: RealmState, to_screen: Transform2D, view: Rect2, ground: Callable) -> void:
	for id in state.entities.portals:
		var portal: Dictionary = state.entities.portals[id]
		var position := state.entities.render_position(portal)
		var focused := state.local.is_present() and PortalCard.focused(position, state.local.render_centre())
		var caption := PortalCard.card(portal) if focused else PortalCard.caption(portal)
		if caption == "" or not view.has_point(position):
			continue
		var under: Variant = _under(to_screen, ground, position)
		if under == null:
			continue
		var label: Label = _captions.acquire(id)
		# Each of these re-lays the label out when set, so only a change is set.
		if label.text != caption:
			label.text = caption
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var colour := PortalCard.colour(portal)
		if label.label_settings.font_color != colour:
			label.label_settings.font_color = colour
		if focused != label.has_theme_stylebox_override("normal"):
			if focused:
				label.add_theme_stylebox_override("normal", PortalCard.box())
			else:
				label.remove_theme_stylebox_override("normal")
		label.reset_size()
		label.position = Vector2(under.x - label.size.x * 0.5, under.y).round()
		captions += 1


## Under a grave's art (however large the table draws it), who fell there;
## standing on it, the whole card, boxed as a portal's is.
func _show_graves(state: RealmState, content: GameData, to_screen: Transform2D, view: Rect2,
		hang: Callable) -> void:
	var now := GraveCard.now_ms()
	for id in state.entities.containers:
		var bag: Dictionary = state.entities.containers[id]
		var grave: Dictionary = bag.get("grave", {})
		if grave.is_empty():
			continue
		var position := state.entities.render_position(bag)
		if not view.has_point(position):
			continue
		var drop := LootArt.drop(content, bag)
		var under: Variant = LootPreviews.anchor(to_screen, position, drop) + Vector2(0.0, CAPTION_GAP)
		if hang.is_valid():
			var half := float(GameConstants.TILE_SIZE) / 2.0
			under = hang.call(position + Vector2(half, half), drop)
			if not under is Vector2:
				continue
			under += Vector2(0.0, CAPTION_GAP)
		var focused := state.local.is_present() and PortalCard.focused(position, state.local.render_centre())
		var text := GraveCard.card(grave, content, now) if focused else GraveCard.caption(grave)
		var label: Label = _graves.acquire(id)
		if label.text != text:
			label.text = text
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if label.label_settings.font_color != GraveCard.COLOUR:
			label.label_settings.font_color = GraveCard.COLOUR
		if focused != label.has_theme_stylebox_override("normal"):
			if focused:
				label.add_theme_stylebox_override("normal", PortalCard.box())
			else:
				label.remove_theme_stylebox_override("normal")
		label.reset_size()
		label.position = Vector2(under.x - label.size.x * 0.5, under.y).round()
		captions += 1


## The caption floated under an interactive tile (its `label`), like a portal's.
func _show_tile_labels(state: RealmState, to_screen: Transform2D, view: Rect2,
		ground: Callable) -> void:
	if state.tiles == null:
		return
	var size := float(GameConstants.TILE_SIZE)
	var tile := Vector2(size, size)
	for cell: Vector2i in state.tiles.captions:
		var topleft := Vector2(cell) * size
		if not view.intersects(Rect2(topleft, tile)):
			continue
		var under: Variant = _under(to_screen, ground, topleft)
		if under == null:
			continue
		var text: String = state.tiles.captions[cell]
		var label: Label = _tile_captions.acquire(cell.y * 100003 + cell.x)
		if label.text != text:
			label.text = text
			label.reset_size()
		label.position = Vector2(under.x - label.size.x * 0.5, under.y).round()
		tile_captions += 1


## Where a caption's top-centre goes under the tile-sized thing at world_topleft: its
## bottom edge flat, or in 2.5D just below the ground point its sprite stands on.
## Null when that point is behind the camera.
static func _under(to_screen: Transform2D, ground: Callable, world_topleft: Vector2) -> Variant:
	var tile := float(GameConstants.TILE_SIZE)
	if not ground.is_valid():
		var at := EntityOverlay.screen(to_screen, world_topleft)
		var screen_tile := tile * to_screen.get_scale().x
		return Vector2(at.x + screen_tile * 0.5, at.y + screen_tile + CAPTION_GAP)
	var feet: Variant = ground.call(world_topleft + Vector2(tile, tile) * 0.5)
	if not feet is Vector2:
		return null
	return feet + Vector2(0.0, CAPTION_GAP)


func _show_numbers(state: RealmState, to_screen: Transform2D, view: Rect2, over: Callable,
		clear: Callable) -> void:
	if not state.settings.is_on("show_damage_numbers"):
		return
	for text in state.texts.texts:
		var at := DamageText.render_position(text)
		if not view.has_point(at):
			continue
		var on_screen: Variant = over.call(text) if over.is_valid() else EntityOverlay.screen(to_screen, at)
		if not on_screen is Vector2:
			continue
		# Pooled by the number's own id, so a label keeps its text (and its shaped
		# glyphs) for its whole rise rather than taking the next one's as others expire.
		var label: Label = _numbers.acquire(int(text.get("id", 0)))
		var shown: String = text["text"]
		if label.text != shown:
			label.text = shown
			label.reset_size()
		var fade := DamageText.alpha_of(text)
		label.modulate = Color(text["colour"], fade)
		label.pivot_offset = label.size * 0.5
		label.scale = Vector2.ONE * number_scale(fade)
		var centre: Vector2 = on_screen
		if clear.is_valid():
			centre = clear.call(text, centre, label.size.x * 0.5 * label.scale.x)
		label.position = (centre - label.size * 0.5).round()
		texts += 1


static func _label(style: LabelSettings) -> Label:
	var label := Label.new()
	label.label_settings = style
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
