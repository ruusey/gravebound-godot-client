class_name WorldView3D
extends Node3D

## A real-3D view of the realm, the Graphics "2.5D view" option: the ground textured
## quads (MultiMesh), the walls extruded boxes (MultiMesh), and every prop,
## player, enemy, loot, portal and projectile a sprite in 3D -- the same art the
## 2D renderer draws. Standing things (props, characters) are upright Y-billboards
## with a ground shadow. Projectiles lie flat on the floor exactly where and as the
## flat view draws them, so the camera's orbit only changes how they are seen. The
## ability effects, hit chips and particles are the real 2D drawers projected onto
## the floor; an effect with no target is turned with the orbit about its anchor, so
## what it draws above its owner stays above them on screen, as beside the upright
## bodies. The pinned overlay (names, bars, damage numbers,
## bubbles, loot) is the real EntityOverlay, driven through this view's 3D camera
## rather than re-drawn -- see _update_overlay. The 2D WorldRenderer is hidden.
##
## World space is the 2D world's own pixels: 2D (x, y) is 3D (x, 0, y), y up.
## Performance: walls are one mesh per tile texture per chunk and props billboards,
## built only for the chunks within the floor's reach and freed as they leave it;
## sprites are pooled and updated in place.
##
## A prototype: aim/movement still read the 2D camera, so they are not yet
## relative to the orbit angle.

const TILE := GameConstants.TILE_SIZE
const COLLISION_LAYER := GameConstants.COLLISION_LAYER
# Walls are perfect cubes, one tile on every edge.
const WALL_HEIGHT := float(TILE)
## A bag's glow pool, just over its shadow so it isn't hidden under it.
const BAG_GLOW_LIFT := 0.25
## A ground shadow's height over the floor.
const SHADOW_LIFT := 0.15
## A standing sprite's bottom edge sits this far over the floor, above its shadow and
## glow pool: at the floor, those flat layers lay across its bottom row.
const STAND_LIFT := 0.3
## The ground effect plane (abilities, particles, Auras) lies over the shadows and under every
## body's bottom edge. Higher, a body seen from steeply above leans back below it and its glow
## drew over the feet.
const FX_PLANE_LIFT := 0.22
## How far a wall's outline strip floats off the face it lies on.
const WALL_OUTLINE_LIFT := 0.05
const ENTITY_RANGE := 900.0
## Shots lie over the effect plane (FX_PLANE_LIFT), so they draw over the effects as the
## flat view's bullet layer does, and sit right over their F2 hitboxes.
const BULLET_LIFT := 2.0
## A glowing shot's light hangs this high so it pools on the floor round it.
const BULLET_LIGHT_HEIGHT := 12.0
## A cast bar's gap over the head, as the flat view's is over the sprite's top.
const CAST_BAR_GAP := 5.0
const SHADOW_SIZE := 32
## An upright shot's shadow: a ground shadow lying flat, half dark.
const SHOT_SHADOW_BASIS := Basis(Vector3.RIGHT, -PI * 0.5)
const SHOT_SHADOW_TINT := Color(0.0, 0.0, 0.0, 0.5)
const SHOT_SHADOW_REGION := Color(0.0, 0.0, SHADOW_SIZE, SHADOW_SIZE)
## Where a shot group's art (BulletRenderer.resolve_group) keeps its landing delay.
const SHOT_ART_LANDING := BulletRenderer.ART_SPIN + 1
## And the batch its solid shots go in.
const SHOT_ART_BATCH := SHOT_ART_LANDING + 1
## And its glow (GameData.projectile_light_resolved), {} for none.
const SHOT_ART_LIGHT := SHOT_ART_BATCH + 1
## A ground shadow is offset this fraction of the sprite's height along the sun's
## ground direction, so it reads as a cast shadow (and shows when the camera is
## behind the sprite) instead of a disc hidden under the body.
const SHADOW_CAST_FACTOR := 0.4
## Pitch (degrees above the ground) rides the mouse wheel, height shift+wheel (see
## DESCENT_STEP); yaw rides Q/E. Sprites are full billboards, so they always face
## the camera and tilt to match whatever pitch is chosen -- no foreshortening,
## the art stays fully preserved instead of squished.
const PITCH_DEFAULT := 55.0
const PITCH_MIN := 25.0
const PITCH_MAX := 80.0
const PITCH_STEP := 6.0
## World units the camera frames top to bottom at the player's depth (the zoom);
## ~720 base rows.
const VIEW_HEIGHT := 720.0
const ORBIT_SPEED := 1.8
## Shift+wheel lowers the camera from the sky to the player's eye: descent 0 is the
## view above at FOV_HIGH; lower, it closes in while its field of view widens (so
## the player keeps its framing) and levels out, until at 1 it sits at EYE_HEIGHT
## inside the head, looking along the orbit. The camera is always perspective:
## an orthographic one has no foreshortening, so a big room's far side drew as
## large as its near side and the floor read as a flat diamond, not depth.
const DESCENT_STEP := 0.1
const DESCENT_RATE := 10.0
const EYE_HEIGHT := float(TILE)
const FOV_HIGH := 24.0
const FOV_LOW := 70.0
const PITCH_EYE := 8.0
## Bullets lie flat on the ground, edge-on to a low camera; below this pitch they
## stand up facing it instead.
const UPRIGHT_BELOW_PITCH := 30.0
## World pixels stepped along a bullet's heading to find its direction on screen.
const HEADING_PROBE := 16.0
## The melee reticle is pinned by an affine fit at the player's feet, true near them
## from above; this low the feet leave the view, so it hides.
const RETICLE_HIDE_DESCENT := 0.35
## Standing sprites face the camera, so looking into the sun shows their unlit
## backs. A shadowless fill light on their own light layer shines from the camera,
## as strong as the sun when the camera faces straight into it and off when the
## sun is behind the camera, so they read lit from any orbit. Ground and walls are
## not on the layer, so their light and shadows don't change.
const SPRITE_LIGHT_LAYER := 2
const FILL_MATCH := 1.0
## Nearer than this, the camera is inside the player's own sprite.
const HIDE_SELF_DISTANCE := 40.0
## Distance fog past the player, so a low camera doesn't see the floor end.
const FOG_BEGIN := 450.0
const FOG_END := 850.0
## The whole 2.5D picture's exposure; tuned apart from the flat view's lighting.
const BRIGHTNESS := 1.17
# The effect layer renders the 2D EffectRenderer into a SubViewport and projects
# it onto the ground, so its texel density (PX / REGION) is what the effects read
# at. The region is centred on the player each frame, so it only has to cover the
# visible ground -- kept tight, and the resolution high, so effects stay crisp
# instead of magnified into a blur.
const FX_REGION := 1600.0
## The effect target resolution is platform-split (see _fx_px): native renders the
## cast animations at 2048 with MSAA, so they read smooth and crisp instead of the
## coarse, aliased blur a bare 1024 gave; web stays at 1024 for the fill budget.
## The ground is the 2D TileRenderer (base tiles + feather blending) rendered into
## a SubViewport and projected onto the floor plane, so 3D gets the exact soft
## tile seams the 2D client has. The texture is re-rasterised only when the player
## crosses GROUND_MOVE_STEP, and the TileRenderer chunk-caches, so most re-centres
## redraw nothing.
## Its half-width is fitted to the floor the camera sees (_fit_ground): a perspective
## view's far side is wide, and wider still on a wide screen or a low tilt. At least
## GROUND_HALF_MIN, in GROUND_HALF_STEP steps (each one re-rasterises it), with
## GROUND_MARGIN to spare, and at most GROUND_HALF_MAX -- the texture's pixels spread
## over it -- past which the far floor fades out over GROUND_FADE instead of ending.
const GROUND_HALF_MIN := 900.0
const GROUND_HALF_MAX := 1600.0
const GROUND_HALF_STEP := 128.0
const GROUND_MARGIN := 64.0
const GROUND_FADE := 400.0
## Points round the ground's edge tested for the nearest one in view (_ground_fade_end).
const GROUND_EDGE_SAMPLES := 32
## Walls and props are built in square chunks of this many cells, only those
## within the projected floor's reach, at most this many new chunks a frame.
const MAP_CHUNK := 8
const MAP_CHUNK_BUILDS_PER_FRAME := 8
## Standing effects (FxStanding): how many stand at once (the rest lie whole on
## the floor), the largest side of each one's canvas, and how far below its
## ground line it draws -- that strip sinks under the floor, so a foot that dips
## a little lower is hidden rather than cut flat.
const MAX_STANDING := 16
const STANDING_MAX_PX := 1024
const STANDING_SINK := 8.0
const GROUND_VIEWPORT_PX := 2048
const GROUND_MOVE_STEP := float(TILE) * 4.0
## The world span used to fit the overlay's affine projector to the 3D camera.
const OVERLAY_PROBE := 120.0
## Exponential rate (1/s) the camera eases toward the player. The follow point is
## the 64Hz-interpolated player position, whose per-frame step is uneven at an
## unlocked native frame rate; snapping the camera straight to it showed that as
## jitter. A fast ease (~35ms half-life) filters the wobble with barely any lag.
const CAM_FOLLOW_RATE := 20.0

## Dynamic lighting (the "lighting" setting, shared data.light emitters with the
## 2D SceneLighting). Off restores the old full-bright look; on darkens the scene
## and lets torches, lava and crystals pool real 3D light the walls occlude.
## How many nearest emitters get an omni and how far out they're gathered are set
## per-platform in _max_lights / _light_range below (native lights the whole view).
const LIGHT_SCAN_EVERY := 10
## Squared-distance deadband (px^2) favouring a tile that is already lit when the
## nearest-N pool is re-ranked: it keeps its omni until a dark tile beats it by
## more than this, so emitters at the Nth-nearest boundary stop flickering on and
## off as the player moves. ~3 tiles.
const LIGHT_HYSTERESIS_SQ := (3.0 * float(TILE)) * (3.0 * float(TILE))
## How far out emitter tiles are gathered (px), wider than the entity load range
## so lava pools past the visible edge still throw light before you reach them.
const LIGHT_RANGE := ENTITY_RANGE * 1.6
## Sits at wall-top height so the light spills over the top faces too, not just
## the sides -- 3D lights are real, so height matters (unlike the flat 2D pools).
const LIGHT_HEIGHT := float(TILE) * 1.0
## 3D is lit independently of the 2D client -- real per-fragment lighting reads far
## dimmer than the 2D additive pools, so these run hotter. Tune these, not 2D's.
## High, because the pools are deliberately tight (below) -- a concentrated bright
## glow reads far better than a large dim wash, and it's what makes a lone candle
## pop against the ambient.
const TORCH_ENERGY := 80.0
## Reach multiplier on a tile's data light strength (px = strength * tile * this).
## Kept tight: a big radius smears the energy into an invisible wash AND makes
## clustered emitters (lava) overlap and blow out, so tightening it both makes a
## single candle glow and shrinks the bright-lava-vs-dim-candle gap.
const LIGHT_REACH_MUL := 1.6
## Native lights every lava cell in view, so a pool's overlapping lights glare;
## there each lava light runs at this share of a torch's energy.
const NATIVE_LAVA_ENERGY := 0.7
## Overworld/hub ambient reads like daylight -- the scene stands on its own and the
## torches/lava are warm accents over it, not the only light. A dark base with bright
## pools reads as a cave, wrong for a town; the drama lives in dungeons (DUNGEON_DIM).
const AMBIENT_LIT := Color(0.6, 0.61, 0.67)
const AMBIENT_LIT_ENERGY := 1.22
## Inside a (non-vault) dungeon, ambient and sun drop to this fraction -- markedly
## darker than the daylit overworld, so a dungeon's torch pools carry real contrast.
const DUNGEON_DIM := 0.2
## The overworld/hub is lit too, but the full sun washed out candle/torch pools (you
## couldn't see them in the nexus), so it's pulled down ~60% -- an evening town rather
## than flat noon -- while staying a touch above DUNGEON_DIM so it still reads brighter
## than a dungeon.
const OVERWORLD_DIM := 0.4
## A daytime sun: strong enough to shade the billboards and throw crisp wall shadows.
const SUN_LIT_ENERGY := 0.82
## Glowing bullets carry a travelling light, the nearest this many: enough for a
## whole wide volley (Worldquake fires 13). The per-object light limit in
## project.godot leaves room for them beside the tile and enemy lights.
const MAX_BULLET_LIGHTS_3D := 16
const BULLET_LIGHT_COLOR := Color(0.72, 0.62, 1.0)
const BULLET_LIGHT_ENERGY := 25.0
const BULLET_LIGHT_RANGE := float(TILE) * 2.0
## Enemy types whose data.light carries a glow (cult effigies, the Heartwood) get a
## travelling omni each, like the flat view's enemy lights.
const MAX_ENEMY_LIGHTS_3D := 6
## Lights from the "light" layers of the Auras worn nearby, the local player's first, as the flat view.
const MAX_AURA_LIGHTS_3D := 6
## The Aura lights' energy over an enemy light's, so a worn glow lights the floor as the flat view's does.
const AURA_GLOW_GAIN_3D := 2.0
const ENEMY_LIGHT_ENERGY := 50.0
const ENEMY_LIGHT_HEIGHT := float(TILE) * 0.75

