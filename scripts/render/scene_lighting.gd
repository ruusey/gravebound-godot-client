class_name SceneLighting
extends Node2D

## Smooth light over pixel-art tiles: an ambient across the world canvas and a
## light at each glowing tile near the player. Which tiles glow, and in what colour
## and reach, is data -- a tile's data.light in tiles.json -- not a guess from its
## name. Every glow is drawn into one screen-sized light layer, never handed to
## Godot as a Light2D, so no ground chunk can cut one off at its border. The player
## carries no light of their own (they don't emit) -- a lantern item may add one later.
##
## The UI sits on its own CanvasLayers, so none of it is darkened. Governed by
## the "lighting" graphics setting (Options > Graphics, or F3), on by default, and
## scaled by the Graphics tab's Lighting sliders (GameSettings.FLAT_LEVELS).

## Overworld/hub ambient: a daylit scene reads on its own, so this stays high and
## the tile lights are warm ACCENTS over it, not the only illumination. A dark base
## with bright pools reads as a cave -- wrong for a town. Dungeons get the drama via
## DUNGEON_DARKEN. Slight cool tint so the warm candles pop against it.
const AMBIENT := Color(0.86, 0.87, 0.94)
## How much a (non-vault) dungeon drops the ambient below the overworld -- this is
## where real darkness and light-pool contrast belong, not the hub.
const DUNGEON_DARKEN := 0.375
## Additive over the darkened world; a candle reads as a warm pool without
## blowing out the tiles around it.
const TILE_LIGHT_ENERGY := 1.0
## Projectiles whose group carries a data.light get a travelling glow; a small
## pool follows the nearest of them, coloured and sized from that data.
const MAX_BULLET_LIGHTS := 20
## Which bullets carry the travelling lights is re-picked every this many frames;
## in between, the picked ones' lights only follow them.
const BULLET_LIGHT_RESELECT := 4
const BULLET_LIGHT_ENERGY := 1.6
## Enemy types whose data.light carries a glow (e.g. cult effigies) get a travelling
## light each, up to this many of the ones in view. Few enemies glow, so they're placed
## in iteration order rather than nearest-sorted like the bullets.
const MAX_ENEMY_LIGHTS := 12
## Lights from players' Auras (cosmetic effects with a "light" layer), the local player's first.
const MAX_AURA_LIGHTS := 6
const ENEMY_LIGHT_ENERGY := 1.5
const MAX_TILE_LIGHTS := 24
## Lava/water glow reaches farther but dimmer. The pooled tile light sat right on the
## liquid shader's own moving highlights and blew out its bright sine-wave spots up
## close; spreading the light over a wider radius at lower energy softens that overlap.
## Only lava tiles carry a data.light, so this is the lava glow and its bloom.
const LIQUID_GLOW_RANGE_MUL := 1.5
const LIQUID_GLOW_ENERGY_MUL := 0.57
## The bloom's glow intensity at a Bloom intensity slider of 100%.
const BLOOM_INTENSITY := 0.7
## Every light is drawn into a screen-sized light layer instead of going to Godot as
## a Light2D, which it hands to every ground chunk separately and which cut a glow
## off at a chunk border (desktop's wall-shadow tile lights did). The ground, liquids
## and bodies add the
## layer per pixel (scene_light.gdshaderinc). It renders at 1/this of the screen;
## the glows are soft, so that costs nothing to look at.
const LIGHT_LAYER_DOWNSCALE := 2.0
## A colour drawn into the layer is clamped to 1, so each glow goes in over this and
## the shader scales the sum back up (scene_light_range); the layer's floats keep the
## overlaps exact. Covers the brightest light over the darkest dungeon ambient.
const LIGHT_LAYER_RANGE := 8.0
## Tiles do not move, so the view is rescanned every Nth frame, not every frame.
const SCAN_EVERY := 20
## Re-pick the glowing tiles the moment the player has moved this far (px), not only on
## the fixed cadence -- walking through a dense emitter field (a lava lake) otherwise
## only updates the lit set ~3x/sec and the glow steps instead of flowing.
const RESCAN_MOVE_SQ := 36.0

