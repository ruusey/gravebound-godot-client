class_name SteamSignIn
extends VBoxContainer

## Continue with Steam, above the email form in the Steam build.
##
## A Steam user already linked to an account is signed straight in. One who is
## not gets two ways on: pick a name for a new account, or sign in with an email
## below, after which that account is linked to Steam (link_pending).

## A linked account is signed in on the DataService; `session` is the service's answer.
signal signed_in(session: Dictionary)
signal status_changed(text: String, is_error: bool)

const GOLD := Color("f0d890")
const NEW_HINT := "New to GraveBound? Pick a name for your account:"
const LINK_HINT := "Already play on the web or desktop? Sign in with your email below to link it to Steam."

var data_service: DataService
var steam: SteamClient
## Set once Steam said this user has no account: the next email sign-in links it.
var link_pending := false

var continue_button: Button
var name_field: LineEdit
var create_button: Button
var _choices: VBoxContainer


func _init(service: DataService = null, steam_client: SteamClient = null) -> void:
	data_service = service
	steam = steam_client


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	continue_button = Button.new()
	continue_button.text = "Continue with Steam"
	continue_button.pressed.connect(continue_with_steam)
	add_child(continue_button)
	_choices = VBoxContainer.new()
	_choices.add_theme_constant_override("separation", 6)
	_choices.visible = false
	add_child(_choices)
	var hint := HudWidgets.label(NEW_HINT, 13, GOLD)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_choices.add_child(hint)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_choices.add_child(row)
	name_field = LineEdit.new()
	name_field.placeholder_text = "account name"
	name_field.max_length = SteamAccount.NAME_MAX
	name_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_field.text_submitted.connect(func(_text: String) -> void: create_account())
	row.add_child(name_field)
	create_button = Button.new()
	create_button.text = "Create account"
	create_button.pressed.connect(create_account)
	row.add_child(create_button)
	var link_hint := HudWidgets.label(LINK_HINT, 12, InventoryLayout.HEADING_COLOUR)
	link_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_choices.add_child(link_hint)
	_choices.add_child(HSeparator.new())


## Signs a linked Steam user in; otherwise offers a new account or linking one.
## `quiet` (the launch's own try) shows no status while asking.
func continue_with_steam(quiet := false) -> void:
	_set_busy(true)
	if not quiet:
		status_changed.emit("Signing in with Steam ...", false)
	var got: Dictionary = await SteamAccount.sign_in(data_service, steam)
	_set_busy(false)
	if not got["success"]:
		status_changed.emit(str(got["result"]), true)
		return
	if got["linked"]:
		_signed_in(got["result"])
		return
	link_pending = true
	if name_field.text == "":
		name_field.text = SteamAccount.suggested_name(steam.persona_name())
	_choices.visible = true
	status_changed.emit("No GraveBound account uses this Steam account yet.", false)


func create_account() -> void:
	if create_button.disabled:
		return
	var account_name := name_field.text.strip_edges()
	if not SteamAccount.valid_name(account_name):
		status_changed.emit("Pick a name of 3 to 16 letters, digits or underscores.", true)
		return
	_set_busy(true)
	status_changed.emit("Creating your account ...", false)
	var got: Dictionary = await SteamAccount.register(data_service, steam, account_name)
	_set_busy(false)
	if not got["success"] or not got["linked"]:
		status_changed.emit(str(got["result"]) if not got["success"] else "Could not create the account.", true)
		return
	_signed_in(got["result"])


## After an email sign-in while link_pending: ties that account to this Steam user.
## Returns the line to show, "" when nothing was pending.
func link_signed_in_account() -> String:
	if not link_pending:
		return ""
	var got: Dictionary = await SteamAccount.link(data_service, steam)
	if not got["success"]:
		return tr("Signed in, but linking Steam failed: %s") % got["result"]
	link_pending = false
	_choices.visible = false
	return "Linked to your Steam account. Next time, Continue with Steam signs you in."


func _signed_in(session: Dictionary) -> void:
	link_pending = false
	_choices.visible = false
	signed_in.emit(session)


func _set_busy(busy: bool) -> void:
	continue_button.disabled = busy
	create_button.disabled = busy
