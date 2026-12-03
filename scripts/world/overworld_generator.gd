class_name OverworldGenerator
extends RefCounted

## Builds a procedural overworld from a NOISE_2D terrain the way the server's
## TileManager.generateNoiseLayers does: FBM elevation and moisture with an island
## falloff, elevation bands mapped onto the terrain's zones, basin lakes, downhill
## rivers, and liquid widened into 2x2 blocks so its edges blend. Used only by the
## login backdrop, so it is trimmed: Godot's FastNoiseLite stands in for the
## server's Perlin, there are no setpieces or hordes, and the map is `size` tiles a
## side -- the noise is sampled in map-relative coordinates, so the realm keeps its
## layout in less ground.
##
## Output tile layers are keyed exactly like TileMapState: layer 0 is the base,
## layer COLLISION_LAYER the decorations, each a { Vector2i(col, row): tileId }.

const BASE_LAYER := 0
const COLLISION_LAYER := GameConstants.COLLISION_LAYER
const NO_ZONE := -1
## Microseconds of work between pauses when generating behind a live screen.
const SLICE_USEC := 8000

var _terrain: Dictionary
var _content: GameData
var _size: int
var _rng := RandomNumberGenerator.new()
var _zones: Array = []
var _palettes := {}        # tile group ordinal -> TerrainPalette
var _zone_palettes: Array = []   # zone index -> its TerrainPalette
var _fallback_palette: TerrainPalette
var _bands := PackedFloat32Array()   # cumulative band depth per zone; -1 for a non-band zone
var _overlays: Array = []  # [zone index, elevMin, elevMax, moistureMin, moistureMax]
var _legacy_bands := false
var _liquid_ids := {}      # tileId -> bool
var _pause := Callable()
var _slice_start := 0

var _elevation := PackedFloat32Array()
var _moisture := PackedFloat32Array()
var _base := PackedInt32Array()
var _collision := PackedInt32Array()
var _liquid := PackedByteArray()
var _zone_of := PackedInt32Array()


static func is_overworld(terrain: Dictionary) -> bool:
	return String(terrain.get("biomeMode", "")).to_upper() == "NOISE_2D" \
		and not terrain.get("zones", []).is_empty() and not terrain.get("tileGroups", []).is_empty()


func _init(terrain: Dictionary, content: GameData, size: int, seed_value: int = 0) -> void:
	_terrain = terrain
	_content = content
	_size = maxi(16, size)
	if seed_value != 0:
		_rng.seed = seed_value
	_zones = terrain.get("zones", [])
	for group in terrain.get("tileGroups", []):
		var palette := TerrainPalette.new(group, content)
		_palettes[int(group.get("ordinal", 0))] = palette
		if _fallback_palette == null:
			_fallback_palette = palette
	for zone in _zones:
		_zone_palettes.append(_palettes.get(int(zone.get("tileGroupOrdinal", 0)), _fallback_palette))
	_index_bands()


## {layers, width, height, tile_size, terrain_id, name, spawns}. spawns are
## [{enemy_id, cell}] drawn from each zone's enemy group at the terrain's density.
## With a `pause` (returning a signal to await, such as a frame), the work is
## handed back every SLICE_USEC so the screen behind it keeps its frame rate;
## without one it runs straight through and the await returns at once.
func generate(pause := Callable()) -> Dictionary:
	_pause = pause
	_slice_start = Time.get_ticks_usec()
	var cells := _size * _size
	_elevation.resize(cells)
	_moisture.resize(cells)
	_base.resize(cells)
	_collision.resize(cells)
	_liquid.resize(cells)
	_zone_of.resize(cells)
	_base.fill(0)
	_collision.fill(0)
	_liquid.fill(0)
	_zone_of.fill(NO_ZONE)

	var sea_level := _param("seaLevel", 0.34)
	var water_id := int(_param("waterTileId", 5))
	if not _content.tiles.has(water_id):
		water_id = 0
	await _fill_fields()
	await _lay_ground(sea_level, water_id)
	if water_id > 0:
		await _carve_lakes(sea_level, _param("lakeDepth", 0.012), water_id)
		_carve_rivers(sea_level, water_id)
	await _widen_liquid()

	var tile_size := int(_terrain.get("tileSize", GameConstants.TILE_SIZE))
	var base: Dictionary = await _to_layer(_base)
	var collision: Dictionary = await _to_layer(_collision)
	return {
		"layers": {BASE_LAYER: base, COLLISION_LAYER: collision},
		"width": _size,
		"height": _size,
		"tile_size": tile_size if tile_size > 0 else GameConstants.TILE_SIZE,
		"terrain_id": int(_terrain.get("terrainId", -1)),
		"name": String(_terrain.get("name", "")),
		"spawns": _spawns(),
	}