var state: RealmState
var content: GameData
## The real pinned overlay, driven through this camera while 3D is up.
var overlay: EntityOverlay
## Player input, told the orbit angle so WASD stays screen-relative.
var input: PlayerInput
## True while a chat line or an options rebind owns the keyboard, so Q/E do not
## orbit the camera out from under someone who is typing.
var keyboard_captured: Callable = func() -> bool: return false
## The F2 hitbox view, drawn on the floor with the ability effects.
var show_collision: bool:
	get: return _collision != null and _collision.show_collision
	set(value):
		_wants_collision = value
		if _collision != null:
			_collision.show_collision = value

var _camera: Camera3D
var _backdrop: MeshInstance3D
var _map_root: Node3D
var _sprite_root: Node3D
var _entities: Array[Sprite3D] = []
## Every shot, afterimage and upright shot's shadow, batched by sheet.
var _shots: ShotBatches3D
## Each shot group's art, resolved once (BulletRenderer.resolve_group, plus its landing
## delay and batch), for the content it came from.
var _shot_art := {}
var _shot_art_content: GameData
## The glowing shots _place_projectiles drew this frame, for the nearest to carry a
## light: each one's glow and spot, and a key per shot packing its distance² over its index.
var _lit_shots: Array[Dictionary] = []
var _lit_spots := PackedVector2Array()
var _lit_keys := PackedInt64Array()
## Back and fill billboards, a pair per casting player.
var _cast_bars: Array[Sprite3D] = []
var _bar_texture: ImageTexture
var _entity_queue := EntityQueue.new()
## Outlined copies of character, shot and prop art (the flat view's SpriteOutline).
var _outlines := OutlinedTextures.new()
var _grey_wall := StandardMaterial3D.new()
## The dark edge strips along wall tops and corners (_build_wall_outline).
var _wall_outline := StandardMaterial3D.new()
var _wall_materials := {}
var _shadow: ImageTexture
var _map_built := false
## Chunk (Vector2i, MAP_CHUNK cells a side) -> its Node3D of wall meshes and prop
## billboards, only for the chunks round the player (see _update_map).
var _chunks := {}
## Built chunks to rebuild, their cells (or a neighbour's) having changed.
var _dirty_chunks := {}
## Vector2i cell -> Array of emitter kinds (one per layer that emits there), kept
## by _update_map. The light scan walks this handful of cells instead of sweeping
## the whole ~150x150 reach box every call.
var _emitter_cells := {}
var _yaw := 0.0
var _pitch := PITCH_DEFAULT
var _descent := 0.0
var _descent_goal := 0.0
var _camera_distance := 0.0
var _bullets_upright := false
var _fill: DirectionalLight3D

var _sun: DirectionalLight3D
## The sun's travel direction projected onto the ground, so shadows cast the way
## the sun's do; filled from the sun in _ready.
var _shadow_ground_dir := Vector2.ZERO
var _env: Environment
var _lights: Array[OmniLight3D] = []
var _bullet_lights: Array[OmniLight3D] = []
var _enemy_lights: Array[OmniLight3D] = []
var _aura_lights: Array[OmniLight3D] = []
var _light_frames := 0
var _light_time := 0.0
var _lit := false
var _lit_applied := false
## Whether the ambient/sun are currently dimmed for a dungeon.
var _dark := false
## The 2.5D Scene brightness slider the ambient/sun were last set for.
var _brightness := 1.0

var _fx_viewport: SubViewport
var _fx_renderer: EffectRenderer
## Raised arc shields, standing up as curved walls.
var _shield_boards: ArcShieldBoards
## One canvas item per effect, so each can turn about its own anchor.
var _fx_slot_root: Node2D
var _fx_slots: Array[EffectSlot] = []
var _fx_particles: ParticleRenderer
var _fx_chips: HitBurstRenderer
## Sand thrown up round a sinking body, standing off the floor. RealmState.sink_dust.
var _sand: LiftedChips3D
var _fx_traps: TrapRingLayer
## Players' Auras (cosmetic effects; not status effects), drawn on the ground effects plane.
var _auras := CosmeticEffects.new()
var _auras_under := CosmeticEffectLayer.new()
var _aura_boards: AuraBoards
var _fx_camera: Camera2D
var _fx_ground: MeshInstance3D
var _standing: Array[StandingEffect] = []
var _collision: CollisionOverlay
var _wants_collision := false

var _ground_viewport: SubViewport
var _ground_renderer: TileRenderer
## The flat view's animated water/lava, under the ground in the same viewport.
var _ground_liquid: LiquidRenderer
var _ground_camera: Camera2D
## GroundChunks.queued when the floor last re-rendered.
var _ground_queued := 0
var _ground_plane: MeshInstance3D
## Where the projected ground was last re-rasterised; INF forces the first render.
var _ground_centre := Vector2(INF, INF)
var _ground_half := GROUND_HALF_MIN
## Web GL-compat is far tighter than native: fewer lights, a smaller gather range
## and ground target there. Native has the headroom to light the whole viewport
## (many more emitters, gathered far past the player) and runs glows 50% brighter.
var _glow_mul := 1.0 if OS.has_feature("web") else 1.5
var _max_lights := 12 if OS.has_feature("web") else 48
var _light_range := LIGHT_RANGE if OS.has_feature("web") else 2400.0
var _ground_px := 1024 if OS.has_feature("web") else GROUND_VIEWPORT_PX
var _torch_energy := TORCH_ENERGY * (1.0 if OS.has_feature("web") else 1.5)
var _lava_energy := 1.0 if OS.has_feature("web") else NATIVE_LAVA_ENERGY
## Effect target: native renders the cast animations at 2048, web at 1024.
var _fx_px := 1024 if OS.has_feature("web") else 2048
var _max_standing := 6 if OS.has_feature("web") else MAX_STANDING
## The smoothed point the camera orbits. INF until the first frame, when it snaps
## to the player; thereafter it eases toward them (see CAM_FOLLOW_RATE).
var _cam_follow := Vector2(INF, INF)
## Cells lit by the last light scan, for the hysteresis in _place_lights.
var _lit_cells := {}


func setup(realm_state: RealmState, game_data: GameData) -> void:
	state = realm_state
	content = game_data


func _ready() -> void:
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-55.0, -35.0, 0.0)
	_sun.light_energy = 1.1
	# The key light the walls actually cast from: directional shadows are the ones
	# the GL-compatibility (web) renderer supports, unlike positional/omni shadows.
	_sun.shadow_enabled = true
	add_child(_sun)
	_fill = DirectionalLight3D.new()
	_fill.shadow_enabled = false
	_fill.light_cull_mask = SPRITE_LIGHT_LAYER
	_fill.light_energy = 0.0
	add_child(_fill)
	# Where the sun's rays travel across the ground -- the direction a shadow falls,
	# so the ground-shadow discs cast the same way the sun's real wall shadows do.
	var sun_forward := -_sun.transform.basis.z
	_shadow_ground_dir = Vector2(sun_forward.x, sun_forward.z)
	if _shadow_ground_dir.length() > 0.001:
		_shadow_ground_dir = _shadow_ground_dir.normalized()

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.06, 0.05, 0.08)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.7, 0.75)
	env.ambient_light_energy = 1.0
	env.tonemap_exposure = BRIGHTNESS
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = env.background_color
	env.fog_sun_scatter = 0.0
	# No glow/bloom: it blurred the bright ability effects (and pixel art in
	# general) into a fuzzy haze. Effects must read crisp like the rest of the scene.
	_env = env
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	# Perspective, so distance shows (see DESCENT_STEP); the overlay places its tags
	# and numbers through the camera exactly (overlay.exact), not by an affine fit.
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	_camera.near = 1.0
	_camera.far = 5000.0
	_camera.current = true
	add_child(_camera)

	_backdrop = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(8000.0, 8000.0)
	var backdrop_material := StandardMaterial3D.new()
	backdrop_material.albedo_color = Color(0.08, 0.08, 0.10)
	backdrop_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	plane.material = backdrop_material
	_backdrop.mesh = plane
	add_child(_backdrop)

	_wall_outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_wall_outline.albedo_color = Color(0.0, 0.0, 0.0)
	_wall_outline.cull_mode = BaseMaterial3D.CULL_DISABLED
	_grey_wall.albedo_color = Color(0.5, 0.48, 0.54)
	_grey_wall.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	_grey_wall.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shadow = _make_shadow()

	_map_root = Node3D.new()
	add_child(_map_root)
	_sprite_root = Node3D.new()
	add_child(_sprite_root)
	_sand = LiftedChips3D.new()
	_sand.field = state.sink_dust.grains
	# The flat view's feet line is the bottom of the drawn cell; here bodies are drawn
	# centred on their hit centre.
	_sand.ground_shift = Vector2(GameConstants.PLAYER_SIZE - GameConstants.PLAYER_RENDER_SIZE,
		GameConstants.PLAYER_SIZE - 2.0 * GameConstants.PLAYER_RENDER_SIZE) * 0.5
	_sand.feet_drop = GameConstants.PLAYER_RENDER_SIZE * 0.5
	add_child(_sand)
	_shots = ShotBatches3D.new()
	add_child(_shots)
	_build_effect_ground()
	_build_projected_ground()
	_build_lights()


## Leaving the 2.5D view with the camera down must not leave the flat view's tags hidden.
func _exit_tree() -> void:
	if overlay != null:
		overlay.exact = false
		overlay.melee_reticle = true


func _process(delta: float) -> void:
	if state == null or content == null or state.local == null:
		return
	# The orbit keys (Q and E by default) swing the view -- but not while typing.
	if not keyboard_captured.call():
		var turn := ORBIT_SPEED * state.settings.orbit_speed * delta
		if Input.is_action_pressed("orbit_left"):
			_yaw += turn
		if Input.is_action_pressed("orbit_right"):
			_yaw -= turn
	_outlines.new_frame()
	if input != null:
		input.view_yaw = _yaw
		input.world_mouse = get_ground_point
	var centre := state.local.render_centre()
	_update_map(centre)
	_follow_camera(centre, delta)
	_backdrop.position = Vector3(centre.x, -2.0, centre.y)
	var used := _place_entities(centre)
	for i in range(used, _entities.size()):
		_entities[i].visible = false
	_place_projectiles(centre)
	_sand.update(_camera.global_transform.basis)
	_auras.advance(delta, Rect2(centre - Vector2.ONE * FX_REGION * 0.5, Vector2.ONE * FX_REGION))
	_aura_boards.update(_auras, _aura_order(true), _aura_stand, _screen_turn())
	_update_effects(centre)
	_update_projected_ground(centre)
	_update_overlay(centre)
	_update_lighting(delta, centre)
	_update_fill()


## The mouse's world point on the ground (y=0) through the 3D camera, as a 2D
## (x, z), so shooting and ability casts aim where the cursor is at any orbit.
## Null off-plane.
func get_ground_point() -> Variant:
	if _camera == null:
		return null
	var mouse := get_viewport().get_mouse_position()
	var origin := _camera.project_ray_origin(mouse)
	var direction := _camera.project_ray_normal(mouse)
	if direction.y > -0.0001:
		# At or above a low camera's horizon: aim along the cursor's direction.
		var across := Vector2(direction.x, direction.z)
		if across.length() < 0.0001:
			return null
		return Vector2(origin.x, origin.z) + across.normalized() * ENTITY_RANGE
	var hit := origin + direction * (-origin.y / direction.y)
	return Vector2(hit.x, hit.z)


