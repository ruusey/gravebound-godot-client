class_name VaultChestPurchase
extends RefCounted

## The vault-chest price the home-screen button and the vault tile confirm before spending.
## Mirrors the data service's flat CHEST_FAME_COST (PlayerDataService).

const FAME_COST := 10000


static func button_text(label: String) -> String:
	return TranslationServer.translate("%s - %s fame") % [TranslationServer.translate(label), Mastery.thousands(FAME_COST)]


static func confirm(popup: ConfirmPopup, service: DataService, on_confirm: Callable) -> void:
	var fame := int(service.account.get("accountFame", 0))
	var chests := service.chest_count()
	popup.request(TranslationServer.translate("You have %d vault chest. Buy another for %s fame? You have %s fame." if chests == 1
		else "You have %d vault chests. Buy another for %s fame? You have %s fame.") % [chests,
		Mastery.thousands(FAME_COST), Mastery.thousands(fame)], "Buy", on_confirm)
