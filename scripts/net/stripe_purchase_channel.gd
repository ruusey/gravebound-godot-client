class_name StripePurchaseChannel
extends PurchaseChannel

## Fame and supporter tiers through Stripe Checkout: the web and desktop builds'
## store. The checkout page opens outside the game.


func catalogue() -> Dictionary:
	return await data_service.fame_packages()


func start(package_id: String) -> Dictionary:
	var result: Dictionary
	if FamePurchasePanel.is_supporter_package(package_id):
		result = await data_service.supporter_checkout(package_id)
	else:
		result = await data_service.fame_checkout(package_id)
	if not result["success"]:
		return {"success": false, "result": str(result["result"]), "status": int(result.get("status", 0))}
	var checkout: Dictionary = result["result"]
	return {"success": true, "status": 200, "result": {
		"purchaseId": str(checkout.get("sessionId", "")), "url": str(checkout.get("url", ""))}}


func note() -> String:
	return "Payments by Stripe. Checkout opens in %s." % ("a new tab" if OS.has_feature("web") else "your browser")


func waiting_text(opened: bool) -> String:
	if opened:
		return "Waiting for payment... Finish checkout, then come back here."
	return "Your browser blocked the checkout tab. Press Continue to checkout."