## Mouse wheel tilts the camera: up raises the angle toward top-down, down drops
## it toward a more acute, side-on angle. Full-billboard sprites follow suit.
## Not while the pointer is over a panel such as the minimap: the wheel is that
## panel's (the minimap zooms with it), not the camera's.
func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed):
		return
	if input != null and input.mouse_captured.call():
		return
	var button: int = event.button_index
	if event.shift_pressed:
		# Some platforms turn shift+wheel into a sideways scroll.
		if button == MOUSE_BUTTON_WHEEL_UP or button == MOUSE_BUTTON_WHEEL_LEFT:
			_descent_goal = clampf(_descent_goal - DESCENT_STEP, 0.0, 1.0)
		elif button == MOUSE_BUTTON_WHEEL_DOWN or button == MOUSE_BUTTON_WHEEL_RIGHT:
			_descent_goal = clampf(_descent_goal + DESCENT_STEP, 0.0, 1.0)
	elif button == MOUSE_BUTTON_WHEEL_UP:
		_pitch = clampf(_pitch + PITCH_STEP, PITCH_MIN, PITCH_MAX)
	elif button == MOUSE_BUTTON_WHEEL_DOWN:
		_pitch = clampf(_pitch - PITCH_STEP, PITCH_MIN, PITCH_MAX)


func _follow_camera(centre: Vector2, delta: float) -> void:
	# Ease the orbit point toward the player rather than snapping: the interpolated
	# follow point advances in uneven per-frame steps at an unlocked frame rate, which
	# a hard snap renders as camera jitter. Frame-rate independent; snaps on the first
	# frame (and on any zero/negative delta) so there's no slide-in from the origin.
	if _cam_follow.x == INF or delta <= 0.0:
		_cam_follow = centre
	else:
		_cam_follow = _cam_follow.lerp(centre, 1.0 - exp(-CAM_FOLLOW_RATE * delta))
	_descent = lerpf(_descent, _descent_goal, 1.0 - exp(-DESCENT_RATE * maxf(delta, 0.0)))
	if absf(_descent - _descent_goal) < 0.001:
		_descent = _descent_goal
	var pitch := deg_to_rad(lerpf(_pitch, PITCH_EYE, _descent))
	var fov := lerpf(FOV_HIGH, FOV_LOW, _descent)
	_camera.fov = fov
	# The distance at which this field of view frames VIEW_HEIGHT at the player,
	# closing to zero at the eye.
	_camera_distance = VIEW_HEIGHT / (2.0 * tan(deg_to_rad(fov) * 0.5)) * (1.0 - _descent)
	_camera.far = _camera_distance + 5000.0
	var target := Vector3(_cam_follow.x, EYE_HEIGHT * _descent, _cam_follow.y)
	var basis := Basis.from_euler(Vector3(-pitch, _yaw, 0.0))
	_camera.transform = Transform3D(basis, target + basis.z * _camera_distance)
	_bullets_upright = rad_to_deg(pitch) < UPRIGHT_BELOW_PITCH
	var ground_short := _fit_ground(_cam_follow)
	# A low camera fades the floor out past the player so it never sees it end; so
	# does any view that sees past the ground's largest size.
	var fog_begin := INF
	var fog_end := INF
	var density := 0.0
	if _descent > 0.0:
		fog_begin = _camera_distance + FOG_BEGIN
		fog_end = _camera_distance + FOG_END
		density = clampf(_descent * 3.0, 0.0, 1.0)
	if ground_short:
		var edge := _ground_fade_end(_cam_follow)
		if edge < fog_end:
			fog_end = edge
			fog_begin = edge - GROUND_FADE
		if fog_end < INF:
			density = 1.0
	_env.fog_enabled = density > 0.0
	if _env.fog_enabled:
		_env.fog_density = density
		_env.fog_depth_begin = maxf(fog_begin, 0.0)
		_env.fog_depth_end = fog_end
	# A perspective camera cuts the sun's shadows off at its max distance, and Godot's
	# default ends them long before the ground. They reach the farthest ground in
	# view (the fog's end, or the ground's far corner), fading out just before it.
	var shadow_reach := minf(fog_end, _camera_distance + _ground_half * sqrt(2.0))
	_sun.directional_shadow_max_distance = shadow_reach
	_sun.directional_shadow_fade_start = maxf(shadow_reach - GROUND_FADE, 0.0) / shadow_reach
	if overlay != null:
		overlay.exact = true
		overlay.melee_reticle = _descent < RETICLE_HIDE_DESCENT


## Sizes the projected ground to cover the floor in view around `centre` (see
## GROUND_HALF_MIN); true when the view reaches past even GROUND_HALF_MAX. The floor
## in view is the quad the screen's corners cast on it, so its farthest point on
## either axis is one of them.
func _fit_ground(centre: Vector2) -> bool:
	var size := get_viewport().get_visible_rect().size
	var reach := 0.0
	for corner: Vector2 in [Vector2.ZERO, Vector2(size.x, 0.0), Vector2(0.0, size.y), size]:
		var origin := _camera.project_ray_origin(corner)
		var direction := _camera.project_ray_normal(corner)
		if direction.y > -0.0001:
			reach = INF
			break
		var hit := origin + direction * (-origin.y / direction.y)
		reach = maxf(reach, maxf(absf(hit.x - centre.x), absf(hit.z - centre.y)))
	var need := reach + GROUND_MARGIN
	# Grows at once; shrinks only well clear of the step, so an orbit near one
	# doesn't re-rasterise the ground back and forth.
	if need > _ground_half or need < _ground_half - GROUND_HALF_STEP * 1.5:
		var half := clampf(ceilf(need / GROUND_HALF_STEP) * GROUND_HALF_STEP, GROUND_HALF_MIN, GROUND_HALF_MAX)
		if half != _ground_half:
			_ground_half = half
			_ground_camera.zoom = Vector2.ONE * (float(_ground_px) / (half * 2.0))
			(_ground_plane.mesh as PlaneMesh).size = Vector2.ONE * half * 2.0
			# Re-centred and re-rasterised at the new size on the next update.
			_ground_centre = Vector2(INF, INF)
	return need > GROUND_HALF_MAX


## The camera's distance to the nearest point in view on a circle GROUND_HALF_MAX
## round `centre`: inside it the ground is whole on every axis, so the floor fades
## out by there. INF when none of the circle is in view.
func _ground_fade_end(centre: Vector2) -> float:
	var eye := _camera.global_position
	var nearest := INF
	for i in GROUND_EDGE_SAMPLES:
		var angle := TAU * float(i) / float(GROUND_EDGE_SAMPLES)
		var point := Vector3(centre.x + cos(angle) * GROUND_HALF_MAX, 0.0, centre.y + sin(angle) * GROUND_HALF_MAX)
		if _camera.is_position_in_frustum(point):
			nearest = minf(nearest, eye.distance_to(point))
	return nearest


## Fits the overlay an affine world->screen transform to the 3D camera at the
## player's feet -- exact for points on the ground near the player, close enough
## for the tags around them -- so the real EntityOverlay (names, bars, damage
## numbers, bubbles, loot) pins to the 3D bodies. Its own _process reads these.
func _update_overlay(centre: Vector2) -> void:
	if overlay == null:
		return
	var origin_screen := _camera.unproject_position(Vector3(centre.x, 0.0, centre.y))
	var along_x := (_camera.unproject_position(Vector3(centre.x + OVERLAY_PROBE, 0.0, centre.y)) - origin_screen) / OVERLAY_PROBE
	var along_z := (_camera.unproject_position(Vector3(centre.x, 0.0, centre.y + OVERLAY_PROBE)) - origin_screen) / OVERLAY_PROBE
	overlay.world_projector = Transform2D(along_x, along_z, origin_screen - along_x * centre.x - along_z * centre.y)
	overlay.world_view = Rect2(centre - Vector2(ENTITY_RANGE, ENTITY_RANGE), Vector2(ENTITY_RANGE, ENTITY_RANGE) * 2.0)
	overlay.project_3d = true
	overlay.world_point = _world_point
	overlay.world_scale = _world_scale
	# Refresh here, after the projector is set for THIS frame, rather than letting
	# the overlay's own _process run a frame behind -- that lag is what made the
	# tags/pills lag and jitter while rotating. Its own _process is off in 3D.
	overlay.refresh()


# ── Map: walls as chunk meshes, props as standing sprites ─────────────────────

## Keeps the walls and standing props built only round the player, a chunk of
## cells at a time, as far out as the projected floor reaches: past it they would
## stand on nothing, and holding every one the realm ever sent grows without end.
## A chunk leaving that reach is freed; a changed cell rebuilds only its chunk.
func _update_map(centre: Vector2) -> void:
	var tiles := state.tiles
	# The change flags are NOT cleared here -- the projected ground's TileRenderer
	# owns that (its refresh() clears them), later in the frame.
	if not _map_built or tiles.cleared:
		for chunk in _chunks:
			_chunks[chunk].queue_free()
		_chunks.clear()
		_dirty_chunks.clear()
		_index_all_emitters()
		_map_built = true
	elif not tiles.changed_cells.is_empty():
		var emitters := content.light_emitters()
		for cell: Vector2i in tiles.changed_cells:
			_index_emitters_at(cell, emitters)
			# A wall drops the face it shares with a wall next door, so a cell on a
			# chunk's edge changes its neighbour's mesh too.
			for step in [Vector2i.ZERO, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				_dirty_chunks[_chunk_of(cell + step)] = true

	var reach := _chunk_span(centre, _ground_half)
	var keep := reach.grow(1)
	for chunk: Vector2i in _chunks.keys():
		if not keep.has_point(chunk):
			_chunks[chunk].queue_free()
			_chunks.erase(chunk)
	# A changed chunk kept just past the reach goes now; it is rebuilt fresh if
	# the player comes back for it.
	for chunk: Vector2i in _dirty_chunks:
		if _chunks.has(chunk) and not reach.has_point(chunk):
			_chunks[chunk].queue_free()
			_chunks.erase(chunk)
	var wanted: Array = []
	for x in range(reach.position.x, reach.end.x):
		for y in range(reach.position.y, reach.end.y):
			var chunk := Vector2i(x, y)
			if not _chunks.has(chunk) or _dirty_chunks.has(chunk):
				wanted.append(chunk)
	_dirty_chunks.clear()
	# Nearest first, a few a frame, so arriving in a realm doesn't build the whole
	# view in one frame; a chunk past the budget is still wanted next frame.
	var mid := centre / float(TILE * MAP_CHUNK)
	wanted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (Vector2(a) + Vector2(0.5, 0.5)).distance_squared_to(mid) \
			< (Vector2(b) + Vector2(0.5, 0.5)).distance_squared_to(mid))
	for i in wanted.size():
		var chunk: Vector2i = wanted[i]
		if i >= MAP_CHUNK_BUILDS_PER_FRAME:
			if _chunks.has(chunk):
				_dirty_chunks[chunk] = true
			continue
		if _chunks.has(chunk):
			_chunks[chunk].queue_free()
		_chunks[chunk] = _build_chunk(chunk)


static func _chunk_of(cell: Vector2i) -> Vector2i:
	return Vector2i(floori(float(cell.x) / MAP_CHUNK), floori(float(cell.y) / MAP_CHUNK))


## The chunks (as a Rect2i of chunk coordinates, end exclusive) any part of which
## lies within `radius` world pixels of `centre` on either axis.
static func _chunk_span(centre: Vector2, radius: float) -> Rect2i:
	var span := float(TILE * MAP_CHUNK)
	var first := Vector2i(floori((centre.x - radius) / span), floori((centre.y - radius) / span))
	var last := Vector2i(floori((centre.x + radius) / span), floori((centre.y + radius) / span))
	return Rect2i(first, last - first + Vector2i.ONE)


