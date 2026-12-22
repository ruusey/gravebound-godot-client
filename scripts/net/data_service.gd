class_name DataService
extends Node

## HTTP client for the gravebound-data service.
##
## The game server authenticates against this same service during the login
## handshake, so the client only needs it to discover which characters the
## account owns -- the game server's login requires a characterUuid.
##
##   POST /admin/account/login  {email, password}      -> {accountGuid, token, expires}
##   GET  /data/account/{guid}  Authorization: <token> -> PlayerAccountDto
##   POST /data/account/{guid}/character?classId=N     -> PlayerAccountDto
##   POST /admin/account/register {email, password, accountName, guest, ...}
##   GET  /data/stats/top?count=N  -> [LeaderboardEntryDto]  (LeaderboardRequest)
##   GET  /admin/account/terms, POST /admin/account/terms/accept  (AccountTerms)
##   GET  /data/fame/packages, POST /data/account/{guid}/fame/checkout,
##   GET  /data/account/{guid}/fame/purchases/{sessionId},
##   POST /data/account/{guid}/supporter/checkout  (FamePurchasePanel)
##
## The Authorization header carries the raw token, with no Bearer prefix.

signal login_completed(success: bool, result: Variant)
signal characters_completed(success: bool, characters: Array)
signal character_created(success: bool, result: Variant)
## A request found the service down or restarting and will try again in `seconds`.
signal service_waiting(seconds: int)

## Shown when a request can't reach the service at all.
const UNREACHABLE := "Couldn't reach the account service. Try again in a moment."
## Shown for the proxy's 502/503/504 (service down, restarting or in maintenance).
const MAINTENANCE := "The server is down for maintenance. Try again in a few minutes."
## Waits between tries while the service is restarting (~20 s on a deploy): ~35 s in all.
const RESTART_RETRY_S := [2.0, 3.0, 5.0, 5.0, 10.0, 10.0]

var base_url := "http://127.0.0.1"
var account_guid := ""
var token := ""
## The last account DTO fetched (fetch_characters / create_chest), so the vault
## chest count is on hand without a second request.
var account := {}
## Defaults to a real HTTPRequest on first use; tests assign a scripted backend.
var backend: HttpBackend = null
## Seconds to wait before each retry of a request the restarting service could not
## answer. Empty means no retries; the game sets RESTART_RETRY_S.
var retry_delays_s: Array = []


func _ready() -> void:
	_ensure_backend()


## Returns {success, result} as well as emitting login_completed. Callers that
## await the call get the result directly, which avoids the race where a fast
## backend emits before the caller has attached to the signal.
func login(email: String, password: String) -> Dictionary:
	var body := JSON.stringify({"email": email, "password": password})
	var response := await send(HTTPClient.METHOD_POST, "/admin/account/login", body, false)
	if not response["ok"]:
		return _finish_login(false, response["error"])
	var payload = response["body"]
	if not payload is Dictionary or not payload.has("token"):
		return _finish_login(false, tr("The server sent an unexpected login response. Try again in a moment."))
	token = str(payload["token"])
	account_guid = str(payload.get("accountGuid", ""))
	return _finish_login(true, payload)


## Returns {success, characters}, and emits characters_completed.
func fetch_characters() -> Dictionary:
	if token == "" or account_guid == "":
		return _finish_characters(false, [])
	var response := await send(HTTPClient.METHOD_GET, "/data/account/%s" % account_guid, "", true)
	if not response["ok"]:
		return _finish_characters(false, [], response["error"])
	var payload = response["body"]
	if not payload is Dictionary:
		return _finish_characters(false, [])
	account = payload
	return _finish_characters(true, payload.get("characters", []))


## Re-reads the account DTO into `account` (no signals), so an in-game readout can
## refresh its vault count without disturbing the character-list listeners.
func refresh_account() -> void:
	if token == "" or account_guid == "":
		return
	var response := await send(HTTPClient.METHOD_GET, "/data/account/%s" % account_guid, "", true)
	if response["ok"] and response["body"] is Dictionary:
		account = response["body"]


## How many vault chests the account holds, from the last fetched DTO.
func chest_count() -> int:
	var vault: Variant = account.get("playerVault")
	return vault.size() if vault is Array else 0


