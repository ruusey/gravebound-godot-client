class_name FakeSteamApi
extends RefCounted

## The parts of the GodotSteam singleton SteamClient uses, scripted for tests.

signal get_ticket_for_web_api(auth_ticket: int, result: int, ticket_size: int, ticket_buffer: PackedByteArray)
signal microtransaction_auth_response(app_id: int, order_id: int, authorized: bool)
signal overlay_toggled(active: bool, user_initiated: bool, app_id: int)

var init_status := 0
var presence := {}
var overlay_pages: Array = []
var cancelled: Array = []


func restartAppIfNecessary(_app_id: int) -> bool:
	return false


func steamInitEx(_app_id: int, _embed: bool) -> Dictionary:
	return {"status": init_status, "verbal": "Steam is not running."}


func run_callbacks() -> void:
	pass


func getPersonaName() -> String:
	return "Grave Digger!"


func getAppID() -> int:
	return 480


func getCurrentGameLanguage() -> String:
	return "german"


func getAuthTicketForWebApi(_identity: String) -> int:
	return 7


func cancelAuthTicket(handle: int) -> void:
	cancelled.append(handle)


func isOverlayEnabled() -> bool:
	return true


func activateGameOverlayToWebPage(url: String, _mode: int) -> void:
	overlay_pages.append(url)


func setRichPresence(key: String, value: String) -> bool:
	presence[key] = value
	return true


func clearRichPresence() -> void:
	presence.clear()


func steamShutdown() -> void:
	pass