var _state: RealmState
## Set by Main: the layers that take the light layer.
var world: WorldRenderer
## Set by Main: a tile's light comes up with its tile as it dissolves in.
var reveal: TerrainReveal
var _content: GameData
var _ambient := CanvasModulate.new()
## A viewport glow that blooms only what the HDR 2D buffer lets exceed 1.0 -- the
## additive light pools -- so the candles/torches/glowing shots halo while the
## pixel art under the ambient stays crisp. Held off (environment null) until the
## lighting is live AND the bloom setting is on. (The 3D view runs its own
## glow-less environment on purpose -- full-screen glow hazed its effects.)
var _world_env := WorldEnvironment.new()
var _glow: Environment
var _bloom_active := false
var _pool: Array[PointLight2D] = []
var _bullet_lights: Array[PointLight2D] = []
var _enemy_lights: Array[PointLight2D] = []
var _enemy_lights_shown := 0
var _aura_lights: Array[PointLight2D] = []
var _aura_lights_shown := 0
## enemy id -> its resolved data.light ({} for none), parsed once.
var _enemy_light_by_id := {}
var _enemy_energy := ENEMY_LIGHT_ENERGY
## The light layer: its viewport, the one canvas item every glow is drawn into, the
## additive blend it draws with, and whether the world is reading it.
var _layer := SubViewport.new()
var _layer_item: RID
var _layer_blend := CanvasItemMaterial.new()
var _layer_on := false
var _glow_texture: GradientTexture2D
## Every pooled light, walked when the layer is drawn.
var _all_lights: Array[PointLight2D] = []
## The nearest light-emitting bullets this frame, nearest first.
var _near_distance := PackedFloat32Array()
var _near_at := PackedVector2Array()
var _near_light: Array = []
var _near_id := PackedInt64Array()
var _bullet_light_frame := 0
var _bullet_lights_shown := 0
## group id -> its resolved data.light ({} for none).
var _bullet_light_by_group := {}
var _emitters := {}   # GameData.light_emitters(): tile id -> {color, radius, flickers}
var _frames := 0
## Player position at the last tile-light rescan, so a move past RESCAN_MOVE_SQ re-picks
## the lit set immediately for smooth glow while walking.
var _last_scan_centre := Vector2(INF, INF)
var _time := 0.0
## Whether the ambient is currently dimmed for a dungeon, so it only re-sets the
## CanvasModulate colour when that changes rather than every frame.
var _dungeon_dark := false
## The Scene brightness and Bloom intensity levels last applied.
var _brightness := 1.0
var _bloom_level := 1.0
## Native runs the glows slightly brighter than web.
var _web := OS.has_feature("web")
var _tile_energy := TILE_LIGHT_ENERGY
var _bullet_energy := BULLET_LIGHT_ENERGY
## The 2D scan already covers the whole viewport; this is how many of the emitters
## in it get a light. Native lights them all; web keeps the tighter cap.
var _max_tile_lights := MAX_TILE_LIGHTS if OS.has_feature("web") else 64
## Native ambient runs 10% brighter (overworld and dungeon alike) than web.
var _ambient_mul := 1.0 if OS.has_feature("web") else 1.1
## Forward+ (the desktop app) draws HDR 2D in linear colour and converts every colour
## drawn from sRGB first, which shrank the layer's small values to a tenth: its glows
## barely showed on desktop. Compatibility (web) draws in sRGB and converts nothing.
var _linear_2d := RenderingServer.get_current_rendering_method() != "gl_compatibility"


func setup(state: RealmState, content: GameData) -> void:
	_state = state
	_content = content
	_ambient.color = _ambient_color(false)
	add_child(_ambient)
	_glow = _glow_environment()
	add_child(_world_env)
	var glow_mul := 1.0 if _web else 1.134
	_tile_energy = TILE_LIGHT_ENERGY * glow_mul
	_bullet_energy = BULLET_LIGHT_ENERGY * glow_mul
	_enemy_energy = ENEMY_LIGHT_ENERGY * glow_mul
	var glow := _soft_texture()
	_glow_texture = glow
	_build_light_layer()
	for i in _max_tile_lights:
		var light := PointLight2D.new()
		_light(light, glow, _tile_energy)
		_pool.append(light)
	for i in MAX_BULLET_LIGHTS:
		var light := PointLight2D.new()
		_light(light, glow, _bullet_energy)
		_bullet_lights.append(light)
	for i in MAX_ENEMY_LIGHTS:
		var light := PointLight2D.new()
		_light(light, glow, _enemy_energy)
		_enemy_lights.append(light)
	_all_lights.append_array(_pool)
	_all_lights.append_array(_bullet_lights)
	for i in MAX_AURA_LIGHTS:
		var light := PointLight2D.new()
		_light(light, glow, _enemy_energy)
		_aura_lights.append(light)
	_all_lights.append_array(_enemy_lights)
	_all_lights.append_array(_aura_lights)
	_near_distance.resize(MAX_BULLET_LIGHTS)
	_near_at.resize(MAX_BULLET_LIGHTS)
	_near_light.resize(MAX_BULLET_LIGHTS)
	_near_id.resize(MAX_BULLET_LIGHTS)