## Adds a vault chest (POST /chest/new). The service enforces the cap (1 for a
## guest, 50 otherwise) and returns the updated account, so the readout refreshes
## from it. Returns {success, result}; result is the service's reason on failure
## (e.g. "Vault chest limit reached (1 max)").
func create_chest() -> Dictionary:
	if token == "" or account_guid == "":
		return {"success": false, "result": "not signed in"}
	var response := await send(HTTPClient.METHOD_POST,
		"/data/account/%s/chest/new" % account_guid, "", true)
	if not response["ok"]:
		return {"success": false, "result": response["error"]}
	if response["body"] is Dictionary:
		account = response["body"]
	return {"success": true, "result": response["body"]}


## A public build link for one of the account's characters: `fresh` makes a
## new one in place of its last, otherwise the one it has (made if none).
## Returns {success, result}, the link's URL on success, the reason on failure.
func share_build(character_uuid: String, fresh := true) -> Dictionary:
	if token == "" or account_guid == "":
		return {"success": false, "result": "not signed in"}
	var response := await send(HTTPClient.METHOD_POST if fresh else HTTPClient.METHOD_GET,
		"/data/account/%s/character/%s/share" % [account_guid, character_uuid.uri_encode()], "", true)
	if not response["ok"]:
		return {"success": false, "result": response["error"]}
	var url: String = str(response["body"].get("url", "")) if response["body"] is Dictionary else ""
	return {"success": url != "", "result": url if url != "" else "no link came back"}


## Adds a character of `class_id` to the account, as both references do:
## one POST with the class as a query parameter and no body. The reply is
## the whole account, so the result on success is its character list and
## the picker can be refilled without a second fetch; on failure it is the
## reason -- the service says "Character limit reached (15 max)" itself.
func create_character(class_id: int) -> Dictionary:
	if token == "" or account_guid == "":
		return _finish_created(false, "not signed in")
	var response := await send(HTTPClient.METHOD_POST,
		"/data/account/%s/character?classId=%d" % [account_guid, class_id], "", true)
	if not response["ok"]:
		return _finish_created(false, response["error"])
	var payload = response["body"]
	if not payload is Dictionary:
		return _finish_created(false, tr("unexpected create response: %s") % str(payload))
	return _finish_created(true, payload.get("characters", []))


## A new account, as the web client's api.register makes one: a guest gets
## the GRAVEBOUND_DEMO provision and an empty account, no character or chest.
## Returns {success, result}, the reason on failure. Signs nothing in.
func register(email: String, password: String, account_name: String, guest: bool) -> Dictionary:
	var body := JSON.stringify({"email": email, "password": password, "accountName": account_name,
		"guest": guest, "accountProvisions": [], "accountSubscriptions": []})
	var response := await send(HTTPClient.METHOD_POST, "/admin/account/register", body, false)
	if not response["ok"]:
		return {"success": false, "result": response["error"]}
	return {"success": true, "result": response["body"]}


## Changes the signed-in account's password; the session stays signed in.
## Returns {success, result}, the reason on failure.
func change_password(current: String, new_password: String) -> Dictionary:
	if token == "":
		return {"success": false, "result": "Not signed in."}
	var body := JSON.stringify({"currentPassword": current, "newPassword": new_password})
	var response := await send(HTTPClient.METHOD_POST, "/admin/account/password", body, true)
	if not response["ok"]:
		return {"success": false, "result": response["error"]}
	return {"success": true, "result": response["body"]}


## The signed-in account's {email, verified, available}; {} on failure.
## `available` is whether the service can send email at all.
func account_email() -> Dictionary:
	if token == "":
		return {}
	var response := await send(HTTPClient.METHOD_GET, "/admin/account/email", "", true)
	if not response["ok"] or not response["body"] is Dictionary:
		return {}
	return response["body"]


## Change email, step one: a code goes to the new address. {success, result}.
func change_email(current_password: String, new_email: String) -> Dictionary:
	if token == "":
		return {"success": false, "result": "Not signed in."}
	var body := JSON.stringify({"currentPassword": current_password, "newEmail": new_email})
	var response := await send(HTTPClient.METHOD_POST, "/admin/account/email/change", body, true)
	if not response["ok"]:
		return {"success": false, "result": response["error"]}
	return {"success": true, "result": response["body"]}


## A new code for the account's own unconfirmed address. {success, result}.
func resend_email_code() -> Dictionary:
	if token == "":
		return {"success": false, "result": "Not signed in."}
	var response := await send(HTTPClient.METHOD_POST, "/admin/account/email/resend", "", true)
	if not response["ok"]:
		return {"success": false, "result": response["error"]}
	return {"success": true, "result": response["body"]}


