class_name SteamPresence
extends RefCounted

## What Steam friends see under the player's name, following the session.
## The "#Status" token is defined in steam/rich_presence_english.vdf, uploaded
## to Steamworks under Rich Presence Localization.

const CHOOSING := "Choosing a character"
const PLAYING := "In the realm"


## `session` is a SessionController, or anything with its entered_realm and died signals.
static func follow(steam: SteamClient, session: Object) -> void:
	steam.set_presence(CHOOSING)
	session.entered_realm.connect(func(_response: Dictionary) -> void: steam.set_presence(PLAYING))
	session.died.connect(func(_player_name: String, _grave: Dictionary) -> void: steam.set_presence(CHOOSING))