func _build_chunk(chunk: Vector2i) -> Node3D:
	var root := Node3D.new()
	_map_root.add_child(root)
	var tiles := state.tiles
	var layers := tiles.layers.keys()
	layers.sort()
	var wall_cells := {}   # texture -> Array[Vector2i]
	var origin := chunk * MAP_CHUNK
	for layer in layers:
		var cells: Dictionary = tiles.layers[layer]
		for x in range(origin.x, origin.x + MAP_CHUNK):
			for y in range(origin.y, origin.y + MAP_CHUNK):
				var cell := Vector2i(x, y)
				var tile_id: int = cells.get(cell, 0)
				if tile_id <= 0:
					continue
				if _is_block(tile_id):
					var texture := content.tile_texture(tile_id)
					if not wall_cells.has(texture):
						wall_cells[texture] = []
					wall_cells[texture].append(cell)
				elif (layer == COLLISION_LAYER or content.tile_is_wall(tile_id)) \
						and not FlatProps.lies_flat(content, tile_id):
					# A collision-layer tile, or a wall with no top and front art, stands up
					# as a 2.5D billboard, unless its art never reaches the ground; the
					# projected ground paints that one flat.
					_add_prop(root, cell, tile_id, content.tile_texture(tile_id))
				# Floor tiles are drawn by the projected ground (_build_projected_ground).

	# Each texture's walls become one face-culled mesh: a run of touching walls is a
	# single hollow shell, not a stack of overlapping cubes, so the buried faces
	# (and their overdraw + z-fighting seams) are gone.
	var all_walls: Array = []
	for texture in wall_cells:
		var instance := MeshInstance3D.new()
		instance.mesh = _build_wall_chunk(wall_cells[texture], _is_wall_at)
		instance.material_override = _wall_material_for(texture)
		root.add_child(instance)
		all_walls.append_array(wall_cells[texture])
	if not all_walls.is_empty():
		var edges := MeshInstance3D.new()
		edges.mesh = _build_wall_outline(all_walls, _is_wall_at)
		edges.material_override = _wall_outline
		edges.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(edges)
	return root


## Whether any layer holds a wall block at the cell.
func _is_wall_at(cell: Vector2i) -> bool:
	for layer in state.tiles.layers:
		var tile_id: int = state.tiles.layers[layer].get(cell, 0)
		if tile_id > 0 and _is_block(tile_id):
			return true
	return false


## A wall stands as a block only when its art has the top and front faces a block
## is built from (8x16 or taller). A wall drawn as one square, like the potion
## storage, has neither, so it stands as a billboard like any other prop.
func _is_block(tile_id: int) -> bool:
	return content.tile_is_wall(tile_id) and content.tile_render_height(tile_id) > GameData.TILE_RENDER_SIZE


## The light scan's index of glowing cells covers the whole map: it is a handful
## of cells, and lava past the walls' reach still throws light before you get there.
func _index_all_emitters() -> void:
	_emitter_cells.clear()
	var emitters := content.light_emitters()
	var seen := {}
	for layer in state.tiles.layers:
		for cell in state.tiles.layers[layer]:
			if not seen.has(cell):
				seen[cell] = true
				_index_emitters_at(cell, emitters)


## A glowing tile is indexed whatever layer it sits on, independent of whether it
## is also a wall or a prop, one kind per layer, lowest layer first.
func _index_emitters_at(cell: Vector2i, emitters: Dictionary) -> void:
	var kinds: Array = []
	var layers := state.tiles.layers.keys()
	layers.sort()
	for layer in layers:
		var kind: Variant = emitters.get(state.tiles.layers[layer].get(cell, 0))
		if kind != null:
			kinds.append(kind)
	if kinds.is_empty():
		_emitter_cells.erase(cell)
	else:
		_emitter_cells[cell] = kinds


func _add_prop(parent: Node3D, cell: Vector2i, tile_id: int, texture: Texture2D) -> void:
	if texture == null or texture.get_width() <= 0:
		return
	# Honour the tile's render size (tiles.json `size`) so a large decoration stands as
	# big in 3D as it draws in 2D, instead of every prop being clamped to one 32px cell.
	var render := content.tile_render_size(tile_id)
	var height := render * float(texture.get_height()) / float(texture.get_width())
	var sprite := _new_billboard()
	parent.add_child(sprite)
	# Ringed like the flat view's BillboardOutlines (not behind the "Sprite outlines"
	# option, which is about entities and shots), but not where it meets the ground.
	var outlined := _outlines.of(texture, OutlinedTextures.scale_for(height / float(texture.get_height())), true)
	_configure(sprite, outlined, Vector2(cell.x * TILE + TILE * 0.5, cell.y * TILE + TILE * 0.5),
		height, render, render, false, Color.WHITE, NAN, OutlinedTextures.PAD)


func _wall_material_for(texture: Texture2D) -> StandardMaterial3D:
	if texture == null:
		return _grey_wall
	if _wall_materials.has(texture):
		return _wall_materials[texture]
	var material := StandardMaterial3D.new()
	_apply_atlas(material, texture)
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	# Lit, so lights fall on the wall faces; the mesh carries generated normals.
	material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	# The cube's faces are drawn from one side each; two-sided keeps a face lit
	# even when the orbit looks at its back.
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_wall_materials[texture] = material
	return material


## One mesh for all of a texture's walls, keeping only the faces exposed to a
## non-wall neighbour (plus every top). A face buried between two adjacent walls
## is never seen, so dropping it removes that overdraw and the seam the
## overlapping cubes used to show. UVs split the 8x16 art the way the sprite is
## authored: top face v 0..0.5, the four sides v 0.5..1; the material's atlas
## offset/scale then maps that onto the tile's region.
func _build_wall_chunk(cells: Array, is_wall: Callable) -> ArrayMesh:
	var h := TILE * 0.5
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for cell in cells:
		var c := Vector3(cell.x * TILE + TILE * 0.5, WALL_HEIGHT * 0.5, cell.y * TILE + TILE * 0.5)
		# Top always shows.
		_wall_quad(builder, c + Vector3(-h, h, -h), c + Vector3(h, h, -h), c + Vector3(h, h, h), c + Vector3(-h, h, h), 0.0, 0.5)
		# Each side only when the neighbour in that direction isn't a wall.
		if not is_wall.call(Vector2i(cell.x, cell.y + 1)):
			_wall_quad(builder, c + Vector3(-h, h, h), c + Vector3(h, h, h), c + Vector3(h, -h, h), c + Vector3(-h, -h, h), 0.5, 1.0)
		if not is_wall.call(Vector2i(cell.x, cell.y - 1)):
			_wall_quad(builder, c + Vector3(h, h, -h), c + Vector3(-h, h, -h), c + Vector3(-h, -h, -h), c + Vector3(h, -h, -h), 0.5, 1.0)
		if not is_wall.call(Vector2i(cell.x + 1, cell.y)):
			_wall_quad(builder, c + Vector3(h, h, h), c + Vector3(h, h, -h), c + Vector3(h, -h, -h), c + Vector3(h, -h, h), 0.5, 1.0)
		if not is_wall.call(Vector2i(cell.x - 1, cell.y)):
			_wall_quad(builder, c + Vector3(-h, h, -h), c + Vector3(-h, h, h), c + Vector3(-h, -h, h), c + Vector3(-h, -h, -h), 0.5, 1.0)
	builder.generate_normals()
	return builder.commit()


## The flat view's dark stroke round a wall, as strips one SpriteOutline.OFFSET wide
## laid on the faces of _build_wall_chunk's shell: round the top of every face
## exposed to open ground, and down every vertical corner of a run -- outer (the
## run ends) and inner (another wall juts out in front). Never along the foot, where
## the wall meets the ground. Each strip floats WALL_OUTLINE_LIFT off its face so it
## never z-fights it.
func _build_wall_outline(cells: Array, is_wall: Callable) -> ArrayMesh:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var width := SpriteOutline.OFFSET
	var h := TILE * 0.5
	var lift := WALL_OUTLINE_LIFT
	var sides := [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]
	for cell: Vector2i in cells:
		var c := Vector3(cell.x * TILE + TILE * 0.5, WALL_HEIGHT * 0.5, cell.y * TILE + TILE * 0.5)
		var top := c.y + h
		var bottom := c.y - h
		for side: Vector2i in sides:
			if is_wall.call(cell + side):
				continue
			var out := Vector3(side.x, 0.0, side.y)
			var along := Vector3(-side.y, 0.0, side.x)
			var edge := c + out * h
			# Round the top: on the roof along this edge, and down the face from it.
			var roof := Vector3(edge.x, top + lift, edge.z)
			_strip(builder, roof - along * h, roof + along * h, -out * width)
			var face := Vector3(edge.x, top, edge.z) + out * lift
			_strip(builder, face - along * h, face + along * h, Vector3.DOWN * width)
			# Down each end of this face where the run turns.
			for end: int in [-1, 1]:
				var next := cell + Vector2i(roundi(along.x) * end, roundi(along.z) * end)
				if is_wall.call(next) and not is_wall.call(next + side):
					continue
				var corner := c + out * (h + lift) + along * (h * end)
				var foot := Vector3(corner.x, bottom, corner.z)
				var crown := Vector3(corner.x, top, corner.z)
				_strip(builder, foot, crown, -along * end * width)
	return builder.commit()


## A strip from `a` to `b`, `across` wide (two triangles).
static func _strip(builder: SurfaceTool, a: Vector3, b: Vector3, across: Vector3) -> void:
	builder.add_vertex(a); builder.add_vertex(b); builder.add_vertex(b + across)
	builder.add_vertex(a); builder.add_vertex(b + across); builder.add_vertex(a + across)


## A quad (top-left, top-right, bottom-right, bottom-left) with u across 0..1 and
## v spanning the given band of the sprite.
func _wall_quad(builder: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		v_top: float, v_bottom: float) -> void:
	builder.set_uv(Vector2(0.0, v_top)); builder.add_vertex(a)
	builder.set_uv(Vector2(1.0, v_top)); builder.add_vertex(b)
	builder.set_uv(Vector2(1.0, v_bottom)); builder.add_vertex(c)
	builder.set_uv(Vector2(0.0, v_top)); builder.add_vertex(a)
	builder.set_uv(Vector2(1.0, v_bottom)); builder.add_vertex(c)
	builder.set_uv(Vector2(0.0, v_bottom)); builder.add_vertex(d)


## A 3D material samples the whole atlas at UV 0..1 -- unlike Sprite2D/3D it
## ignores an AtlasTexture's region -- so the region becomes a uv1 offset/scale
## and the full sheet is bound underneath, so only the one clipped sprite shows.
func _apply_atlas(material: StandardMaterial3D, texture: Texture2D) -> void:
	if texture is AtlasTexture:
		var atlas: AtlasTexture = texture
		var sheet := atlas.atlas
		var size := sheet.get_size() if sheet != null else Vector2.ZERO
		material.albedo_texture = sheet
		if size.x > 0.0 and size.y > 0.0:
			material.uv1_offset = Vector3(atlas.region.position.x / size.x,
				atlas.region.position.y / size.y, 0.0)
			material.uv1_scale = Vector3(atlas.region.size.x / size.x,
				atlas.region.size.y / size.y, 1.0)
	else:
		material.albedo_texture = texture


# ── Standing sprites: entities and props ──────────────────────────────────────

func _place_entities(centre: Vector2) -> int:
	var view := Rect2(centre - Vector2(ENTITY_RANGE, ENTITY_RANGE),
		Vector2(ENTITY_RANGE, ENTITY_RANGE) * 2.0)
	var used := 0
	var hide_self := _camera_distance < HIDE_SELF_DISTANCE
	_entity_queue.screen = _screen_turn()
	for item in _entity_queue.build(state, content, view):
		if hide_self and item.get("local", false):
			continue
		var texture: Texture2D = item.get("texture")
		if texture == null or texture.get_height() <= 0:
			continue
		var pos: Vector2 = item["pos"]
		var size := float(item["size"])
		var draw: Vector2 = item["draw"]
		var ground := Vector2(pos.x + size * 0.5, pos.y + size * 0.5)
		var pad := 0
		# A body with a hit circle, or loot on its spot, is drawn centred on it, as
		# the flat view draws it.
		var on_hitbox: bool = item["kind"] == "players" or item["kind"] == "enemies" 			or item["kind"] == "containers"
		if on_hitbox:
			var body := float(item.get("body", size))
			ground = Vector2(pos.x + body * 0.5, pos.y + body * 0.5)
		# Every body the flat view strokes: players, enemies, loot and portals. One
		# standing on the ground (a portal) has no ring under it, as props don't.
		if SpriteOutline.enabled:
			var outlined := _outlines.of_soon(texture,
				OutlinedTextures.scale_for(draw.y / float(texture.get_height())), not on_hitbox)
			if outlined != texture:
				texture = outlined
				pad = OutlinedTextures.PAD
		# Every player and enemy standing in water, lava or slime has its legs under the
		# surface; a player on a sinking tile as deep as the queue found its exposure.
		var sink := 0.0
		if item["kind"] == "players":
			sink = float(item.get("sink", 0.0))
		elif item["kind"] == "enemies":
			sink = state.tiles.submersion(pos, int(size))
		used = _place(used, texture, ground,
			draw.y, draw.x, size + float(item.get("margin", 0.0)) * 2.0, bool(item["flip"]), item.get("modulate", Color.WHITE),
			item.get("rotation", NAN), pad, on_hitbox, sink)
		_set_glow(_entities[used - 1], item.get("glow", LootArt.NO_GLOW), size, ground)
	return used