## Change email, step two: the code from the new address. {success, result};
## result is the account's email once it has changed.
func confirm_email(code: String) -> Dictionary:
	if token == "":
		return {"success": false, "result": "Not signed in."}
	var response := await send(HTTPClient.METHOD_POST, "/admin/account/email/confirm",
		JSON.stringify({"code": code}), true)
	if not response["ok"]:
		return {"success": false, "result": response["error"]}
	var payload = response["body"]
	return {"success": true, "result": str(payload.get("email", "")) if payload is Dictionary else ""}


## Forgot password, step one: asks for a code to be emailed. The service
## answers the same whether or not the email has an account.
func request_password_reset(email: String) -> Dictionary:
	var body := JSON.stringify({"email": email})
	var response := await send(HTTPClient.METHOD_POST, "/admin/account/password/forgot", body, false)
	if not response["ok"]:
		return {"success": false, "result": response["error"]}
	return {"success": true, "result": response["body"]}


## Forgot password, step two: the emailed code and the new password.
func reset_password(email: String, code: String, new_password: String) -> Dictionary:
	var body := JSON.stringify({"email": email, "code": code, "newPassword": new_password})
	var response := await send(HTTPClient.METHOD_POST, "/admin/account/password/reset", body, false)
	if not response["ok"]:
		return {"success": false, "result": response["error"]}
	return {"success": true, "result": response["body"]}


## The fame packages on sale, {enabled, currency, packages}; {} on failure.
func fame_packages() -> Dictionary:
	if token == "":
		return {}
	var response := await send(HTTPClient.METHOD_GET, "/data/fame/packages", "", true)
	if response["ok"] and response["body"] is Dictionary:
		return response["body"]
	return {}


## Starts a Stripe Checkout for one package. Returns {success, result}; result
## is {sessionId, url} on success, the service's reason otherwise (a 503 when
## purchases are switched off).
func fame_checkout(package_id: String) -> Dictionary:
	if token == "" or account_guid == "":
		return {"success": false, "result": "not signed in"}
	var body := JSON.stringify({"packageId": package_id})
	var response := await send(HTTPClient.METHOD_POST,
		"/data/account/%s/fame/checkout" % account_guid, body, true)
	if not response["ok"]:
		return {"success": false, "result": response["error"], "status": response["status"]}
	if not response["body"] is Dictionary:
		return {"success": false, "result": tr("unexpected checkout response: %s") % str(response["body"])}
	return {"success": true, "result": response["body"]}


## Starts a checkout for one supporter tier ("supporter" or "supporter_gold"). Returns
## {success, result} like fame_checkout.
func supporter_checkout(package_id: String) -> Dictionary:
	if token == "" or account_guid == "":
		return {"success": false, "result": "not signed in"}
	var response := await send(HTTPClient.METHOD_POST,
		"/data/account/%s/supporter/checkout" % account_guid, JSON.stringify({"packageId": package_id}), true)
	if not response["ok"]:
		return {"success": false, "result": response["error"], "status": response["status"]}
	if not response["body"] is Dictionary:
		return {"success": false, "result": tr("unexpected checkout response: %s") % str(response["body"])}
	return {"success": true, "result": response["body"]}


## Where a checkout stands: {sessionId, status, fame, packageId, accountFame}.
## Returns {success, result}.
func fame_purchase_status(session_id: String) -> Dictionary:
	if token == "" or account_guid == "":
		return {"success": false, "result": "not signed in"}
	var response := await send(HTTPClient.METHOD_GET,
		"/data/account/%s/fame/purchases/%s" % [account_guid, session_id.uri_encode()], "", true)
	if not response["ok"]:
		return {"success": false, "result": response["error"]}
	if not response["body"] is Dictionary:
		return {"success": false, "result": tr("unexpected status response: %s") % str(response["body"])}
	return {"success": true, "result": response["body"]}


## Drops the session, as the web client's clearSession does: what a
## refused Terms of Use leaves behind, so nothing signed in lingers.
func sign_out() -> void:
	token = ""
	account_guid = ""


func _finish_login(success: bool, result: Variant) -> Dictionary:
	login_completed.emit(success, result)
	return {"success": success, "result": result}


## On a failure, `reason` says why; `transient` marks the service being down or
## unreachable (not an error it sent), which is no reason to drop a saved session.
func _finish_characters(success: bool, characters: Array, reason := "") -> Dictionary:
	characters_completed.emit(success, characters)
	var finished := {"success": success, "characters": characters}
	if not success:
		finished["result"] = reason
		finished["transient"] = reason == MAINTENANCE or reason == UNREACHABLE
	return finished


