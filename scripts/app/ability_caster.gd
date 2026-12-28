class_name AbilityCaster
extends RefCounted

## Casts a hotbar ability at a point in the world.
##
## The gates are the web client's `tryUseAbility`, and every one is there
## because the server refuses silently: a global second between casts, the
## slot's own cooldown, the mana cost, and the ability's reach, which pulls
## the point in before it is sent -- the server clamps the same way, so a
## projectile predicted from the clamped point is the one that arrives.
##
## Mana is taken optimistically. The server's PlayerStatePacket restores it
## on a refusal, and without the deduction a spammed key sends a cast the
## server will drop for every frame the key is down.

## The shortest gap between any two casts: just enough to swallow a doubled
## key press, short enough to chain abilities (Lunge into Riposte).
const GLOBAL_COOLDOWN_MS := 75
## How often a raised arc shield may send the cursor, and how far it must move.
const AIM_SEND_MS := 33
const AIM_SEND_PX := 1.0

var state: RealmState
var client: GraveBoundClient
var content: GameData
## Supplies the aim point; any Node2D in the world will do.
var aim_source: Node2D
## The touch controls' point to cast at, when they are on; INF, or unset,
## leaves it to the mouse.
var aim_point: Callable = Callable()
## In 3D, the mouse's world point on the ground through the orbited camera; the
## 2D camera's get_global_mouse_position is wrong there. Returns a Vector2, or
## null to fall back to the 2D mouse. Mirrors PlayerInput.world_mouse.
var world_mouse: Callable = func() -> Variant: return null

var _aim_sent := Vector2.INF
var _aim_sent_at := 0


func _init(realm_state: RealmState, net_client: GraveBoundClient, game_data: GameData,
		source: Node2D) -> void:
	state = realm_state
	client = net_client
	content = game_data
	aim_source = source


func cast_at_cursor(slot: int) -> bool:
	return cast(slot, cursor())


## The world point the player is aiming at: touch, 3D ground, or 2D mouse.
func cursor() -> Vector2:
	var at: Vector2 = aim_point.call() if aim_point.is_valid() else Vector2.INF
	if at == Vector2.INF:
		var world: Variant = world_mouse.call()
		at = world if world is Vector2 else aim_source.get_global_mouse_position()
	return at


## Each frame: while an arc shield is raised, tell the server where the cursor
## is (only when it moved, at most every AIM_SEND_MS) and drift the drawn arc
## after it at the shield's own pace, as the server does.
func track_shield_aim(delta: float) -> void:
	var abilities := state.abilities
	# The renderer has no game data, so each shown shield carries its arc's shape.
	for shown in abilities.shields.values():
		if not shown.has("shape") and content != null:
			shown["shape"] = content.abilities.arc_shield(int(shown["ability"]))
	var shield_id := _raised_shield()
	if shield_id == 0:
		abilities.local_shield = {}
		_aim_sent = Vector2.INF
		return
	var at := cursor()
	if int(abilities.local_shield.get("ability", 0)) != shield_id:
		abilities.local_shield = {"ability": shield_id, "shape": content.abilities.arc_shield(shield_id)}
	abilities.local_shield["aim"] = at
	ArcShield.follow(abilities.local_shield, state.local.centre(), at, abilities.local_shield["shape"], delta * 1000.0)
	var now := abilities.now()
	if now - _aim_sent_at < AIM_SEND_MS or at.distance_to(_aim_sent) < AIM_SEND_PX:
		return
	client.send("AbilityAimPacket", {"posX": at.x, "posY": at.y})
	_aim_sent = at
	_aim_sent_at = now


## The switched-on toggle in the local hotbar with an ARC_SHIELD, or 0.
func _raised_shield() -> int:
	if content == null or not client.is_in_game():
		return 0
	for slot in AbilityCatalog.SLOTS:
		if not state.abilities.toggled[slot]:
			continue
		var id := content.abilities.hotbar_id(state.local.class_id, slot)
		if not content.abilities.arc_shield(id).is_empty():
			return id
	return 0


func cast(slot: int, target: Vector2) -> bool:
	if content == null or not client.is_in_game() or slot < 0 or slot >= AbilityCatalog.SLOTS:
		return false
	if LocalPlayer.SILENCED in state.local.effects:
		return false
	var abilities := state.abilities
	var now := abilities.now()
	if now < abilities.global_until or abilities.on_cooldown(slot):
		return false
	var id := content.abilities.hotbar_id(state.local.class_id, slot)
	var definition := content.abilities.ability(id)
	if definition.is_empty():
		return false
	var cost := int(definition.get("mpCost", 0))
	# Switching a toggle off is free.
	if cost > 0 and state.local.mana < cost and not abilities.toggled[slot]:
		return false

	var centre := state.local.centre()
	target = content.abilities.clamp_target(id, centre, target)
	client.send("UseAbilityPacket", {"posX": target.x, "posY": target.y, "abilityIndex": slot})
	Sfx.ability(definition)

	# The cast pose, aimed where the cast went; a self-cast faces front.
	state.local.face_toward(target - centre)
	state.local.attack.begin(target - centre)
	abilities.global_until = now + GLOBAL_COOLDOWN_MS
	var invested: int = abilities.invested[slot]
	abilities.fire_volley(slot, content.abilities.shots(id, invested),
		content.abilities.volley_gap_ms(id) + content.abilities.cast_ms(id, invested),
		content.abilities.reuse_ms(id, invested,
			EquipmentBonus.cooldown_reduction(state.local.inventory.equipment(), content)))
	if not abilities.toggled[slot]:
		state.local.mana = maxi(0, state.local.mana - cost)
	var reach := int(definition.get("maxCastRange", 0))
	if reach > 0:
		abilities.show_ring(centre, float(reach))
	_predict(id, centre, target)
	return true


## The projectiles the cast fires, drawn now rather than a round trip later,
## exactly where the server puts them (ServerAbilityHelper): a TARGET_PLAYER
## projectile leaves the caster's centre, anything else is placed at the
## point, each centred there by its own size, and every one is turned by the
## aim plus its preset angle -- a trap laid at the point too. The server's
## copy claims this one by its angle, so a heading off by more than the
## claim's tolerance left both on screen: two traps, a little apart and
## turned differently. A homing shot is left to the server, whose copy would
## otherwise snap and flip the prediction the moment it arrived.
func _predict(ability_id: int, centre: Vector2, target: Vector2) -> void:
	var group_id := content.abilities.projectile_group(ability_id)
	if group_id == 0:
		return
	var definitions := content.projectiles_in_group(group_id)
	if definitions.is_empty():
		return
	var shot := state.projectiles.claim_shot_number()
	var aimed := ProjectileAngle.aim(centre, target)
	var now := state.abilities.now()
	for i in definitions.size():
		var definition: Dictionary = definitions[i]
		# A JSON flag is a float, and `in` is type-strict.
		if ProjectileKind.HOMING in Array(definition.get("flags", [])).map(func(flag: Variant) -> int: return int(flag)):
			continue
		var at_caster := int(definition.get("positionMode", 0)) == 0
		var half := Vector2.ONE * float(int(definition.get("size", 8)) / 2)
		var origin := (centre if at_caster else target) - half
		var angle := float(definition.get("angle", 0.0)) + aimed
		var local_id := -(shot * 100 + i)
		state.projectiles.add_prediction(local_id, Projectile.predicted_shot(local_id, group_id, origin,
			angle, definition, now))