func _place(index: int, texture: Texture2D, xz: Vector2, height: float, width: float,
		cell: float, flip: bool, modulate: Color, heading: float, pad := 0, on_hitbox := false,
		sink := 0.0) -> int:
	while _entities.size() <= index:
		var made := _new_billboard()
		BodyStencil.attach(made)
		_sprite_root.add_child(made)
		_entities.append(made)
	_configure(_entities[index], texture, xz, height, width, cell, flip, modulate, heading, pad, on_hitbox, sink)
	return index + 1


## A loot bag's glow (LootArt.glow) as a soft pool of its colour on the ground
## round `ground`, its spot -- the flat view's halo behind the bag, laid where it
## reads from any camera angle. Made on a billboard's first glow (child 1) and
## hidden after.
func _set_glow(sprite: Sprite3D, glow: Color, size: float, ground: Vector2) -> void:
	var pool: Sprite3D = sprite.get_child(1) if sprite.get_child_count() > 1 else null
	if glow.a <= 0.0:
		if pool != null:
			pool.visible = false
		return
	if pool == null:
		pool = Sprite3D.new()
		pool.texture = ParticleRenderer.soft_dot()
		pool.shaded = false
		pool.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
		sprite.add_child(pool)
	# On the floor at the bag's spot, under its raised bottom edge (STAND_LIFT).
	pool.position = Vector3(ground.x, BAG_GLOW_LIFT, ground.y) - sprite.position
	pool.modulate = glow
	pool.pixel_size = size * EntityRenderer.BAG_GLOW_RADIUS_MUL * 2.0 / float(pool.texture.get_width())
	pool.visible = true


## A standing sprite (full billboard) with a ground shadow (child 0).
func _new_billboard() -> Sprite3D:
	var sprite := _sprite_node(BaseMaterial3D.BILLBOARD_ENABLED)
	sprite.add_child(_new_shadow())
	return sprite


## The pivot is pinned to the body's ground point -- which is exactly the
## camera's target -- so animation frames of different sizes never move it and
## jitter the sprite (the earlier per-frame position shift is what caused the
## jitter). The art is placed WITHIN the sprite by `offset`, not by moving the
## node: bottom-anchored so the feet sit on the ground, and side-anchored so a
## wide attack frame's overhang falls on the facing side.
## A `heading` (the flat view's rotation; NAN for none) instead turns a body to face
## its travel (data.rotateToMotion -- chain bosses, wyrms).
## `pad` is the clear border an outlined copy adds round the art (OutlinedTextures):
## the art inside it is what is sized and stood on the ground.
## `on_hitbox` draws the art centred on `xz` on screen instead (see _hitbox_stand).
## `sink` sinks a camera-facing body into what it stands in, 0 to 1 (see _wading_cut).
func _configure(sprite: Sprite3D, texture: Texture2D, xz: Vector2, height: float,
		width: float, cell: float, flip: bool, modulate: Color, heading := NAN, pad := 0,
		on_hitbox := false, sink := 0.0) -> void:
	var tex_h := float(texture.get_height() - pad * 2)
	var tex_w := float(texture.get_width() - pad * 2)
	var ground := Vector3(xz.x, 0.0, xz.y)
	# A ringed body stands on its ring, so the ring's bottom row clears the floor too.
	var ringed := height * (tex_h + pad * 2) / tex_h if tex_h > 0.0 else height
	var centre := _hitbox_stand(ground, ringed) if on_hitbox else ground + Vector3(0.0, STAND_LIFT, 0.0)
	var depth_scale := _stand_scale(centre, ground)
	sprite.texture = texture
	BodyStencil.show(sprite, texture, is_nan(heading), _aura_boards.covers(xz, height))
	sprite.pixel_size = height * depth_scale / tex_h if tex_h > 0.0 else 1.0
	sprite.flip_h = flip
	sprite.modulate = modulate
	sprite.visible = true
	var shadow: Sprite3D = sprite.get_child(0)
	shadow.pixel_size = width / float(SHADOW_SIZE)
	shadow.scale = Vector3.ONE
	# Cast along the sun's ground direction, so the shadow falls to the lit-away side
	# and shows even from behind the sprite.
	var cast := _shadow_ground_dir * height * SHADOW_CAST_FACTOR
	# On the floor under the art's bottom edge, relative to the node.
	var feet := Vector3(0.0, -centre.y, 0.0)
	if on_hitbox:
		var bottom := centre - _camera.global_transform.basis.y * ringed * depth_scale * 0.5
		feet = Vector3(bottom.x - centre.x, -centre.y, bottom.z - centre.z)
	var flat_shadow := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), feet + Vector3(cast.x, SHADOW_LIFT, cast.y))
	if is_nan(heading):
		if sprite.billboard != BaseMaterial3D.BILLBOARD_ENABLED:
			sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sprite.transform = Transform3D(Basis(), centre)
		# Body pixels within the frame; the overhang is the rest, on the facing side.
		var body_px := tex_w * cell / width if width > 0.0 else tex_w
		var side := (tex_w - body_px) * 0.5
		# The quad is centred on the art (the border is even), so a lift of half its
		# height puts the art's bottom row, not the border under it, on the ground;
		# a hitbox body's node is already where its centre belongs.
		var lift := 0.0 if on_hitbox else tex_h * 0.5
		var cut := _wading_cut(texture, tex_h, height, cell, pad, sink) if sink > 0.0 else 0.0
		sprite.region_enabled = cut > 0.0
		if cut > 0.0:
			# The bottom rows (the border under the art, then `cut` rows of it) go,
			# and the quad shrinks to what is left. Re-centring it there keeps its
			# bottom edge where the art's feet were, so the top drops by `cut`: the
			# body sits low with its legs under the surface.
			sprite.region_rect = Rect2(0.0, 0.0, float(texture.get_width()),
				float(texture.get_height()) - pad - cut)
			lift += (pad - cut) * 0.5
		sprite.offset = Vector2(-side if flip else side, lift)
		# Billboarding is render-only, so the node's local axes are world axes.
		shadow.transform = flat_shadow
		return
	# Face the camera, turned about the frame's centre so the art's right edge points
	# where the heading's world direction lands on screen -- the flat view's turn.
	if sprite.billboard != BaseMaterial3D.BILLBOARD_DISABLED:
		sprite.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	sprite.region_enabled = false
	var view := _camera.global_transform.basis
	var along := view.transposed() * Vector3(cos(heading), 0.0, sin(heading))
	var basis := view * Basis(Vector3.BACK, -atan2(-along.y, along.x))
	sprite.offset = Vector2.ZERO
	var lift := Vector3.ZERO if on_hitbox else Vector3(0.0, height * 0.5, 0.0)
	sprite.transform = Transform3D(basis, centre + lift)
	# The node turns now, so the shadow undoes that to lie flat where it would.
	flat_shadow.origin -= lift
	shadow.transform = Transform3D(basis.inverse(), Vector3.ZERO) * flat_shadow


## How many of the art's texture rows a wading body loses under the surface: the
## flat view's Wading.SINK of its cell (of its art, when that is the shorter), scaled
## by `sink`, so a body drawn at its cell loses the same share in both views.
func _wading_cut(texture: Texture2D, art_rows: float, height: float, cell: float, pad: int,
		sink := 1.0) -> float:
	if height <= 0.0 or art_rows <= 0.0:
		return 0.0
	var cut := roundf(Wading.SINK * clampf(sink, 0.0, 1.0) * minf(cell, height) * art_rows / height)
	return clampf(cut, 0.0, float(texture.get_height() - pad * 2 - 1))


## How world directions on the ground run on screen (y down), from the camera's
## own axes, so a body walking screen-left plays its screen-left clip at any orbit.
func _screen_turn() -> Transform2D:
	var view := _camera.global_transform.basis
	return Transform2D(Vector2(view.x.x, -view.y.x), Vector2(view.x.z, -view.y.z), Vector2.ZERO)


## Where a camera-facing body `height` tall goes to be seen centred on its hit
## point `ground`, at any orbit, pitch or descent: on the camera's ray through that
## point, so both land on the same screen pixel, and just far enough along it that
## the body's bottom edge sits at STAND_LIFT instead of sinking through the floor.
func _hitbox_stand(ground: Vector3, height: float) -> Vector3:
	var view := _camera.global_transform
	var back := view.basis.z
	var toward := back
	# How much nearer the camera each unit along the ray makes the body look, which
	# shrinks its world height to keep its screen height (perspective only).
	var nearing := 0.0
	if _camera.projection == Camera3D.PROJECTION_PERSPECTIVE:
		toward = (view.origin - ground).normalized()
		var depth := (view.origin - ground).dot(back)
		if depth > 0.0:
			nearing = toward.dot(back) / depth
	var half_rise := view.basis.y.y * height * 0.5
	var climb := toward.y + half_rise * nearing
	if climb <= 0.0:
		return ground
	return ground + toward * ((half_rise + STAND_LIFT) / climb)


## The scale that keeps a body moved from `ground` to `stand` the size on screen it
## would be at `ground`: 1 in the orthographic view.
func _stand_scale(stand: Vector3, ground: Vector3) -> float:
	if stand == ground or _camera.projection != Camera3D.PROJECTION_PERSPECTIVE:
		return 1.0
	var view := _camera.global_transform
	var depth := (view.origin - ground).dot(view.basis.z)
	if depth <= 0.0:
		return 1.0
	return (view.origin - stand).dot(view.basis.z) / depth


# ── Projectiles: the flat view's shots, laid on the floor ─────────────────────

