class_name PurchaseChannel
extends RefCounted

## Where the Buy Fame panel's purchases are paid: the panel lists, starts and
## watches a purchase the same way whichever store takes the money.
##
## A channel lists the packages it sells, starts a purchase as {purchaseId, url}
## (a url to open outside the game, or "" when the store asks the player itself),
## and words the parts that differ. Every purchase is then polled through the
## data service's one status endpoint, so the panel never credits anything.

var data_service: DataService


func _init(service: DataService = null) -> void:
	data_service = service


## {enabled, currency, packages}; {} on failure.
func catalogue() -> Dictionary:
	return {}


## {success, result, status}: result is {purchaseId, url} on success, the reason otherwise.
func start(_package_id: String) -> Dictionary:
	return {"success": false, "result": "No store is set up.", "status": 0}


## Where a purchase stands: {success, result} with {sessionId, status, fame, packageId, accountFame}.
func check(purchase_id: String) -> Dictionary:
	return await data_service.fame_purchase_status(purchase_id)


## The line under the packages naming who takes the payment.
func note() -> String:
	return ""


## The status line while the player pays; `opened` is whether an outside page opened.
func waiting_text(_opened: bool) -> String:
	return "Waiting for payment..."


## Shown when the store reports the purchase ended without payment.
func expired_text() -> String:
	return "Checkout expired. Pick a package to try again."


## Shown when the channel's start failed with a status, as its own words for it.
func failure_text(reason: String, status: int) -> String:
	if status == 503:
		return "Fame purchases are unavailable right now."
	return tr("Could not start checkout: %s") % reason
