extends GutTest

## The Buy Fame panel selling from the Steam Wallet through SteamPurchaseChannel.

const CATALOGUE := {"enabled": true, "currency": "usd", "packages": [
	{"id": "fame_5k", "fame": 5000, "priceCents": 499, "label": "5,000 Fame"}]}
const ORDER := {"purchaseId": "steam_9007199254740993", "orderId": "9007199254740993"}


var fake: FakeSteamApi
var steam: SteamClient
var backend: FakeHttpBackend
var service: DataService
var panel: FamePurchasePanel


func before_each():
	fake = FakeSteamApi.new()
	steam = SteamClient.new(fake)
	add_child_autofree(steam)
	steam.set_process(false)
	backend = FakeHttpBackend.new()
	service = DataService.new()
	service.backend = backend
	service.base_url = "http://data.test"
	service.token = "tok"
	service.account_guid = "guid-1"
	add_child_autofree(service)


func _steam_panel() -> void:
	assert_true(steam.start())
	panel = FamePurchasePanel.new()
	panel.data_service = service
	panel.open_url = func(_url: String) -> bool:
		fail_test("the Steam store opens no page")
		return false
	add_child_autofree(panel)
	panel.set_process(false)
	panel.use_channel(SteamPurchaseChannel.new(service, steam))
	panel.show_catalogue(CATALOGUE)
	panel.open()
	backend.requests.clear()


func test_the_steam_store_lists_steam_prices():
	_steam_panel()
	panel._process(0.0)
	assert_eq(backend.requests[0]["url"], "http://data.test/data/steam/packages")
	assert_eq(panel._note.text, "Paid from your Steam Wallet.")


func test_buying_asks_steam_and_finalizes_on_the_overlays_answer():
	_steam_panel()
	backend.push_json(200, ORDER)
	await panel.buy("fame_5k")
	var started: Dictionary = backend.requests[0]
	assert_eq(started["url"], "http://data.test/data/account/guid-1/steam/purchase")
	assert_eq(JSON.parse_string(started["body"]), {"packageId": "fame_5k", "language": "de"})
	assert_eq(panel.phase, FamePurchasePanel.Phase.WAITING)
	assert_eq(panel.session_id, ORDER["purchaseId"])
	assert_string_contains(panel.message, "Steam overlay")
	panel._show()
	assert_false(panel._continue.visible, "nothing to reopen")
	backend.requests.clear()
	backend.push_json(200, {"status": "CREDITED"})
	steam.purchase_answered.emit("123", true)
	steam.purchase_answered.emit(ORDER["orderId"], true)
	await wait_process_frames(1)
	assert_eq(backend.requests.size(), 1, "another order's answer is not ours")
	assert_eq(backend.requests[0]["url"],
		"http://data.test/data/account/guid-1/steam/purchase/%s/finalize" % ORDER["orderId"])
	assert_eq(JSON.parse_string(backend.requests[0]["body"]), {"authorized": true})
	backend.push_json(200, {"sessionId": ORDER["purchaseId"], "status": "CREDITED", "fame": 5000,
		"packageId": "fame_5k", "accountFame": 5000})
	panel.tick(2.0)
	assert_eq(panel.phase, FamePurchasePanel.Phase.FINISHED)
	assert_eq(panel.message, "+5,000 fame added!")


func test_a_declined_order_reads_as_cancelled():
	_steam_panel()
	backend.push_json(200, ORDER)
	await panel.buy("fame_5k")
	backend.push_json(200, {"sessionId": ORDER["purchaseId"], "status": "EXPIRED"})
	panel.tick(2.0)
	assert_eq(panel.message, "Purchase cancelled. Pick a package to try again.")


func test_a_refused_steam_order_shows_steams_reason():
	_steam_panel()
	backend.push_json(409, {"reason": "Not enough funds in your Steam Wallet."})
	await panel.buy("fame_5k")
	assert_eq(panel.phase, FamePurchasePanel.Phase.BROWSING)
	assert_eq(panel.message, "Not enough funds in your Steam Wallet.")