## Every shot the flat BulletRenderer draws, placed and turned exactly as it draws
## it: the same skips (melee swings, hidden shots), the same rotation (no-rotate,
## spin, angleOffset), the same wall layout and the same afterimages. Each lies on
## the floor, so it turns with the world when the camera orbits and never on its own.
func _place_projectiles(centre: Vector2) -> void:
	var now := Time.get_ticks_msec()
	var trails := 0
	var trail_budget := 0 if OS.has_feature("web") else BulletRenderer.AFTERIMAGE_BUDGET
	var visibility := BulletVisibility.of(state)
	var any_hidden := visibility.any
	var projectiles_art := content.projectiles_art
	var realm_now := state.abilities.now()
	var outlined := SpriteOutline.enabled
	var grow := 2.0 * SpriteOutline.OFFSET if outlined else 0.0
	var outline_flag := ShotBatches3D.OUTLINED if outlined else ShotBatches3D.PLAIN
	var spared := Attunement.spared_bits(state.local.effects)
	var reach_sq := ENTITY_RANGE * ENTITY_RANGE
	if _shot_art_content != content:
		_shot_art_content = content
		_shot_art.clear()
	for group_id: int in _shot_art:
		var cached: Array = _shot_art[group_id]
		if not cached[BulletRenderer.ART_SPIN].is_empty():
			cached[BulletRenderer.ART_TURN] = ProjectileArt.spun(cached[BulletRenderer.ART_SPIN], now)
	_shots.begin()
	_lit_shots.clear()
	_lit_spots.clear()
	_lit_keys.clear()
	for bullet: Projectile in state.projectiles.bullets.values():
		var traits := bullet.traits
		if traits < 0:
			traits = ProjectileKind.traits(bullet)
		# The wielder's swing animation stands in for a melee arc.
		if traits & ProjectileKind.TRAIT_MELEE_SWING or (any_hidden and visibility.hides(bullet)):
			continue
		var group_id := bullet.group_id
		var art: Array = _shot_art.get(group_id, BulletRenderer.NO_ART)
		if art.is_empty():
			art = BulletRenderer.resolve_group(content, group_id, now)
			var texture: Texture2D = art[BulletRenderer.ART_TEXTURE]
			# A sheet still loading resolves to no texture: asked again next frame.
			if texture == null or texture.get_height() <= 0:
				continue
			art.append(projectiles_art.landing_ms(group_id))
			art.append(_shots.solid_batch(art[BulletRenderer.ART_SHEET]))
			art.append(content.projectile_light_resolved(group_id))
			_shot_art[group_id] = art
		# A thrown trap shows once its throw lands (ProjectileArt.landing_ms).
		var landing_ms: int = art[SHOT_ART_LANDING]
		if landing_ms > 0 and realm_now - bullet.created_ms < landing_ms:
			continue
		var sheet: Texture2D = art[BulletRenderer.ART_SHEET]
		var region: Color = art[BulletRenderer.ART_REGION]
		var offset: float = art[BulletRenderer.ART_OFFSET]
		var size := maxf(float(bullet.size), 4.0)
		var mid := bullet.pos + Vector2(size, size) * 0.5
		var angle := bullet.angle
		var length := bullet.length
		var light: Dictionary = art[SHOT_ART_LIGHT]
		var ghost := (spared & bullet.flag_bits) != 0
		var look := ShotBatches3D.GHOST if ghost else outline_flag
		if not light.is_empty() and not ghost:
			var distance_sq := mid.distance_squared_to(centre)
			if distance_sq <= reach_sq:
				_lit_keys.append((int(distance_sq) << 16) | _lit_shots.size())
				_lit_shots.append(light)
				_lit_spots.append(mid)
		if length > 0.0 and traits & ProjectileKind.TRAIT_LINE_SEGMENT:
			# The flat view's wall: `tiles` cells spanning exactly its length, each
			# sprite turned by the group's angleOffset inside its cell. No spin: on a
			# wall it would whirl the whole line.
			var tiles := maxi(1, int(round(length / size)))
			var cell := length / float(tiles)
			var axis := Vector2(cos(angle), -sin(angle))
			var shape := Transform2D(-angle, Vector2.ZERO) 				* Transform2D(0.0, Vector2(cell, size), 0.0, Vector2.ZERO) * Transform2D(offset, Vector2.ZERO)
			for i in tiles:
				var point := mid + axis * ((float(i) + 0.5) * cell - length * 0.5)
				_emit_projectile(sheet, region, point, shape, axis, look, grow)
			continue
		if mid.distance_squared_to(centre) > reach_sq:
			continue
		var no_rotate: bool = art[BulletRenderer.ART_NO_ROTATE]
		var additive: bool = art[BulletRenderer.ART_ADDITIVE]
		var turn: float = art[BulletRenderer.ART_TURN]
		var rotation := offset if no_rotate else ((-angle + PI * 0.5 + offset + turn) if additive else turn)
		# A no-rotate or continuously spinning shot is oriented against the world, as
		# the flat view draws it, so it follows world-down; the rest follow their heading.
		var heading := Vector2.DOWN if no_rotate or not additive else Vector2(sin(angle), cos(angle))
		var afterimage: Color = art[BulletRenderer.ART_AFTERIMAGE]
		if afterimage.a > 0.0 and trails < trail_budget:
			trails += 1
			for copy: Dictionary in BulletAfterimage.plan(mid, size, angle, afterimage):
				var copy_size: float = copy["size"]
				var trail := Transform2D(rotation, Vector2(copy_size, copy_size), 0.0, Vector2.ZERO)
				var trail_origin := _projectile_origin(copy["at"], trail, BULLET_LIFT - 0.2)
				_shots.add_blended(sheet, region, Transform3D(_projectile_basis(trail, heading, trail_origin), trail_origin),
					copy["colour"])
		# A trap lying in wait lies flat on the floor even under a low camera, where
		# the moving shots stand up: stood up it read as a sign, not a trap.
		if _bullets_upright and not bullet.trap:
			_emit_projectile(sheet, region, mid, Transform2D(rotation, Vector2(size, size), 0.0, Vector2.ZERO), heading,
				look, grow)
			continue
		# Lying flat, _emit_projectile inlined: this runs for every shot on screen.
		var quad := size + grow
		var across := Vector2(cos(rotation), sin(rotation)) * quad
		var batch: ShotBatches3D.Batch = art[SHOT_ART_BATCH]
		var at := _shots.claim(batch)
		batch.multimesh.set_instance_transform(at, Transform3D(Basis(Vector3(across.x, 0.0, across.y),
			Vector3(across.y, 0.0, -across.x), Vector3.UP), Vector3(mid.x, BULLET_LIFT, mid.y)))
		batch.multimesh.set_instance_color(at, look)
		batch.multimesh.set_instance_custom_data(at, region)
	_shots.finish()


## `shape` takes the sprite's unit square (x right, y down, centred) to world pixels,
## exactly as the flat view draws it; an outlined quad is `grow` wider and taller, so
## the ring has room and the art inside stays that size. A shadow shows only under an
## upright shot: a flat one lies on its own.
func _emit_projectile(sheet: Texture2D, region: Color, xz: Vector2, shape: Transform2D, heading: Vector2,
		look: Color, grow: float, lying := false) -> void:
	var drawn := shape
	if grow > 0.0:
		drawn = Transform2D(shape.x * (1.0 + grow / shape.x.length()),
			shape.y * (1.0 + grow / shape.y.length()), shape.origin)
	var upright := _bullets_upright and not lying
	var origin := _projectile_origin(xz, shape, BULLET_LIFT, upright)
	_shots.add_solid(sheet, region, Transform3D(_projectile_basis(drawn, heading, origin, upright), origin), look)
	if upright:
		var width := shape.x.length()
		_shots.add_blended(_shadow, SHOT_SHADOW_REGION, Transform3D(SHOT_SHADOW_BASIS.scaled_local(Vector3(width, width, 1.0)),
			Vector3(xz.x, 0.2, xz.y)), SHOT_SHADOW_TINT)


## The unit quad's 3D basis for a flat-view `shape`. Flat, the shape maps straight onto
## the floor (2D x is 3D x, 2D y is 3D z). Upright (a low camera), the sprite faces
## the camera, turned in the screen plane: it turns by however much the camera bends `heading` on screen at
## `at`, so its art rotation (angleOffset, spin) stays relative to where it is seen
## going. A ZERO heading keeps the drawn orientation.
func _projectile_basis(shape: Transform2D, heading: Vector2, at := Vector3.ZERO,
		upright := _bullets_upright) -> Basis:
	var across := shape.x
	var down := shape.y
	if upright:
		var view := _camera.global_transform.basis
		if heading != Vector2.ZERO:
			var turn := _screen_heading(view, heading, at) - heading.angle()
			across = across.rotated(turn)
			down = down.rotated(turn)
		return view * Basis(Vector3(across.x, -across.y, 0.0), Vector3(-down.x, down.y, 0.0), Vector3.BACK)
	return Basis(Vector3(across.x, 0.0, across.y), Vector3(-down.x, 0.0, -down.y), Vector3.UP)


## The screen angle (y down) of a floor `heading` at `at`. Projecting a short step
## through the camera is exact under perspective, where the same floor direction
## looks different across the view; rotating by the camera's basis alone is the
## fallback when that step can't be projected (behind the camera, or end-on).
func _screen_heading(view: Basis, heading: Vector2, at: Vector3) -> float:
	var ahead := at + Vector3(heading.x, 0.0, heading.y) * HEADING_PROBE
	if _camera.is_inside_tree() and not _camera.is_position_behind(at) \
			and not _camera.is_position_behind(ahead):
		var step := _camera.unproject_position(ahead) - _camera.unproject_position(at)
		if step.length_squared() > 0.0001:
			return step.angle()
	var seen := view.transposed() * Vector3(heading.x, 0.0, heading.y)
	return atan2(-seen.y, seen.x)


## On the floor flat; upright, its base on that spot.
func _projectile_origin(xz: Vector2, shape: Transform2D, lift: float, upright := _bullets_upright) -> Vector3:
	return Vector3(xz.x, shape.y.length() * 0.5 if upright else lift, xz.y)


# ── Cast bars: over the casting player's head, as in the flat view ────────────

## The flat view draws a cast bar just over the sprite's top; on the floor that
## would sit under the standing body, so here it is a billboard pair over the head.
func _place_cast_bars() -> void:
	var abilities := state.abilities
	var used := 0
	var up := _camera.global_transform.basis.y
	for id in abilities.casts:
		var player: Dictionary = state.entities.players.get(id, {})
		if player.is_empty():
			continue
		var size := float(player.get("size", 0))
		var at := state.entities.render_position(player) + Vector2(size, size) * 0.5
		var render := float(GameConstants.PLAYER_RENDER_SIZE) * size / float(GameConstants.PLAYER_SIZE)
		# Over the head of the body, which is drawn centred on its hitbox (_hitbox_stand).
		var ground := Vector3(at.x, 0.0, at.y)
		var body := _hitbox_stand(ground, render)
		var rise := render * _stand_scale(body, ground) * 0.5 + CAST_BAR_GAP + EffectRenderer.CAST_BAR.y * 0.5
		while _cast_bars.size() < used + 2:
			_cast_bars.append(_new_cast_bar(_cast_bars.size() % 2 == 1))
		var back := _cast_bars[used]
		back.position = body + up * rise
		back.visible = true
		var fill := _cast_bars[used + 1]
		var width := EffectRenderer.CAST_BAR.x * clampf(abilities.cast_progress(id), 0.0, 1.0)
		fill.visible = width >= 1.0
		fill.region_rect = Rect2(0.0, 0.0, width, EffectRenderer.CAST_BAR.y)
		fill.offset = Vector2(-(EffectRenderer.CAST_BAR.x - width) * 0.5, 0.0)
		fill.position = back.position
		used += 2
	for i in range(used, _cast_bars.size()):
		_cast_bars[i].visible = false


func _new_cast_bar(fill: bool) -> Sprite3D:
	if _bar_texture == null:
		var image := Image.create(int(EffectRenderer.CAST_BAR.x), int(EffectRenderer.CAST_BAR.y), false,
			Image.FORMAT_RGBA8)
		image.fill(Color.WHITE)
		_bar_texture = ImageTexture.create_from_image(image)
	var sprite := Sprite3D.new()
	sprite.texture = _bar_texture
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.shaded = false
	sprite.no_depth_test = true
	sprite.pixel_size = 1.0
	sprite.modulate = EffectRenderer.CAST_FILL if fill else EffectRenderer.CAST_BACK
	sprite.region_enabled = fill
	sprite.render_priority = 1 if fill else 0
	_sprite_root.add_child(sprite)
	return sprite


# ── Ability effects: the 2D drawers, projected on the ground ──────────────────

## One effect, drawn by its type's drawer on a canvas item of its own, or by
## `part` -- one half of a standing effect.
class EffectSlot extends Node2D:
	var fx: Dictionary = {}
	var now := 0
	var part := Callable()

	func _draw() -> void:
		if not fx.is_empty():
			EffectRenderer.draw_effect(self, fx, now, part)


## The traps' trigger rings (TrapRings), on the floor under the trap sprites.
class TrapRingLayer extends Node2D:
	var state: RealmState
	var content: GameData

	func _draw() -> void:
		TrapRings.paint(self, state, content, ViewRect.of(self), Time.get_ticks_msec())


## The raised half of a standing effect (FxStanding): drawn into a canvas of its
## own and shown on a sprite planted at the effect's spot, facing the camera
## like the props.
class StandingEffect:
	var viewport: SubViewport
	var slot: EffectSlot
	var sprite: Sprite3D


