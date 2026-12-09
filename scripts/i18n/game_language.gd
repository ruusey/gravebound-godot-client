class_name GameLanguage
extends RefCounted

## The languages the game is translated into, and which one a player gets.
##
## Codes are locale codes, shared by TranslationServer, the interface catalogs
## (locale/<code>.po) and the data service's game-data translations
## (translations-<code>.json).

const ENGLISH := "en"
## Code -> the language's own name, as the picker lists it.
const NAMES := {
	"en": "English",
	"es": "Español",
	"pt_BR": "Português (Brasil)",
	"de": "Deutsch",
	"fr": "Français",
	"ru": "Русский",
}


## The player's saved choice; otherwise Steam's language, then the system's; otherwise English.
static func resolve(saved: String, steam_language: String, system_locale: String) -> String:
	for candidate in [saved, steam_language, system_locale]:
		var code := supported(candidate)
		if code != "":
			return code
	return ENGLISH


## The supported code a locale falls under ("es_MX" -> "es", "pt" -> "pt_BR"), or "".
static func supported(locale: String) -> String:
	if locale == "":
		return ""
	if NAMES.has(locale):
		return locale
	var language := locale.get_slice("_", 0).get_slice("-", 0).to_lower()
	for code in NAMES:
		if String(code).get_slice("_", 0) == language:
			return code
	return ""


static func apply(code: String) -> void:
	TranslationServer.set_locale(code)


## The language the interface is in now.
static func current() -> String:
	var code := supported(TranslationServer.get_locale())
	return code if code != "" else ENGLISH