## A pooled light, added as a child, hidden until placed. It is never enabled: it only
## holds where and how a glow is drawn into the light layer.
func _light(light: PointLight2D, glow: GradientTexture2D, energy: float) -> void:
	light.texture = glow
	light.energy = energy
	light.enabled = false
	light.visible = false
	add_child(light)


func _process(delta: float) -> void:
	var live := _state != null and _state.settings.is_on("lighting") \
		and _state.local != null and _state.tiles.width > 0
	if _layer_on != live:
		_set_light_layer(live)
	if _ambient.visible != live:
		_ambient.visible = live
		for light in _pool:
			light.visible = false
		for light in _bullet_lights:
			light.visible = false
		_bullet_lights_shown = 0
		for light in _enemy_lights:
			light.visible = false
		_enemy_lights_shown = 0
		for light in _aura_lights:
			light.visible = false
		_aura_lights_shown = 0
		_frames = 0
	if not live:
		_set_bloom(false)
		return
	_set_bloom(_state.settings.is_on("bloom"))
	# Dungeons (not the vault) read a third darker than the overworld.
	var dark := _in_dungeon()
	var brightness := _state.settings.level("scene_brightness")
	if dark != _dungeon_dark or brightness != _brightness:
		_dungeon_dark = dark
		_brightness = brightness
		_ambient.color = _ambient_color(dark)
	var bloom_level := _state.settings.level("bloom_intensity")
	if bloom_level != _bloom_level:
		_bloom_level = bloom_level
		_glow.glow_intensity = BLOOM_INTENSITY * bloom_level
	_time += delta
	# Rescan on the fixed cadence OR as soon as the player moves enough that the nearest
	# lit tiles would change, so the glow flows while walking instead of stepping ~3x/sec.
	var scan_centre := _state.local.render_centre()
	if _frames % SCAN_EVERY == 0 or scan_centre.distance_squared_to(_last_scan_centre) > RESCAN_MOVE_SQ:
		_rescan()
		_last_scan_centre = scan_centre
	_frames += 1
	var fading := reveal != null and reveal.is_fading()
	var tile_level := _state.settings.level("tile_glow")
	for i in _pool.size():
		var light := _pool[i]
		if not light.visible:
			continue
		var energy := float(light.get_meta("energy_base", _tile_energy)) * tile_level
		if light.get_meta("flickers", false):
			energy *= 1.0 + 0.12 * sin(_time * 9.0 + i * 1.7) + 0.06 * sin(_time * 23.0 + i)
		if fading:
			energy *= reveal.shown(light.get_meta("cell", Vector2i.ZERO))
		if light.energy != energy:
			light.energy = energy
	# Bullets move every frame, so this is not on the tile scan's cadence.
	_place_bullet_lights()
	_place_enemy_lights()
	_place_aura_lights()
	_draw_light_layer()


## The light layer's viewport and canvas item; its camera follows the world's in
## _follow_camera, just before each frame draws.
func _build_light_layer() -> void:
	_layer.use_hdr_2d = true
	_layer.disable_3d = true
	_layer.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_layer)
	_layer_blend.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_layer_item = RenderingServer.canvas_item_create()
	RenderingServer.canvas_item_set_parent(_layer_item, _layer.find_world_2d().canvas)
	RenderingServer.canvas_item_set_material(_layer_item, _layer_blend.get_rid())
	RenderingServer.frame_pre_draw.connect(_follow_camera)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _layer_item.is_valid():
		RenderingServer.free_rid(_layer_item)
	# The light layer is its own viewport and renders whether or not this node runs,
	# so a disabled SceneLighting (the hidden login backdrop's) must stop it too.
	elif what == NOTIFICATION_DISABLED or what == NOTIFICATION_ENABLED:
		var live := _layer_on and can_process()
		_layer.render_target_update_mode = SubViewport.UPDATE_ALWAYS if live else SubViewport.UPDATE_DISABLED


## The layer renders and the world reads it only while lighting is live.
func _set_light_layer(on: bool) -> void:
	_layer_on = on
	var live := on and can_process()
	_layer.render_target_update_mode = SubViewport.UPDATE_ALWAYS if live else SubViewport.UPDATE_DISABLED
	if world != null:
		world.set_scene_light(_layer.get_texture() if on else null)