func _build_effect_ground() -> void:
	_fx_viewport = SubViewport.new()
	_fx_viewport.size = Vector2i(_fx_px, _fx_px)
	_fx_viewport.transparent_bg = true
	# MSAA anti-aliases the effect renderer's vector shapes (arcs, rings, slashes) so
	# their edges read smooth instead of the jagged staircase a bare target gave -- the
	# main reason the cast animations looked coarse projected onto the 3D ground.
	_fx_viewport.msaa_2d = Viewport.MSAA_2X if OS.has_feature("web") else Viewport.MSAA_4X
	_fx_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_fx_viewport)
	_fx_camera = Camera2D.new()
	_fx_camera.zoom = Vector2(float(_fx_px) / FX_REGION, float(_fx_px) / FX_REGION)
	_fx_viewport.add_child(_fx_camera)
	# The flat view's order: effects, hit chips, particles, then rings and the debug view.
	_auras.state = state
	_auras.content = content
	# Only footprints and flattened rings lie on the floor; AuraBoards stands the rest up.
	_auras_under.ground_only = true
	_auras_under.effects = _auras
	_auras_under.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_fx_viewport.add_child(_auras_under)
	_fx_traps = TrapRingLayer.new()
	_fx_traps.state = state
	_fx_traps.content = content
	_fx_viewport.add_child(_fx_traps)
	_fx_slot_root = Node2D.new()
	_fx_viewport.add_child(_fx_slot_root)
	_fx_chips = HitBurstRenderer.new()
	_fx_chips.field = state.hit_burst.chips
	_fx_chips.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_fx_viewport.add_child(_fx_chips)
	_fx_particles = ParticleRenderer.new()
	_fx_particles.state = state
	_fx_particles.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_fx_viewport.add_child(_fx_particles)
	_fx_renderer = EffectRenderer.new()
	_fx_renderer.state = state
	_fx_renderer.include_effects = false
	_fx_renderer.cast_bars = false
	_fx_renderer.shield_footprint = true
	_fx_viewport.add_child(_fx_renderer)
	_shield_boards = ArcShieldBoards.new()
	_shield_boards.setup(_sprite_root, _fx_viewport.msaa_2d)
	add_child(_shield_boards)
	_aura_boards = AuraBoards.new()
	_aura_boards.setup(_sprite_root, _fx_viewport.msaa_2d)
	add_child(_aura_boards)
	_collision = CollisionOverlay.new()
	_collision.state = state
	_collision.content = content
	_collision.show_collision = _wants_collision
	_collision.line_width = 2.0
	_fx_viewport.add_child(_collision)

	_fx_ground = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(FX_REGION, FX_REGION)
	var material := StandardMaterial3D.new()
	material.albedo_texture = _fx_viewport.get_texture()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# A transparent 2D viewport's colours come out already multiplied by their alpha; plain
	# alpha blending multiplied them again, so soft effects (Aura glows) drew at a fraction.
	material.blend_mode = BaseMaterial3D.BLEND_MODE_PREMULT_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Plain linear, no mipmaps: the ground is viewed at a grazing angle, and the
	# default mipmapped filter drops to blurry, shimmering low mip levels there --
	# that was the grain. Linear keeps the anti-aliased vector effects smooth.
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	plane.material = material
	_fx_ground.mesh = plane
	add_child(_fx_ground)


func _update_effects(centre: Vector2) -> void:
	_place_cast_bars()
	_shield_boards.update(state)
	if state.abilities.effects.is_empty():
		_hide_standing_from(0)
	# The 16 MB ground viewport is re-rendered only while there is something to show;
	# most frames have no ground effect, so this skips the whole pass then.
	var abilities := state.abilities
	var has_fx := _collision.show_collision or not (abilities.effects.is_empty()
		and abilities.rings.is_empty() and abilities.shields.is_empty() and abilities.local_shield.is_empty()) or state.particles.count > 0 or state.hit_burst.chips.count > 0 \
		or not _auras.players.is_empty() or _auras.count > 0 or TrapRings.any(state, content)
	if has_fx:
		_fx_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_fx_camera.position = centre
		_fx_ground.position = Vector3(centre.x, FX_PLANE_LIFT, centre.y)
	elif _fx_viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS:
		# Effects just ended: one last (empty) render clears the ground, then stop.
		_fx_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	else:
		return
	_place_effect_slots(centre)
	for layer: CanvasItem in [_auras_under, _fx_traps, _fx_chips, _fx_particles, _fx_renderer, _collision]:
		layer.queue_redraw()


## The effects the flat view would draw, one per slot. An effect aimed at a target
## (a beam, dash or throw) is fixed to the world like the shots. One without is drawn
## round its owner, and what it raises above them (banners, flames, spikes, marks over
## the head) points up the flat screen -- so it is turned about its anchor with the
## orbit, keeping that up on screen beside the standing bodies.
func _place_effect_slots(centre: Vector2) -> void:
	var view := Rect2(centre - Vector2.ONE * FX_REGION * 0.5, Vector2.ONE * FX_REGION)
	var now := state.abilities.now()
	var used := 0
	var standing := 0
	for fx: Dictionary in state.abilities.effects:
		if fx["type"] in EffectRenderer.FOLLOWS_OWNER:
			EffectRenderer.follow_owner(state, fx)
		if not view.intersects(EffectRenderer.bounds(fx)) or not EffectRenderer.shown(state, fx):
			continue
		while _fx_slots.size() <= used:
			var made := EffectSlot.new()
			_fx_slot_root.add_child(made)
			_fx_slots.append(made)
		var slot := _fx_slots[used]
		slot.fx = fx
		slot.now = now
		# What stands goes on a billboard, and only its ground half stays here.
		var parts := FxStanding.parts_for(fx)
		slot.part = Callable()
		var allowed := _max_standing / 2 if fx["type"] in FxStanding.ON_BODY else _max_standing
		if not parts.is_empty() and standing < allowed:
			_stand(standing, fx, now, parts)
			standing += 1
			slot.part = parts[0]
		var anchor: Vector2 = fx["pos"]
		slot.transform = Transform2D.IDENTITY if fx["target"] != Vector2.ZERO \
			else Transform2D(-_yaw, anchor) * Transform2D(0.0, -anchor)
		slot.visible = true
		slot.queue_redraw()
		used += 1
	for i in range(used, _fx_slots.size()):
		_fx_slots[i].visible = false
		_fx_slots[i].fx = {}
	_hide_standing_from(standing)


## Stands effect `fx`'s raised half on billboard `index`: its canvas spans the
## half's reach, at the ground effects' texel density (less if that would pass
## STANDING_MAX_PX), and the sprite is planted so the canvas's ground line --
## the effect's pos -- sits on the floor.
func _stand(index: int, fx: Dictionary, now: int, parts: Array) -> void:
	while _standing.size() <= index:
		_standing.append(_new_standing())
	var standing := _standing[index]
	var reach: Vector2 = parts[2].call(fx)
	var on_body: bool = fx["type"] in FxStanding.ON_BODY
	var below := reach.y if on_body else STANDING_SINK
	var span := Vector2(reach.x * 2.0, reach.y + below)
	var scale := float(_fx_px) / FX_REGION
	scale = minf(scale, STANDING_MAX_PX / maxf(span.x, span.y))
	var px := Vector2i(maxi(1, ceili(span.x * scale)), maxi(1, ceili(span.y * scale)))
	if standing.viewport.size != px:
		standing.viewport.size = px
	var at: Vector2 = fx["pos"]
	if parts.size() > 3:
		# A thrown thing's billboard rides under it (FxStanding's anchor).
		var progress := clampf(float(now - fx["started"]) / maxf(float(fx["duration_ms"]), 1.0), 0.0, 1.0)
		at = parts[3].call(fx, progress)
	var corner := Vector2(at.x - reach.x, at.y - reach.y)
	standing.slot.transform = Transform2D(0.0, Vector2(scale, scale), 0.0, -corner * scale)
	standing.slot.fx = fx
	standing.slot.now = now
	standing.slot.part = parts[1]
	standing.slot.queue_redraw()
	standing.viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	standing.sprite.pixel_size = 1.0 / scale
	standing.sprite.offset = Vector2(0.0, px.y * 0.5 - below * scale)
	standing.sprite.position = Vector3(at.x, 0.0, at.y)
	if on_body:
		var held := _aura_stand(standing.sprite.position, span.y)
		standing.sprite.position = held[0]
		standing.sprite.pixel_size *= float(held[1])
	standing.sprite.visible = true


func _new_standing() -> StandingEffect:
	var standing := StandingEffect.new()
	standing.viewport = SubViewport.new()
	standing.viewport.transparent_bg = true
	standing.viewport.msaa_2d = _fx_viewport.msaa_2d
	add_child(standing.viewport)
	standing.slot = EffectSlot.new()
	standing.viewport.add_child(standing.slot)
	standing.sprite = Sprite3D.new()
	standing.sprite.texture = standing.viewport.get_texture()
	standing.sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# A transparent 2D viewport's colours come out already multiplied by their
	# alpha (as on the floor's effect plane): the sprite's own material blended
	# them as plain alpha, multiplying again, so every soft glow on a standing
	# effect drew as a dark, muddy smudge instead of light.
	var material := StandardMaterial3D.new()
	material.albedo_texture = standing.viewport.get_texture()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_PREMULT_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	# After the floor's effect plane, so the beam is never painted over by it.
	material.render_priority = 1
	standing.sprite.material_override = material
	_sprite_root.add_child(standing.sprite)
	return standing


func _hide_standing_from(first: int) -> void:
	for i in range(first, _standing.size()):
		var standing := _standing[i]
		if not standing.sprite.visible and standing.slot.fx.is_empty():
			continue
		standing.sprite.visible = false
		standing.slot.fx = {}
		standing.viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


# ── Ground: the 2D TileRenderer (feather-blended) projected onto the floor ─────

## The whole ground is the real 2D tile renderer -- base tiles plus the feather
## blend pass -- drawn top-down into a SubViewport and mapped onto the floor plane,
## so 3D gets the exact soft tile seams the 2D client has, lit by the omnis/sun.
func _build_projected_ground() -> void:
	_ground_viewport = SubViewport.new()
	_ground_viewport.size = Vector2i(_ground_px, _ground_px)
	_ground_viewport.transparent_bg = true
	# Static ground: re-rendered manually on move/map-change, not every frame.
	_ground_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_ground_viewport)
	_ground_camera = Camera2D.new()
	_ground_camera.zoom = Vector2.ONE * (float(_ground_px) / (_ground_half * 2.0))
	_ground_viewport.add_child(_ground_camera)
	# Under the ground, as in WorldRenderer: the ground leaves liquid cells transparent.
	_ground_liquid = LiquidRenderer.new()
	_ground_liquid.state = state
	_ground_liquid.content = content
	_ground_liquid.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ground_viewport.add_child(_ground_liquid)
	# The TileRenderer culls via ViewRect.of -> the SubViewport's current camera.
	_ground_renderer = TileRenderer.new()
	_ground_renderer.state = state
	_ground_renderer.content = content
	# Only the terrain -- props and walls are the 3D view's own billboards/boxes, so
	# painting them flat here too would double every sprite (flat + standing).
	_ground_renderer.ground_only = true
	_ground_renderer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ground_viewport.add_child(_ground_renderer)

	_ground_plane = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * _ground_half * 2.0
	var material := StandardMaterial3D.new()
	material.albedo_texture = _ground_viewport.get_texture()
	# Lit like the old floor so the omnis/sun pool on it; nearest keeps pixel-art
	# crisp; scissor so void cells discard and the sun's wall shadows land on it.
	material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.alpha_scissor_threshold = 0.5
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	plane.material = material
	_ground_plane.mesh = plane
	_ground_plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ground_plane)


## refresh() runs every frame -- it updates the chunk cache and, crucially, owns
## clearing tiles.cleared/changed_cells (the wall rebuild reads them earlier in the
## frame). The viewport is only re-rasterised when the player crosses
## GROUND_MOVE_STEP, the tiles changed, or the cache queued chunks -- it paints a
## view a few chunks a frame, and a chunk only draws when the viewport renders.
## While animated water or lava is in the region it re-renders every frame instead.
func _update_projected_ground(centre: Vector2) -> void:
	var moved := _ground_centre.distance_to(centre) >= GROUND_MOVE_STEP
	var dirty := state.tiles.cleared or not state.tiles.changed_cells.is_empty()
	if moved:
		_ground_centre = centre
		_ground_camera.position = centre
		_ground_plane.position = Vector3(centre.x, 0.0, centre.y)
	# Before the ground, while tiles.changed_cells is still populated (the ground clears it).
	var animate_liquids := state.settings.is_on("animated_liquids")
	_ground_liquid.visible = animate_liquids
	_ground_renderer.skip_liquids = animate_liquids
	if animate_liquids:
		_ground_liquid.refresh()
	_ground_renderer.refresh()
	var queued := _ground_renderer.chunks.queued + _ground_liquid.chunks.queued
	if queued != _ground_queued:
		_ground_queued = queued
		dirty = true
	if animate_liquids and _liquid_in_region():
		_ground_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	elif moved or dirty or _ground_viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS:
		_ground_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


## Whether the projected region's drawn chunks hold any liquid cell.
func _liquid_in_region() -> bool:
	var region := Rect2(_ground_centre - Vector2.ONE * _ground_half, Vector2.ONE * _ground_half * 2.0)
	return int(_ground_liquid.chunks.stats_over(region).get("tiles", 0)) > 0