func _finish_created(success: bool, result: Variant) -> Dictionary:
	character_created.emit(success, result)
	return {"success": success, "result": result}


func headers_for(authenticated: bool) -> PackedStringArray:
	var headers := PackedStringArray(["Content-Type: application/json", "Accept: application/json"])
	if authenticated:
		headers.append("Authorization: %s" % token)
	return headers


## Pure translation of an HTTPRequest completion into {ok, body} / {ok, error}.
static func interpret_response(http_result: int, status: int, body_bytes: PackedByteArray) -> Dictionary:
	if http_result != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "status": 0, "error": UNREACHABLE}

	var text := body_bytes.get_string_from_utf8()
	var parsed = JSON.parse_string(text)
	if status < 200 or status >= 300:
		return {"ok": false, "status": status, "error": failure_reason(status, parsed, text)}

	return {"ok": true, "body": parsed}


## A failed request in words for a player: the reason in the service's error
## object ({message, reason}), else a plain line for the status. Never the raw
## body: with the service down, that's the proxy's whole maintenance page.
static func failure_reason(status: int, parsed: Variant, text: String) -> String:
	if parsed is Dictionary:
		for key in ["reason", "message", "error"]:
			var value = parsed.get(key)
			if value is String and value.strip_edges() != "":
				return value.strip_edges()
	match status:
		429:
			return "Too many attempts. Wait a moment and try again."
		502, 503, 504:
			return MAINTENANCE
	var plain := text.strip_edges()
	if plain != "" and plain.length() <= 200 and not plain.begins_with("<") and not plain.begins_with("{"):
		return plain
	return TranslationServer.translate("Something went wrong (error %d). Try again in a moment.") % status


## Any failure text in words for a player, whoever wrote it: an older game server's
## "Failed to perform Client Login. Reason: " prefix comes off, and a raw HTML page or
## JSON error object becomes the maintenance line or the object's reason.
static func readable(text: String) -> String:
	var plain := text.strip_edges()
	const LEGACY_PREFIX := "Failed to perform Client Login. Reason:"
	if plain.begins_with(LEGACY_PREFIX):
		plain = plain.substr(LEGACY_PREFIX.length()).strip_edges()
	if plain.begins_with("<") or plain.findn("<html") != -1:
		return MAINTENANCE
	if plain.begins_with("{"):
		var parsed = JSON.parse_string(plain)
		if parsed is Dictionary:
			for key in ["reason", "message", "error"]:
				var value = parsed.get(key)
				if value is String and value.strip_edges() != "":
					return value.strip_edges()
		return TranslationServer.translate("Something went wrong. Try again in a moment.")
	if plain.begins_with("java.") or plain == "" or plain == "null":
		return TranslationServer.translate("Something went wrong. Try again in a moment.")
	return plain


## True when a request failed because the service is down or restarting and asking
## again may work. A POST is retried only when it can't have reached the service
## (no connection, or nginx's 502/503 page); a GET on any of those or a timeout.
## A 503 the service itself sends (JSON, e.g. purchases switched off) is final.
static func is_transient(method: int, raw: Array) -> bool:
	var result := int(raw[0])
	if result == HTTPRequest.RESULT_CANT_CONNECT or result == HTTPRequest.RESULT_CANT_RESOLVE:
		return true
	if result != HTTPRequest.RESULT_SUCCESS:
		return method == HTTPClient.METHOD_GET
	var status := int(raw[1])
	var proxy_page := not (raw[2] as PackedByteArray).get_string_from_utf8().strip_edges().begins_with("{")
	if status == 502 or status == 503:
		return proxy_page
	if status == 504:
		return proxy_page and method == HTTPClient.METHOD_GET
	return false


func _ensure_backend() -> void:
	if backend == null:
		backend = GodotHttpBackend.new(self)


## One request to the service, answered as {ok, body} or {ok, error}. The
## endpoints that live in files of their own go through it too.
func send(method: int, path: String, body: String, authenticated: bool) -> Dictionary:
	_ensure_backend()
	var url := base_url + path
	var raw: Array = []
	var attempt := 0
	while true:
		@warning_ignore("redundant_await")
		raw = await backend.perform(method, url, headers_for(authenticated), body)
		if attempt >= retry_delays_s.size() or not is_inside_tree() or not is_transient(method, raw):
			break
		var wait_s := float(retry_delays_s[attempt])
		attempt += 1
		service_waiting.emit(ceili(wait_s))
		await get_tree().create_timer(wait_s).timeout
	return interpret_response(raw[0], raw[1], raw[2])
