class_name BulletVisibility
extends RefCounted

## Which bullets nobody draws this frame, with every per-frame input (Blind, the
## "show other players' bullets" setting, who we are) read once up front, so the
## sprite, glow and particle passes each ask one cheap question per bullet.
##
## A bullet is hidden -- sprite, afterimage, glow, trail and impact all skip it --
## when Blind hides it, or when "Show other players' bullets" is off and the shot
## isn't ours: one the server marks PLAYER_SIDE (another player's, a companion's or a
## summon's), which it does whether or not we have loaded the shooter -- bullets load
## two tiles further out than players. Our own shots always draw, and in a PvP match
## so does every shot that may be our opponent's: those are the shots that can hit us.

## False when nothing can be hidden this frame: callers skip the per-bullet test.
var any := false

var _blind := false
var _blind_centre := Vector2.ZERO
var _others_hidden := false
var _local_id := 0
var _opponent_id := 0
var _in_match := false
var _players: Dictionary = {}


static func of(state: RealmState) -> BulletVisibility:
	var visibility := BulletVisibility.new()
	visibility._blind = Blind.active(state)
	if visibility._blind:
		visibility._blind_centre = Blind.centre(state)
	visibility._others_hidden = not state.settings.is_on("show_other_bullets")
	visibility._local_id = state.local.id
	visibility._players = state.entities.players
	var opponent := state.interactions.pvp_opponent
	visibility._in_match = opponent != ""
	if visibility._in_match and visibility._others_hidden:
		for id in visibility._players:
			if String(visibility._players[id].get("name", "")) == opponent:
				visibility._opponent_id = id
	visibility.any = visibility._blind or visibility._others_hidden
	return visibility


func hides(bullet: Projectile) -> bool:
	if not any:
		return false
	var src := bullet.src_entity_id
	if _blind and src != _local_id and not bullet.predicted:
		var half := bullet.size * 0.5
		var centre := bullet.pos + Vector2(half, half)
		if centre.distance_to(_blind_centre) > Blind.RADIUS + half:
			return true
	if not _others_hidden or src == _local_id or (_opponent_id != 0 and src == _opponent_id):
		return false
	if _in_match:
		# A shot from a shooter we haven't loaded may be the opponent's.
		return _players.has(src) or bullet.flag_bits & (1 << ProjectileKind.ALLY_PROJECTILE) != 0
	return bullet.flag_bits & (1 << ProjectileKind.PLAYER_SIDE) != 0
