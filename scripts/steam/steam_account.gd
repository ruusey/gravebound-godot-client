class_name SteamAccount
extends RefCounted

## Continue with Steam: the data service's platform sign-in endpoints, fed a fresh
## Steam Web API ticket each time (tickets are single-use).
##
##   POST /admin/account/platform/steam/login     {proof, displayName}
##        -> {linked: true, accountGuid, token, email, accountName, platformOnly} | {linked: false}
##   POST /admin/account/platform/steam/register  {proof, accountName, displayName}
##   POST /admin/account/platform/steam/link      {proof, displayName}  (signed in)
##
## A linked answer carries the same session token a password sign-in gets, so it is
## put on the DataService and everything after (Terms, characters, the game server's
## login, the store) is unchanged.

const BASE := "/admin/account/platform/steam"
const NO_TICKET := "Steam did not give a sign-in ticket. Check that Steam is online and try again."
## Names the data service accepts for a new account.
const NAME_MAX := 16
const NAME_MIN := 3


## {success, linked, result}: result is the session body when linked, else the reason.
static func sign_in(service: DataService, steam: SteamClient) -> Dictionary:
	return await _call(service, steam, "/login", {}, false)


## A new account named `account_name` for this Steam user. Same answer as sign_in.
static func register(service: DataService, steam: SteamClient, account_name: String) -> Dictionary:
	return await _call(service, steam, "/register", {"accountName": account_name}, false)


## Links the account signed in on `service` to this Steam user. {success, result}.
static func link(service: DataService, steam: SteamClient) -> Dictionary:
	if service.token == "":
		return {"success": false, "linked": false, "result": "Not signed in."}
	return await _call(service, steam, "/link", {}, true)


## The persona name cut down to a name the data service accepts, for the sign-up field.
static func suggested_name(persona: String) -> String:
	var name := ""
	for character in persona:
		if (character >= "a" and character <= "z") or (character >= "A" and character <= "Z") \
				or (character >= "0" and character <= "9") or character == "_":
			name += character
	name = name.substr(0, NAME_MAX)
	return name if name.length() >= NAME_MIN else ""


static func valid_name(name: String) -> bool:
	return name.length() >= NAME_MIN and name.length() <= NAME_MAX and suggested_name(name) == name


static func _call(service: DataService, steam: SteamClient, path: String, extra: Dictionary,
		authenticated: bool) -> Dictionary:
	var ticket: String = await steam.web_api_ticket()
	if ticket == "":
		return {"success": false, "linked": false, "result": NO_TICKET}
	var body := {"proof": ticket, "displayName": steam.persona_name()}
	body.merge(extra)
	var response: Dictionary = await service.send(HTTPClient.METHOD_POST, BASE + path, JSON.stringify(body),
		authenticated)
	if not response["ok"]:
		return {"success": false, "linked": false, "result": response["error"]}
	var payload = response["body"]
	if path == "/link":
		return {"success": true, "linked": true, "result": payload}
	if not payload is Dictionary:
		return {"success": false, "linked": false, "result": "Unexpected answer from the account service."}
	if not payload.get("linked", false):
		return {"success": true, "linked": false, "result": payload}
	service.token = str(payload.get("token", ""))
	service.account_guid = str(payload.get("accountGuid", ""))
	return {"success": true, "linked": true, "result": payload}