## Every shown light, as its glow texture added over black. Each is
## divided by the ambient, since the world multiplies the ambient in after adding it,
## and by LIGHT_LAYER_RANGE.
func _draw_light_layer() -> void:
	RenderingServer.canvas_item_clear(_layer_item)
	var ambient := (_ambient.color.srgb_to_linear() if _linear_2d else _ambient.color) * LIGHT_LAYER_RANGE
	var glow := _glow_texture.get_rid()
	var side := float(_glow_texture.width)
	for light in _all_lights:
		if not light.visible:
			continue
		var span := side * light.texture_scale
		var tint := (light.color.srgb_to_linear() if _linear_2d else light.color) * light.energy
		var shade := Color(tint.r / ambient.r, tint.g / ambient.g, tint.b / ambient.b, 1.0)
		# In linear 2D the engine converts this from sRGB, so it goes in converted the other way.
		RenderingServer.canvas_item_add_texture_rect(_layer_item,
			Rect2(light.global_position - Vector2(span, span) * 0.5, Vector2(span, span)), glow, false,
			shade.linear_to_srgb() if _linear_2d else shade)


## Frames the layer on the screen exactly as the world is, at its downscale, once the
## camera has moved for this frame.
func _follow_camera() -> void:
	if not _layer_on or not can_process():
		return
	var screen := get_viewport_rect().size
	var size := Vector2i((screen / LIGHT_LAYER_DOWNSCALE).ceil())
	if _layer.size != size:
		_layer.size = size
	_layer.canvas_transform = Transform2D(0.0, Vector2(size) / screen, 0.0, Vector2.ZERO) \
		* get_canvas_transform()


## The nearest light-emitting bullets in flight, one travelling light each,
## coloured and sized from the projectile group's data.light. The nearest
## MAX_BULLET_LIGHTS are kept in a small sorted insertion list as the bullets
## are walked, rather than collecting and sorting every glowing bullet.
func _place_bullet_lights() -> void:
	# Opt-out sub-toggle of Dynamic lighting: skip the travelling bullet glows (and
	# their per-frame scan) when the player turns projectile lighting off.
	if not _state.settings.is_on("projectile_lighting"):
		if _bullet_lights_shown > 0:
			for light in _bullet_lights:
				light.visible = false
			_bullet_lights_shown = 0
		return
	_bullet_light_frame += 1
	if _bullet_light_frame % BULLET_LIGHT_RESELECT != 0:
		_follow_bullet_lights()
		return
	# A bullet we don't draw must not cast light either -- another player's shot
	# with "show other players' bullets" off, or one hidden by Blind.
	var visibility := BulletVisibility.of(_state)
	var centre := _state.local.render_centre()
	var found := 0
	var limit := _bullet_lights.size()
	for bullet: Projectile in _state.projectiles.bullets.values():
		var group_id := bullet.group_id
		var light_def: Variant = _bullet_light_by_group.get(group_id)
		if light_def == null:
			# Resolved once per group (colour hex parsed there), not per bullet per frame.
			light_def = _content.projectile_light_resolved(group_id)
			_bullet_light_by_group[group_id] = light_def
		if light_def.is_empty() or (visibility.any and visibility.hides(bullet)):
			continue
		var half := bullet.size * 0.5
		var at := bullet.pos + Vector2(half, half)
		var distance := at.distance_squared_to(centre)
		if found == limit and distance >= _near_distance[limit - 1]:
			continue
		var slot := mini(found, limit - 1)
		while slot > 0 and _near_distance[slot - 1] > distance:
			_near_distance[slot] = _near_distance[slot - 1]
			_near_at[slot] = _near_at[slot - 1]
			_near_light[slot] = _near_light[slot - 1]
			_near_id[slot] = _near_id[slot - 1]
			slot -= 1
		_near_distance[slot] = distance
		_near_at[slot] = at
		_near_light[slot] = light_def
		_near_id[slot] = bullet.id
		found = mini(found + 1, limit)
	var energy := _bullet_energy * _state.settings.level("projectile_glow")
	for i in limit:
		var light := _bullet_lights[i]
		var shown := i < found
		if light.visible != shown:
			light.visible = shown
		if shown:
			var light_def: Dictionary = _near_light[i]
			light.position = _near_at[i]
			light.energy = energy
			light.color = light_def["color"]
			light.texture_scale = _scale_for(light_def["radius"])
	_bullet_lights_shown = found


