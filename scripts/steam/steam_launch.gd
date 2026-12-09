class_name SteamLaunch
extends RefCounted

## Starting the Steam build: the Steam API comes up first, or the game does not
## run. Other builds get null and carry on as before.

const TITLE := "Steam"
const NEEDS_STEAM := "GraveBound on Steam needs the Steam client.\n\nStart Steam, then launch GraveBound from your Library."


## The started SteamClient, a child of `parent`; null outside the Steam build. When
## Steam will not start, a dialog says so and the game quits once it is closed.
static func start(parent: Node) -> SteamClient:
	if not SteamClient.is_steam_build():
		return null
	var steam := SteamClient.new()
	parent.add_child(steam)
	if steam.start():
		return steam
	push_warning("[steam] not started: %s" % steam.failure)
	if steam.api != null and steam.failure == SteamClient.RESTARTING:
		parent.get_tree().quit()
		return null
	_refuse(parent, steam.failure)
	return null


static func _refuse(parent: Node, reason: String) -> void:
	var dialog := AcceptDialog.new()
	dialog.title = TITLE
	dialog.dialog_text = "%s\n\n(%s)" % [NEEDS_STEAM, reason]
	dialog.exclusive = true
	dialog.unresizable = true
	dialog.get_ok_button().text = "Quit"
	dialog.confirmed.connect(parent.get_tree().quit)
	dialog.close_requested.connect(parent.get_tree().quit)
	parent.get_tree().root.add_child.call_deferred(dialog)
	dialog.popup_centered.call_deferred(Vector2i(460, 200))
