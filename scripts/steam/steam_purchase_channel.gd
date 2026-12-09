class_name SteamPurchaseChannel
extends PurchaseChannel

## Fame and supporter tiers paid from the Steam Wallet: the Steam build's only store.
##
## Starting a purchase makes Steam show the order in the overlay. Its answer comes
## back as SteamClient.purchase_answered and is passed to the data service, which
## checks it with Steam and credits the fame; the panel's polling sees the result.
## The answer is only a hint: if it is lost the data service finishes the order itself.

const PACKAGES := "/data/steam/packages"

var steam: SteamClient
## The order the overlay is showing; another order's answer is not ours.
var _order := ""


func _init(service: DataService = null, steam_client: SteamClient = null) -> void:
	super(service)
	steam = steam_client
	if steam != null:
		steam.purchase_answered.connect(_on_answered)


func catalogue() -> Dictionary:
	if data_service.token == "":
		return {}
	var response: Dictionary = await data_service.send(HTTPClient.METHOD_GET, PACKAGES, "", true)
	if response["ok"] and response["body"] is Dictionary:
		return response["body"]
	return {}


func start(package_id: String) -> Dictionary:
	if data_service.token == "" or data_service.account_guid == "":
		return {"success": false, "result": "not signed in", "status": 0}
	var body := JSON.stringify({"packageId": package_id, "language": steam.language() if steam != null else "en"})
	var response: Dictionary = await data_service.send(HTTPClient.METHOD_POST,
		"/data/account/%s/steam/purchase" % data_service.account_guid, body, true)
	if not response["ok"]:
		return {"success": false, "result": str(response["error"]), "status": int(response.get("status", 0))}
	var order = response["body"]
	if not order is Dictionary or str(order.get("orderId", "")) == "":
		return {"success": false, "result": "unexpected purchase response", "status": 0}
	_order = str(order["orderId"])
	return {"success": true, "status": 200, "result": {"purchaseId": str(order.get("purchaseId", "")), "url": ""}}


func note() -> String:
	return "Paid from your Steam Wallet."


func waiting_text(_opened: bool) -> String:
	return "Approve the purchase in the Steam overlay."


func expired_text() -> String:
	return "Purchase cancelled. Pick a package to try again."


func failure_text(reason: String, status: int) -> String:
	if status == 503:
		return "Steam purchases are unavailable right now."
	return reason


## Tells the data service what the overlay said; the next poll shows where it landed.
func _on_answered(order_id: String, authorized: bool) -> void:
	if order_id != _order or _order == "":
		return
	_order = ""
	var path := "/data/account/%s/steam/purchase/%s/finalize" % [data_service.account_guid, order_id]
	var response: Dictionary = await data_service.send(HTTPClient.METHOD_POST, path,
		JSON.stringify({"authorized": authorized}), true)
	if not response["ok"]:
		push_warning("[steam] finalize %s failed: %s" % [order_id, response["error"]])