## Between reselections the chosen bullets' lights just follow them, and a light
## whose bullet is gone goes out.
func _follow_bullet_lights() -> void:
	var bullets: Dictionary = _state.projectiles.bullets
	for i in _bullet_lights_shown:
		var light := _bullet_lights[i]
		var bullet: Projectile = bullets.get(_near_id[i])
		if bullet == null:
			if light.visible:
				light.visible = false
			continue
		var half := bullet.size * 0.5
		light.position = bullet.pos + Vector2(half, half)


## Enemy types whose data.light carries a glow get a travelling light each (the cult
## effigies, say). Few enemies glow, so the ones in view are lit in iteration order up
## to the pool cap rather than nearest-sorted like the bullets.
func _place_enemy_lights() -> void:
	var view := ViewRect.of(self)
	var limit := _enemy_lights.size()
	var energy := _enemy_energy * _state.settings.level("enemy_glow")
	var shown := 0
	for id in _state.entities.enemies:
		if shown >= limit:
			break
		var enemy: Dictionary = _state.entities.enemies[id]
		var enemy_id: int = enemy.get("enemy_id", -1)
		var light_def: Variant = _enemy_light_by_id.get(enemy_id)
		if light_def == null:
			light_def = _content.enemy_light_resolved(enemy_id)
			_enemy_light_by_id[enemy_id] = light_def
		if light_def.is_empty():
			continue
		var size := float(enemy.get("size", 16))
		var at: Vector2 = _state.entities.render_position(enemy) + Vector2(size * 0.5, size * 0.5)
		if not view.has_point(at):
			continue
		var light := _enemy_lights[shown]
		if not light.visible:
			light.visible = true
		light.position = at
		light.color = light_def["color"]
		light.texture_scale = _scale_for(light_def["radius"])
		if light_def.get("flickers", false):
			light.energy = energy \
				* (1.0 + 0.12 * sin(_time * 9.0 + shown * 1.7) + 0.06 * sin(_time * 23.0 + shown))
		else:
			light.energy = energy
		shown += 1
	for i in range(shown, _enemy_lights_shown):
		_enemy_lights[i].visible = false
	_enemy_lights_shown = shown


## A light for each "light" layer of the Auras worn in view, up to MAX_AURA_LIGHTS.
func _place_aura_lights() -> void:
	var view := ViewRect.of(self)
	var show_others := _state.settings.is_on("show_other_players") and _state.settings.is_on("show_other_auras")
	var shown := 0
	var order: Array = [_state.local.id]
	for id in _state.entities.players:
		if id != _state.local.id:
			order.append(id)
	for id in order:
		if shown >= _aura_lights.size():
			break
		var player: Dictionary = _state.entities.players.get(id, {})
		var ids: Array = player.get("cosmetic_effect_ids", [])
		if ids.is_empty():
			continue
		var is_local: bool = id == _state.local.id
		if not is_local and not show_others:
			continue
		var size := float(player.get("size", GameConstants.PLAYER_SIZE))
		var at: Vector2 = _state.local.render_centre() if is_local 			else _state.entities.render_position(player) + Vector2(size, size) * 0.5
		if not view.has_point(at):
			continue
		for i in mini(ids.size(), CosmeticEffects.MAX_WORN):
			for layer: Dictionary in _content.cosmetic_effect(int(ids[i])).get("layers", []):
				if shown >= _aura_lights.size() or String(layer.get("type", "")) != "light":
					continue
				var light := _aura_lights[shown]
				light.visible = true
				light.position = at
				light.color = Color.html(String(layer.get("color", "#ffffff")))
				light.texture_scale = _scale_for(float(layer.get("radius", 2.0)))
				var energy := _enemy_energy * _state.settings.level("player_glow") * float(layer.get("energy", 0.7))
				if bool(layer.get("flicker", false)):
					energy *= 1.0 + 0.12 * sin(_time * 9.0 + shown * 1.7) + 0.06 * sin(_time * 23.0 + shown)
				light.energy = energy
				shown += 1
	for i in range(shown, _aura_lights_shown):
		_aura_lights[i].visible = false
	_aura_lights_shown = shown