# ── Dynamic lighting: an omni per glowing tile, plus one on the player ─────────

func _build_lights() -> void:
	for i in _max_lights:
		var light := OmniLight3D.new()
		light.shadow_enabled = false
		light.visible = false
		_lights.append(light)
		add_child(light)
	for i in MAX_BULLET_LIGHTS_3D:
		var light := OmniLight3D.new()
		light.light_color = BULLET_LIGHT_COLOR
		light.light_energy = BULLET_LIGHT_ENERGY * _glow_mul
		light.omni_range = BULLET_LIGHT_RANGE
		light.visible = false
		_bullet_lights.append(light)
		add_child(light)
	for i in MAX_ENEMY_LIGHTS_3D:
		var light := OmniLight3D.new()
		light.visible = false
		_enemy_lights.append(light)
		add_child(light)
	for i in MAX_AURA_LIGHTS_3D:
		var light := OmniLight3D.new()
		light.visible = false
		_aura_lights.append(light)
		add_child(light)


func _update_lighting(delta: float, centre: Vector2) -> void:
	var on := state.settings.is_on("lighting")
	var dark := on and _in_dungeon()
	var brightness := state.settings.level("scene_brightness_25d")
	if not _lit_applied or on != _lit or dark != _dark or brightness != _brightness:
		_lit = on
		_dark = dark
		_brightness = brightness
		_lit_applied = true
		_apply_lighting(on, dark)
	if not on:
		return
	_light_time += delta
	if _light_frames % LIGHT_SCAN_EVERY == 0:
		_place_lights(centre)
	_light_frames += 1
	_place_bullet_lights()
	_place_enemy_lights(centre)
	_place_aura_lights()
	for i in _lights.size():
		var light := _lights[i]
		if light.visible and light.get_meta("flickers", false):
			light.light_energy = float(light.get_meta("energy", _torch_energy)) \
				* (1.0 + 0.12 * sin(_light_time * 9.0 + i * 1.7) + 0.06 * sin(_light_time * 23.0 + i))


## The sprite fill: from the camera, scaled by how far the view faces into the sun.
func _update_fill() -> void:
	var view := -_camera.global_transform.basis.z
	var sun := -_sun.global_transform.basis.z
	var into_sun := -Vector2(view.x, view.z).normalized().dot(Vector2(sun.x, sun.z).normalized())
	_fill.global_transform.basis = _camera.global_transform.basis
	_fill.light_energy = _sun.light_energy * FILL_MATCH * clampf(into_sun, 0.0, 1.0)


## A world point `height` over the ground, through the camera exactly; null behind it.
func _world_point(world: Vector2, height: float) -> Variant:
	var point := Vector3(world.x, height, world.y)
	if _camera.is_position_behind(point):
		return null
	return _camera.unproject_position(point)


## Screen pixels per world unit at a point, across the view.
func _world_scale(world: Vector2, height: float) -> float:
	var point := Vector3(world.x, height, world.y)
	var across := _camera.global_transform.basis.x * float(TILE)
	return _camera.unproject_position(point).distance_to(_camera.unproject_position(point + across)) / float(TILE)


## Dark ambient and a low sun when lit; the old full-bright albedo when off. Both
## drop to OVERWORLD_DIM in the hub/overworld and further to DUNGEON_DIM inside a
## dungeon, so torch and candle pools carry contrast in either. The 2.5D Scene
## brightness slider scales both.
func _apply_lighting(on: bool, dark: bool) -> void:
	var dim := (DUNGEON_DIM if dark else OVERWORLD_DIM) * _brightness
	_env.ambient_light_color = AMBIENT_LIT if on else Color.WHITE
	_env.ambient_light_energy = (AMBIENT_LIT_ENERGY * dim) if on else 1.0
	_sun.light_energy = (SUN_LIT_ENERGY * dim) if on else 0.0
	if not on:
		for light in _lights:
			light.visible = false
		for light in _bullet_lights:
			light.visible = false
		for light in _enemy_lights:
			light.visible = false
		for light in _aura_lights:
			light.visible = false


## In an assembled dungeon (or a static map flagged dark) that isn't the personal
## vault -- where lighting dims.
func _in_dungeon() -> bool:
	var map_id: int = state.tiles.map_id
	if content.maps.is_vault(map_id):
		return false
	return state.tiles.dungeon_id >= 0 or content.maps.is_dark(map_id)


## The glowing tiles near the player, nearest first, one omni each.
func _place_lights(centre: Vector2) -> void:
	var previously_lit := _lit_cells
	_lit_cells = {}
	var tile := float(TILE)
	var reach := ceili(_light_range / tile)
	var origin := Vector2i(floori(centre.x / tile), floori(centre.y / tile))
	var found := []
	# Only the indexed emitter cells, filtered to the same square reach the grid
	# sweep used -- the candidate set is identical, the walk is over a handful of
	# cells instead of (2*reach+1)^2 x layers dictionary probes every scan.
	for cell in _emitter_cells:
		if absi(cell.x - origin.x) > reach or absi(cell.y - origin.y) > reach:
			continue
		var at := Vector2(cell.x + 0.5, cell.y + 0.5) * tile
		var d := at.distance_squared_to(centre)
		if previously_lit.has(cell):
			d -= LIGHT_HYSTERESIS_SQ
		for kind in _emitter_cells[cell]:
			found.append([d, at, kind, cell])
	found.sort_custom(_nearer)
	var tile_level := state.settings.level("tile_glow_25d")
	for i in _lights.size():
		var light := _lights[i]
		light.visible = i < found.size()
		if light.visible:
			var kind: Dictionary = found[i][2]
			var at: Vector2 = found[i][1]
			_lit_cells[found[i][3]] = true
			light.position = Vector3(at.x, LIGHT_HEIGHT, at.y)
			light.light_color = kind["color"]
			light.omni_range = float(kind["radius"]) * tile * LIGHT_REACH_MUL
			light.set_meta("flickers", kind["flickers"])
			light.light_energy = _torch_energy * tile_level * (_lava_energy if kind.get("lava", false) else 1.0)
			light.set_meta("energy", light.light_energy)


## The nearest wand/staff/tome bullets in flight, one travelling omni each.
func _place_bullet_lights() -> void:
	# Nearest first, sorted as packed integers: a scripted comparator is a script call
	# per comparison, and a volley of glowing shots is hundreds of them.
	_lit_keys.sort()
	var energy := BULLET_LIGHT_ENERGY * _glow_mul * state.settings.level("projectile_glow_25d")
	for i in _bullet_lights.size():
		var light := _bullet_lights[i]
		light.visible = i < _lit_keys.size()
		if light.visible:
			var shot := _lit_keys[i] & 0xFFFF
			var mid := _lit_spots[shot]
			var glow: Dictionary = _lit_shots[shot]
			light.light_energy = energy
			light.position = Vector3(mid.x, BULLET_LIGHT_HEIGHT, mid.y)
			light.light_color = glow["color"]
			light.omni_range = float(glow["radius"]) * float(TILE) * LIGHT_REACH_MUL


## The glowing enemies in range, one omni each (in roster order; few enemies glow).
func _place_enemy_lights(centre: Vector2) -> void:
	var shown := 0
	for id in state.entities.enemies:
		if shown >= _enemy_lights.size():
			break
		var enemy: Dictionary = state.entities.enemies[id]
		var light_def := content.enemy_light_resolved(int(enemy.get("enemy_id", -1)))
		if light_def.is_empty():
			continue
		var size := float(enemy.get("size", 16))
		var at: Vector2 = state.entities.render_position(enemy) + Vector2(size, size) * 0.5
		if at.distance_to(centre) > ENTITY_RANGE:
			continue
		var light := _enemy_lights[shown]
		light.visible = true
		light.position = Vector3(at.x, ENEMY_LIGHT_HEIGHT, at.y)
		light.light_color = light_def["color"]
		light.omni_range = float(light_def["radius"]) * float(TILE) * LIGHT_REACH_MUL
		var energy := ENEMY_LIGHT_ENERGY * _glow_mul * state.settings.level("enemy_glow_25d")
		if light_def.get("flickers", false):
			energy *= 1.0 + 0.12 * sin(_light_time * 9.0 + shown * 1.7) + 0.06 * sin(_light_time * 23.0 + shown)
		light.light_energy = energy
		shown += 1
	for i in range(shown, _enemy_lights.size()):
		_enemy_lights[i].visible = false


## A light for each "light" layer of the Auras drawn this frame (CosmeticEffects keeps only the
## players whose Auras show), at the body's middle like an enemy's.
func _place_aura_lights() -> void:
	var shown := 0
	for id in _aura_order():
		var record: Dictionary = _auras.players.get(id, {})
		if record.is_empty():
			continue
		var at: Vector2 = record["centre"]
		var ids: Array = record["ids"]
		for effect_id in ids.slice(0, CosmeticEffects.MAX_WORN):
			for layer: Dictionary in content.cosmetic_effect(int(effect_id)).get("layers", []):
				if shown >= _aura_lights.size() or String(layer.get("type", "")) != "light":
					continue
				var light := _aura_lights[shown]
				light.visible = true
				light.position = Vector3(at.x, ENEMY_LIGHT_HEIGHT, at.y)
				light.light_color = Color.html(String(layer.get("color", "#ffffff")))
				light.omni_range = float(layer.get("radius", 2.0)) * float(TILE) * LIGHT_REACH_MUL
				var energy := ENEMY_LIGHT_ENERGY * _glow_mul * state.settings.level("player_glow_25d") \
					* float(layer.get("energy", 0.7)) * AURA_GLOW_GAIN_3D
				if bool(layer.get("flicker", false)):
					energy *= 1.0 + 0.12 * sin(_light_time * 9.0 + shown * 1.7) + 0.06 * sin(_light_time * 23.0 + shown)
				light.light_energy = energy
				shown += 1
	for i in range(shown, _aura_lights.size()):
		_aura_lights[i].visible = false


## The wearers CosmeticEffects tracks, the local player first, then the nearest. At the
## eye (HIDE_SELF_DISTANCE) the local body is hidden, and its board (`boards`) with it.
func _aura_order(boards := false) -> Array:
	var here := state.local.render_centre()
	var others: Array = _auras.players.keys().filter(func(id: Variant) -> bool: return id != state.local.id)
	others.sort_custom(func(a: Variant, b: Variant) -> bool:
		return here.distance_squared_to(_auras.players[a]["centre"]) < here.distance_squared_to(_auras.players[b]["centre"]))
	return others if boards and _camera_distance < HIDE_SELF_DISTANCE else [state.local.id] + others


## Where an Aura board `height` tall stands to be seen centred on its wearer, and its scale.
func _aura_stand(ground: Vector3, height: float) -> Array:
	var at := _hitbox_stand(ground, height)
	return [at, _stand_scale(at, ground)]


# ── Shared sprite + texture helpers ───────────────────────────────────────────

func _sprite_node(billboard: int) -> Sprite3D:
	var sprite := Sprite3D.new()
	sprite.billboard = billboard
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	# Standing bodies (billboards) take the light so they darken away from it and
	# warm up by a torch; flat projectiles stay self-bright.
	sprite.shaded = billboard == BaseMaterial3D.BILLBOARD_ENABLED
	if sprite.shaded:
		sprite.layers = 1 | SPRITE_LIGHT_LAYER
	return sprite


func _new_shadow() -> Sprite3D:
	var sprite := Sprite3D.new()
	sprite.texture = _shadow
	sprite.shaded = false
	sprite.modulate = Color(0.0, 0.0, 0.0, 0.5)
	sprite.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	return sprite


## Nearest-first by the squared distance in slot 0. A static func so the two
## per-frame light scans don't each allocate a fresh closure every call.
static func _nearer(a: Array, b: Array) -> bool:
	return a[0] < b[0]


func _make_shadow() -> ImageTexture:
	var image := Image.create(SHADOW_SIZE, SHADOW_SIZE, false, Image.FORMAT_RGBA8)
	var centre := float(SHADOW_SIZE) * 0.5
	for y in SHADOW_SIZE:
		for x in SHADOW_SIZE:
			var distance := Vector2(x + 0.5 - centre, y + 0.5 - centre).length() / centre
			image.set_pixel(x, y, Color(0.0, 0.0, 0.0, clampf(1.0 - distance, 0.0, 1.0)))
	return ImageTexture.create_from_image(image)