## Hands the frame back once a slice of work has run, when there is a pause.
func _breathe() -> void:
	if not _pause.is_valid() or Time.get_ticks_usec() - _slice_start < SLICE_USEC:
		return
	await _pause.call()
	_slice_start = Time.get_ticks_usec()


## A terrain parameter, or the server's default when it is unset or zero.
func _param(key: String, fallback: float) -> float:
	var value := float(_terrain.get(key, 0.0))
	return value if value > 0.0 else fallback


func _noise(seed_value: int, octaves: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_PERLIN
	noise.frequency = 1.0
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = octaves
	noise.fractal_lacunarity = 2.0
	noise.fractal_gain = 0.5
	return noise


func _fill_fields() -> void:
	var octaves := int(_param("noiseOctaves", 6))
	var elev_freq := _param("elevFrequency", 3.5)
	var moist_freq := _param("moistFrequency", 2.5)
	var island := _param("islandStrength", 0.98)
	var elev_noise := _noise(_rng.randi(), octaves)
	var moist_noise := _noise(_rng.randi(), octaves)
	var centre := _size / 2.0
	for row in _size:
		var ny := float(row) / _size
		var dy := (row - centre) / centre
		for col in _size:
			var nx := float(col) / _size
			var dx := (col - centre) / centre
			var ev := elev_noise.get_noise_2d(nx * elev_freq, ny * elev_freq) * 0.5 + 0.5
			var falloff := pow(minf(1.0, sqrt(dx * dx + dy * dy)), 2.4) * island
			var index := row * _size + col
			_elevation[index] = clampf(ev - falloff + 0.31, 0.0, 1.0)
			_moisture[index] = moist_noise.get_noise_2d(nx * moist_freq + 11.3, ny * moist_freq + 7.1) * 0.5 + 0.5
		await _breathe()


func _lay_ground(sea_level: float, water_id: int) -> void:
	for index in _size * _size:
		if index % _size == 0:
			await _breathe()
		var e := _elevation[index]
		if e < sea_level:
			if water_id > 0:
				_set_liquid(index, water_id)
			continue
		var zone := zone_for(e, _moisture[index], sea_level)
		_zone_of[index] = zone
		var palette: TerrainPalette = _zone_palettes[zone] if zone != NO_ZONE else _fallback_palette
		if palette == null:
			continue
		var ground := palette.ground
		if not ground.is_empty():
			var pick := _rng.randi_range(0, ground.size() - 1)
			var rarity := palette.ground_rarity[pick]
			if not (rarity > 0.0 and _rng.randf() <= rarity):
				pick = 0
			# Tall art stands on the collision layer over the group's first flat
			# tile, as the server's placeGround: on the base layer the floor south
			# of it would hide its face.
			if palette.ground_tall[pick] != 0 and palette.flat_floor > 0:
				_base[index] = palette.flat_floor
				_collision[index] = ground[pick]
			else:
				_base[index] = ground[pick]
		var decorations := palette.decorations
		if not decorations.is_empty():
			var deco := _rng.randi_range(0, decorations.size() - 1)
			var deco_rarity := palette.decoration_rarity[deco]
			if deco_rarity > 0.0 and _rng.randf() <= deco_rarity:
				_collision[index] = decorations[deco]


## The zones' weighted bands and overlay windows, read once rather than per cell.
func _index_bands() -> void:
	var total := 0.0
	for zone in _zones:
		total += maxf(0.0, float(zone.get("bandWeight", 0.0)))
	_legacy_bands = total <= 0.0
	_bands.resize(_zones.size())
	var acc := 0.0
	for i in _zones.size():
		var zone: Dictionary = _zones[i]
		var weight := float(zone.get("bandWeight", 0.0))
		if weight > 0.0:
			acc += weight / total
			_bands[i] = acc
			continue
		_bands[i] = -1.0
		var lo := float(zone.get("elevMin", 0.0))
		var hi := float(zone.get("elevMax", 0.0))
		if hi > lo:
			_overlays.append([i, lo, hi, float(zone.get("moistureMin", 0.0)), float(zone.get("moistureMax", 0.0))])


## The zone index for a land cell, as the server's zoneForElevation: weighted base
## bands from the peak down, overlay zones winning inside their elevation and
## moisture windows, and equal-count banding for terrains with no band weights.
func zone_for(e: float, moisture: float, sea_level: float) -> int:
	if _zones.is_empty():
		return NO_ZONE
	if e < sea_level:
		return _zones.size() - 1
	var t := (e - sea_level) / maxf(1e-4, 1.0 - sea_level)
	if _legacy_bands:
		return clampi(int((1.0 - t) * _zones.size()), 0, _zones.size() - 1)
	for overlay in _overlays:
		if t >= overlay[1] and t < overlay[2] and moisture >= overlay[3] and moisture <= overlay[4]:
			return overlay[0]
	var depth := 1.0 - t
	var base := NO_ZONE
	for i in _bands.size():
		if _bands[i] < 0.0:
			continue
		base = i
		if depth < _bands[i]:
			return i
	return base if base != NO_ZONE else _zones.size() - 1


## Floods land cells notably below their 5x5 neighbourhood. The neighbourhood mean
## comes off a summed-area table, so the pass stays linear in the map's area.
func _carve_lakes(sea_level: float, lake_depth: float, water_id: int) -> void:
	var stride := _size + 1
	var sums := PackedFloat32Array()
	sums.resize(stride * stride)
	for row in _size:
		var running := 0.0
		for col in _size:
			running += _elevation[row * _size + col]
			sums[(row + 1) * stride + col + 1] = sums[row * stride + col + 1] + running
	var ceiling := sea_level + (1.0 - sea_level) * 0.45
	for row in range(2, _size - 2):
		for col in range(2, _size - 2):
			var here := _elevation[row * _size + col]
			if here < sea_level or here > ceiling:
				continue
			var top := (row - 2) * stride
			var bottom := (row + 3) * stride
			var rim := (sums[bottom + col + 3] - sums[top + col + 3] - sums[bottom + col - 2] + sums[top + col - 2]) / 25.0
			if here < rim - lake_depth:
				_set_liquid(row * _size + col, water_id)
		await _breathe()


## Rivers from high ground along the steepest descent to the sea: two tiles wide at
## the source, three over the downstream half. The count scales with the map, so a
## smaller backdrop realm isn't crossed by the full realm's rivers.
func _carve_rivers(sea_level: float, water_id: int) -> void:
	var full_width := maxf(1.0, float(_terrain.get("width", _size)))
	var count := maxi(1, roundi(_param("riverCount", 22) * _size / full_width))
	var start_elev := sea_level + (1.0 - sea_level) * 0.6
	var made := 0
	var tries := 0
	while made < count and tries < count * 40:
		tries += 1
		var x := 4 + _rng.randi_range(0, _size - 9)
		var y := 4 + _rng.randi_range(0, _size - 9)
		if _elevation[y * _size + x] < start_elev:
			continue
		var source := _elevation[y * _size + x]
		var steps := 0
		while steps < _size * 2:
			steps += 1
			var here := _elevation[y * _size + x]
			if here < sea_level:
				break
			var from := -1 if here - sea_level < (source - sea_level) * 0.5 else 0
			for dy in range(from, 2):
				for dx in range(from, 2):
					var ry := y + dy
					var rx := x + dx
					if ry >= 0 and rx >= 0 and ry < _size and rx < _size:
						_set_liquid(ry * _size + rx, water_id)
			var best := here
			var next := Vector2i(x, y)
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var ny := y + dy
					var nx := x + dx
					if nx < 0 or ny < 0 or nx >= _size or ny >= _size:
						continue
					if _elevation[ny * _size + nx] < best:
						best = _elevation[ny * _size + nx]
						next = Vector2i(nx, ny)
			if next == Vector2i(x, y):
				break
			x = next.x
			y = next.y
		made += 1


## Liquid blends with its neighbours, so a one-tile strand or two pools touching
## only at a corner never joins cleanly: grows every liquid cell into a full 2x2
## block and fills corner-only touches, copying the liquid beside it. Mirrors the
## server's widenLiquid; it only ever adds liquid, so it settles.
func _widen_liquid() -> void:
	var size := _size
	var changed := true
	var pass_count := 0
	while changed and pass_count < 6:
		pass_count += 1
		changed = false
		for y in size - 1:
			var row := y * size
			for x in size - 1:
				var i := row + x
				var a := _liquid[i] != 0
				var d := _liquid[i + size + 1] != 0
				if a == d and _liquid[i + 1] == _liquid[i + size] and a != (_liquid[i + 1] != 0):
					_fill_block(i, _base[i] if a else _base[i + 1])
					changed = true
			await _breathe()
		for y in size:
			await _breathe()
			for x in size:
				var i := y * size + x
				if _liquid[i] == 0:
					continue
				# Most liquid is open sea, the top-left of its own full block.
				if x + 1 < size and y + 1 < size and _liquid[i + 1] != 0 \
						and _liquid[i + size] != 0 and _liquid[i + size + 1] != 0:
					continue
				var best := -1
				var best_count := -1
				for corner in [i - size - 1, i - size, i - 1, i]:
					var x0: int = corner % size if corner >= 0 else -1
					if corner < 0 or x0 + 1 >= size or corner + size + 1 >= size * size \
							or x0 > x or x0 < x - 1:
						continue
					var count: int = _liquid[corner] + _liquid[corner + 1] + _liquid[corner + size] + _liquid[corner + size + 1]
					if count == 4:
						best = -1
						break
					if count > best_count:
						best_count = count
						best = corner
				if best >= 0:
					_fill_block(best, _base[i])
					changed = true


## Liquid into the dry cells of the 2x2 block whose top-left cell is `corner`.
func _fill_block(corner: int, tile_id: int) -> void:
	for i in [corner, corner + 1, corner + _size, corner + _size + 1]:
		if _liquid[i] == 0:
			_set_liquid(i, tile_id)


## Liquid in a cell, clearing whatever decoration stood there.
func _set_liquid(index: int, tile_id: int) -> void:
	_base[index] = tile_id
	_collision[index] = 0
	_liquid[index] = 1 if _is_liquid(tile_id) else 0


func _is_liquid(tile_id: int) -> bool:
	if not _liquid_ids.has(tile_id):
		_liquid_ids[tile_id] = _content.tile_is_liquid(tile_id)
	return _liquid_ids[tile_id]


## Enemies at the terrain's density on open land, each from its zone's enemy group.
func _spawns() -> Array:
	var density := float(_terrain.get("enemyDensity", 0.0))
	var pools := {}
	for group in _terrain.get("enemyGroups", []):
		var known: Array = []
		for id in group.get("enemyIds", []):
			if _content.enemies.has(int(id)):
				known.append(int(id))
		pools[int(group.get("ordinal", -1))] = known
	var spawns: Array = []
	if density <= 0.0:
		return spawns
	for index in _size * _size:
		var zone := _zone_of[index]
		if zone == NO_ZONE or _liquid[index] != 0 or _collision[index] != 0:
			continue
		if _rng.randf() >= density:
			continue
		var pool: Array = pools.get(int(_zones[zone].get("enemyGroupOrdinal", -1)), [])
		if pool.is_empty():
			continue
		spawns.append({"enemy_id": pool[_rng.randi_range(0, pool.size() - 1)],
			"cell": Vector2i(index % _size, index / _size)})
	return spawns


func _to_layer(grid: PackedInt32Array) -> Dictionary:
	var layer := {}
	for index in grid.size():
		if index % _size == 0:
			await _breathe()
		if grid[index] > 0:
			layer[Vector2i(index % _size, index / _size)] = grid[index]
	return layer