## The glowing tiles in view get a light each, nearest the player first.
func _rescan() -> void:
	_emitters = _content.light_emitters()
	var tile := float(GameConstants.TILE_SIZE)
	var view := ViewRect.of(self)
	var centre := _state.local.render_centre()
	var found := []
	for y in range(floori(view.position.y / tile), ceili(view.end.y / tile)):
		for x in range(floori(view.position.x / tile), ceili(view.end.x / tile)):
			var cell := Vector2i(x, y)
			for layer in _state.tiles.layers:
				var tile_id: int = _state.tiles.layers[layer].get(cell, -1)
				var kind: Variant = _emitters.get(tile_id)
				if kind != null:
					var at := Vector2(x + 0.5, y + 0.5) * tile
					found.append([at.distance_squared_to(centre), at, kind, tile_id, cell])
	found.sort_custom(_nearer)
	for i in _pool.size():
		var light := _pool[i]
		light.visible = i < found.size()
		if light.visible:
			var kind: Dictionary = found[i][2]
			var liquid: bool = _content.tile_is_liquid(int(found[i][3]))
			light.position = found[i][1]
			light.color = kind["color"]
			var radius: float = float(kind["radius"]) * (LIQUID_GLOW_RANGE_MUL if liquid else 1.0)
			light.texture_scale = _scale_for(radius)
			light.set_meta("flickers", kind["flickers"])
			light.set_meta("cell", found[i][4])
			# Base energy (incl. the liquid dimming) is stashed so the per-frame flicker
			# loop modulates THIS value, not the raw _tile_energy.
			var energy := _tile_energy * (LIQUID_GLOW_ENERGY_MUL if liquid else 1.0)
			light.energy = energy
			light.set_meta("energy_base", energy)


## The CanvasModulate colour: the base ambient (a third darker in a dungeon),
## scaled by the platform ambient multiplier and the Scene brightness slider, alpha
## kept at 1.
func _ambient_color(dark: bool) -> Color:
	var c := AMBIENT.darkened(DUNGEON_DARKEN) if dark else AMBIENT
	var mul := _ambient_mul * _brightness
	return Color(c.r * mul, c.g * mul, c.b * mul, 1.0)


## Off while another view draws the world (the 2.5D view): no ambient, lights or glow.
func set_active(on: bool) -> void:
	visible = on
	set_process(on)
	if not on:
		_set_bloom(false)
		_set_light_layer(false)


## In an assembled dungeon (or a static map flagged dark) that isn't the personal
## vault -- where the ambient dims.
func _in_dungeon() -> bool:
	var map_id: int = _state.tiles.map_id
	if _content.maps.is_vault(map_id):
		return false
	return _state.tiles.dungeon_id >= 0 or _content.maps.is_dark(map_id)


## Attach or detach the glow environment; a null environment on the WorldEnvironment
## is the off state, so the glow pass only runs while bloom is wanted.
func _set_bloom(on: bool) -> void:
	if on == _bloom_active:
		return
	_bloom_active = on
	_world_env.environment = _glow if on else null


## Glow tuned to bloom only the over-bright light pools: the HDR threshold sits at
## 1.0 so nothing under the ambient (all <= 1.0) blooms, and glow_bloom stays 0 so
## there is no flat haze added to every pixel -- only what the additive lights push
## past 1.0 halos. The mid levels give a soft, wide falloff without a hard ring.
func _glow_environment() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS
	env.glow_enabled = true
	env.glow_intensity = BLOOM_INTENSITY
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	# Threshold raised 1.0 -> 1.5: the lava SURFACE sits just over 1.0 and was blooming
	# wholesale into a yellow wash. Point lights (crystals/bullets ~1.8-2.3 energy) are
	# still above this, so their halo stays; only the broad over-bright terrain stops.
	env.glow_hdr_threshold = 1.5
	env.glow_hdr_scale = 1.4
	for level in 7:
		env.set_glow_level(level, 0.0)
	env.set_glow_level(1, 0.4)
	env.set_glow_level(2, 1.0)
	env.set_glow_level(3, 1.0)
	env.set_glow_level(4, 0.6)
	return env


## Distance-first comparator, hoisted so a fresh closure isn't allocated every
## scan and every bullet-light pass.
static func _nearer(a: Array, b: Array) -> bool:
	return a[0] < b[0]


## A light `radius` tiles across its bright half, on the 256px texture.
func _scale_for(radius_tiles: float) -> float:
	return radius_tiles * 2.0 * GameConstants.TILE_SIZE / 256.0


## White at the centre to nothing at the edge, eased so the fall-off has no
## visible ring.
static func _soft_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.5, 0.8, 1.0])
	gradient.colors = PackedColorArray([
		Color(1, 1, 1, 1), Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.28), Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 256
	texture.height = 256
	return texture
