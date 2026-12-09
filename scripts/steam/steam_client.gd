class_name SteamClient
extends Node

## The Steam build's link to the Steam client, through the GodotSteam GDExtension.
##
## Only the export with the `steam` feature tag ships the addon (CI drops it into
## addons/godotsteam for that one preset), so nothing here may name the `Steam`
## class: it is looked up as an engine singleton, and every other build gets
## `available() == false` and runs exactly as before. Tests hand in a fake `api`.
##
## Signals are re-emitted in GraveBound's own terms so callers never touch the
## addon's: a Web API ticket for sign-in, and the overlay's answer to a purchase.

## The overlay answered a Steam Wallet order (MicroTxnAuthorizationResponse_t).
## order_id is a decimal string: it is a 64-bit id, and the data service sends it as text.
signal purchase_answered(order_id: String, authorized: bool)
## The overlay opened or closed.
signal overlay_toggled(active: bool)

const SINGLETON := "Steam"
const FEATURE := "steam"
## The identity the data service checks Web API tickets against.
const TICKET_IDENTITY := "gravebound"
## Set by the Steam CI job (the GodotSteam addon reads the same key); 0 lets the
## Steam client's own launch environment name the app.
const APP_ID_SETTING := "steam/initialization/app_data/app_id"
const INIT_OK := 0
const TICKET_OK := 1
const TICKET_TIMEOUT := 10.0
## The failure when Steam is relaunching the game itself; this copy just quits.
const RESTARTING := "Restarting through Steam..."
## Steam language names to the ISO 639-1 codes InitTxn wants; anything else is English.
const LANGUAGES := {"english": "en", "german": "de", "french": "fr", "spanish": "es", "latam": "es",
	"italian": "it", "portuguese": "pt", "brazilian": "pt", "russian": "ru", "polish": "pl",
	"japanese": "ja", "koreana": "ko", "schinese": "zh", "tchinese": "zh", "turkish": "tr"}

## The GodotSteam singleton, or a test fake; null outside the Steam build.
var api: Object = null
var started := false
var failure := ""

var _ticket_handle := 0
var _ticket_hex := ""
var _ticket_waiting := false


## Whether this is the Steam export: true even when Steam failed to start, so the
## build can refuse to run rather than fall back to the GitHub updater.
static func is_steam_build() -> bool:
	return OS.has_feature(FEATURE)


func _init(steam_api: Object = null) -> void:
	api = steam_api
	if api == null and Engine.has_singleton(SINGLETON):
		api = Engine.get_singleton(SINGLETON)


## Starts the Steam API. Returns false (with `failure` set) when the Steam client
## is not running or the app is not owned; the caller decides what to show.
func start() -> bool:
	if started:
		return true
	if api == null:
		failure = "The Steam add-on is missing from this build."
		return false
	var app_id := int(ProjectSettings.get_setting(APP_ID_SETTING, 0))
	# Launched outside Steam: Steam relaunches it properly and this copy must exit.
	if app_id > 0 and api.restartAppIfNecessary(app_id):
		failure = RESTARTING
		return false
	var result: Dictionary = api.steamInitEx(app_id, false)
	if int(result.get("status", -1)) != INIT_OK:
		failure = str(result.get("verbal", "Steam is not running."))
		return false
	api.get_ticket_for_web_api.connect(_on_web_api_ticket)
	api.microtransaction_auth_response.connect(_on_microtransaction)
	api.overlay_toggled.connect(func(active: bool, _user_initiated: bool, _app_id: int) -> void:
		overlay_toggled.emit(active))
	started = true
	print("[steam] started as %s (app %d)" % [persona_name(), api.getAppID()])
	return true


func available() -> bool:
	return started


func _process(_delta: float) -> void:
	if started:
		api.run_callbacks()


func persona_name() -> String:
	return str(api.getPersonaName()) if started else ""


## ISO 639-1 code of the language the player runs Steam in.
func language() -> String:
	if not started:
		return "en"
	return LANGUAGES.get(str(api.getCurrentGameLanguage()), "en")


## A fresh Web API ticket as hex, for the data service to check with Valve; "" on
## failure or timeout. Each call cancels the previous ticket.
func web_api_ticket() -> String:
	if not started:
		return ""
	if _ticket_handle != 0:
		api.cancelAuthTicket(_ticket_handle)
	_ticket_hex = ""
	_ticket_waiting = true
	_ticket_handle = int(api.getAuthTicketForWebApi(TICKET_IDENTITY))
	var waited := 0.0
	while _ticket_waiting and waited < TICKET_TIMEOUT:
		await get_tree().process_frame
		waited += get_process_delta_time()
	_ticket_waiting = false
	return _ticket_hex


## Opens a page in the Steam overlay's browser; false when the overlay is off.
func open_overlay_url(url: String) -> bool:
	if not started or not api.isOverlayEnabled():
		return false
	api.activateGameOverlayToWebPage(url, 0)
	return true


## Rich presence: the line friends see under the player's name. "" clears it.
func set_presence(text: String) -> void:
	if not started:
		return
	if text == "":
		api.clearRichPresence()
		return
	api.setRichPresence("status", text)
	api.setRichPresence("steam_display", "#Status")


func _on_web_api_ticket(auth_ticket: int, result: int, _size: int, buffer: PackedByteArray) -> void:
	if not _ticket_waiting or auth_ticket != _ticket_handle:
		return
	_ticket_waiting = false
	_ticket_hex = buffer.hex_encode() if result == TICKET_OK else ""
	if result != TICKET_OK:
		push_warning("[steam] web api ticket failed: result %d" % result)


func _on_microtransaction(_app_id: int, order_id: int, authorized: bool) -> void:
	purchase_answered.emit(str(order_id), authorized)


func _exit_tree() -> void:
	if started:
		if _ticket_handle != 0:
			api.cancelAuthTicket(_ticket_handle)
		api.steamShutdown()
