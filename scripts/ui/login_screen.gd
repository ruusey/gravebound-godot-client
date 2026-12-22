class_name LoginScreen
extends CanvasLayer

## The account/character picker: sign in to the data service, list the
## characters, hand the chosen uuid to the game server. AccountForm is the
## sign-in side, CharacterStage the account's -- the whole panel, sized for
## a thumb; the leaderboard is on the in-game Menu. Signed in, the form
## gives way to a SignedInRow and the email is kept (LastEmail). TermsGate covers an account yet to accept the
## Terms of Use; the links under the form open the wiki and the community Discord.

signal character_chosen(email: String, password: String, character_uuid: String)

## Width of the spacer that sits between the server and account in the phone header.
const HEADER_EDGE := int(TouchSize.ROW)
## Height of the header row holding the one-line wordmark.
const BANNER_HEIGHT := 64.0
## The public game wiki, served only on the production domain. Opened in a new
## browser tab on web, the OS browser on desktop.
const WIKI_URL := "https://grave-bound.com/wiki/"
const DISCORD_URL := "https://discord.gg/376sYCvqKH"
## The external links sit below the sign-in controls, smaller and set apart, so
## they don't read as part of signing in. Rows stay tappable on a phone.
const LINK_FONT := 13
const LINK_ROW := 30.0
const LINK_GAP := 18.0
## The phone's card: as wide as a landscape phone, the logo, the server and
## the account in one header row so the form or the characters get the rest.
const PHONE_WIDTH := 800.0
const PHONE_LOGO := Vector2(264, 88)
const PHONE_FORM_WIDTH := 380.0
const PHONE_SERVER_WIDTH := 210.0

var data_service: DataService
var game_data: GameData
## Set by Main after build so the server picker can retarget the connection.
var client_config: ClientConfig
var last_email := LastEmail.new()
## Desktop auto-login: the session token of the last sign-in, reused on launch so
## the password is not retyped. Path is left empty (a no-op) on web and in tests;
## Main sets it only on desktop. See resume().
var saved_session := SavedSession.new()
## Wired by Screens: opens the Buy Fame panel, and whether fame is on sale.
var buy_fame := Callable()
var buy_fame_shown := Callable()
## Opens a link in-game and answers whether it did (the Steam overlay); the
## browser is used when unset or when it says no.
var open_link := Callable()

## "auto" shows the scrolling dungeon once its data has loaded and falls back to
## the torchlit hall otherwise; "torches"/"dungeon" force one (the capture harness
## pins a scenario). Only one backdrop is attached at a time.
var backdrop_mode := "auto"
var _backdrop: LoginBackdrop
var _dungeon: DungeonBackdrop
var _server_select: ServerSelect
var _form: AccountForm
var _account: SignedInRow
var _panel: PanelContainer
var _status: Label
var _stage: CharacterStage
var _terms: TermsGate
var _change_password: ChangePasswordPanel
var _change_email: ChangeEmailPanel
var _confirm_email: ConfirmEmailPanel
## Continue with Steam, in the Steam build only (enable_steam).
var _steam_sign_in: SteamSignIn
## The email of a session that did not come from the form (a Steam sign-in).
var _session_email := ""


## Set before the screen is added; the language picker shows only with it.
var settings: GameSettings = null


func _init(service: DataService = null, content: GameData = null) -> void:
	data_service = service
	game_data = content


func _ready() -> void:
	layer = 20
	_ensure_backdrop()
	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(PHONE_WIDTH if PhoneLayout.on else 420.0, 0)
	_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	# Centred on a phone, shrunk to fit (PanelFit) rather than run off an edge.
	# Elsewhere a ScrollContainer, so a short window can reach the whole panel;
	# the panel still centres across the width.
	if PhoneLayout.on:
		var centre := CenterContainer.new()
		centre.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(centre)
		centre.add_child(_panel)
	else:
		var scroll := ScrollContainer.new()
		scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		add_child(scroll)
		var holder := VBoxContainer.new()
		holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
		holder.alignment = BoxContainer.ALIGNMENT_CENTER
		scroll.add_child(holder)
		holder.add_child(_panel)

	var column := InventoryLayout.column(_panel)

	# On a phone a row that wraps: held upright, the server and the account
	# drop under the logo.
	var header: Container = HFlowContainer.new() if PhoneLayout.on else HBoxContainer.new()
	for gap in ["separation", "h_separation", "v_separation"]:
		header.add_theme_constant_override(gap, 12)
	column.add_child(header)
	# The phone's header row is shared with the server and account, so it keeps
	# the stacked logo; elsewhere the one-line wordmark spans the header.
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(HEADER_EDGE, 0)
	var title := TextureRect.new()
	var logo := HudWidgets.logo_texture() if PhoneLayout.on else HudWidgets.banner_texture()
	if logo != null:
		title.texture = logo
	title.custom_minimum_size = Vector2(0, BANNER_HEIGHT)
	title.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	title.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	if PhoneLayout.on:
		title.custom_minimum_size = PHONE_LOGO
		title.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN

	# Server picker above the sign-in fields; applies the choice to the config
	# the connection reads. Hides itself when /servers is empty/unreachable.
	_server_select = ServerSelect.new(data_service, _apply_server)
	column.add_child(_server_select)

	if data_service != null:
		data_service.service_waiting.connect(show_service_waiting)
	_form = AccountForm.new(data_service)
	_form.submitted.connect(_on_login_pressed)
	_form.status_changed.connect(set_status)
	column.add_child(_form)
	_account = SignedInRow.new(func() -> void:
		data_service.sign_out()
		saved_session.forget()
		forget_characters("Signed out."), func() -> void:
			if buy_fame.is_valid():
				buy_fame.call(), func() -> void: _change_password.open(),
		func() -> void: _change_email.open(), _open_confirm_email)
	column.add_child(_account)

	if PhoneLayout.on:
		_phone_header(header, spacer)

	_stage = CharacterStage.new(data_service, game_data)
	_stage.status_changed.connect(set_status)
	_stage.chosen.connect(func(uuid: String) -> void:
		character_chosen.emit(_signed_in_email(), _form.password_text(), uuid))
	column.add_child(_stage)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(0, 24.0 if PhoneLayout.on else 40.0)
	column.add_child(_status)
	_add_links(column)

	_terms = TermsGate.new()
	add_child(_terms)
	_change_password = ChangePasswordPanel.new(data_service)
	_change_password.changed.connect(func() -> void: set_status("Password changed.", false))
	add_child(_change_password)
	_change_email = ChangeEmailPanel.new(data_service)
	_change_email.changed.connect(_on_email_changed)
	add_child(_change_email)
	_confirm_email = ConfirmEmailPanel.new(data_service)
	_confirm_email.confirmed.connect(_on_email_confirmed)
	add_child(_confirm_email)
	# Every field and button a thumb's height: a phone signs in here too.
	for part in [_form, _account, _terms]:
		TouchSize.grow_all(part)
	if PhoneLayout.on:
		TouchSize.grow_all(_server_select)
	TouchFrame.adopt(self)


## The server and the signed-in account move up into the header beside the
## logo, the form narrows to a column under it, centred.
func _phone_header(header: Container, spacer: Control) -> void:
	_server_select.compact()
	_server_select.custom_minimum_size.x = PHONE_SERVER_WIDTH
	_server_select.reparent(header)
	header.move_child(_server_select, 1)
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	header.move_child(spacer, 2)
	_account.reparent(header)
	header.move_child(_account, 3)
	_form.custom_minimum_size.x = PHONE_FORM_WIDTH
	_form.size_flags_horizontal = Control.SIZE_SHRINK_CENTER


## The scrolling dungeon, unless forced off, on a phone (it renders a whole world
## behind the panel -- the torchlit hall is the cheaper view there), or before its
## data has loaded. "dungeon" forces it on; "torches" forces it off.
func _wants_dungeon() -> bool:
	if backdrop_mode == "torches" or PhoneLayout.on:
		return false
	return backdrop_mode == "dungeon" or DungeonBackdrop.can_build(game_data)


## Attaches the wanted backdrop behind the panel, swapping out the other one. In
## "auto" the dungeon can't be built until its data has loaded, so the torchlit
## hall shows first and _process upgrades to the dungeon when it is ready.
func _ensure_backdrop() -> void:
	if _wants_dungeon():
		if _dungeon == null:
			if _backdrop != null:
				_backdrop.queue_free()
				_backdrop = null
			_dungeon = DungeonBackdrop.attach(self, game_data)
			move_child(_dungeon, 0)
	elif _backdrop == null and _dungeon == null:
		_backdrop = LoginBackdrop.attach(self, game_data)
		move_child(_backdrop, 0)


func _process(_delta: float) -> void:
	if _dungeon == null and _wants_dungeon():
		_ensure_backdrop()
	if not visible:
		return
	_account.show_buy_fame(buy_fame_shown.is_valid() and buy_fame_shown.call())
	_stage.refresh_fame()
	if PhoneLayout.on:
		var room := TouchScale.panel_view(_panel).x - PanelFit.MARGIN * 2.0
		_panel.custom_minimum_size.x = minf(PHONE_WIDTH, room)
		_form.custom_minimum_size.x = minf(PHONE_FORM_WIDTH, room - 24.0)
	PanelFit.shrink(_panel)   # a short window shrinks it rather than losing the bottom


func prefill(email: String, password: String) -> void:
	_form.prefill(email, password)


## The Steam build: Continue with Steam above the email form.
func enable_steam(steam: SteamClient) -> void:
	_steam_sign_in = SteamSignIn.new(data_service, steam)
	_steam_sign_in.signed_in.connect(_on_steam_signed_in)
	_steam_sign_in.status_changed.connect(set_status)
	_form.get_parent().add_child(_steam_sign_in)
	_form.get_parent().move_child(_steam_sign_in, _form.get_index())
	TouchSize.grow_all(_steam_sign_in)


## The launch's own Continue with Steam, when there is no saved session.
func sign_in_with_steam() -> void:
	if _steam_sign_in != null:
		await _steam_sign_in.continue_with_steam(true)


func forget_characters(status: String) -> void:
	_stage.forget()
	_session_email = ""
	if _steam_sign_in != null:
		_steam_sign_in.visible = true
	_form.visible = true
	_account.visible = false
	visible = true
	set_status(status)


## Point the connection at the picked server. On TLS web that means swapping the
## nginx wss route; on native it's the node's own host:port. Mirrors ServerAddress.
func _apply_server(server: Dictionary) -> void:
	if client_config == null:
		return
	# Direct localhost: skip the proxy route and TLS entirely. The desktop build
	# dials the game server's raw TCP listener (2222); a browser has no raw socket,
	# so there it falls back to the plain WebSocket listener (2223). Either way no
	# wss and no ingress path, which is what makes a local server reachable.
	if server.get("local", false):
		client_config.host = "127.0.0.1"
		client_config.port = 0
		client_config.secure = false
		client_config.socket_path = ""
		client_config.websocket = OS.has_feature("web")
		return
	client_config.websocket = true
	if client_config.secure:
		client_config.socket_path = str(server.get("route", client_config.socket_path))
	else:
		client_config.host = str(server.get("host", client_config.host))
		client_config.port = int(server.get("webSocketPort", client_config.port))
		client_config.socket_path = ""


## The language picker, then the wiki and Discord links, at the foot of the panel
## under a divider. The browser build also points at the desktop download.
func _add_links(column: Container) -> void:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, LINK_GAP)
	column.add_child(gap)
	column.add_child(HSeparator.new())
	if settings != null:
		column.add_child(LanguageRow.new(settings))
	var links := VBoxContainer.new()
	links.add_theme_constant_override("separation", 0)
	column.add_child(links)
	links.add_child(_link("Game Wiki", "Open the game wiki (guide, items, classes and more)", WIKI_URL))
	links.add_child(_link("Join our Discord", "Open the GraveBound community Discord", DISCORD_URL))
	if OS.has_feature("web"):
		links.add_child(_link("Download for desktop", "Download the desktop client", UpdateChecker.RELEASES_PAGE))


func _link(text: String, tooltip: String, url: String) -> Button:
	var link := Button.new()
	link.text = text
	link.flat = true
	link.tooltip_text = tooltip
	link.custom_minimum_size.y = TouchSize.PHONE_ROW if PhoneLayout.on else LINK_ROW
	link.add_theme_font_size_override("font_size", LINK_FONT)
	link.pressed.connect(_open_url.bind(url))
	return link


## Open in the Steam overlay in the Steam build, a new browser tab on web (so the
## game is not navigated away from), the OS browser on desktop.
func _open_url(url: String) -> void:
	if open_link.is_valid() and open_link.call(url):
		return
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.open(%s, '_blank')" % JSON.stringify(url))
	else:
		OS.shell_open(url)


func _signed_in_email() -> String:
	return _session_email if _session_email != "" else _form.email_text()


## The account service is restarting and a request will try again on its own.
func show_service_waiting(seconds: int) -> void:
	set_status(tr("The server is restarting -- trying again in %d s ...") % seconds)


func set_status(text: String, is_error := false) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", Color(1, 0.5, 0.5) if is_error else Color(0.8, 0.8, 0.8))


func _on_login_pressed() -> void:
	if _form.email_text() == "":
		set_status("Enter an email address.", true)
		return
	var registered := _form.just_registered
	_form.just_registered = false
	_form.set_busy(true)
	set_status(tr("Signing in to %s ...") % data_service.base_url)
	var got: Dictionary = await AccountSignIn.sign_in(data_service, _form.email_text(),
		_form.password_text(), _terms.ask)
	_listed(got)
	if got["success"]:
		await _link_steam()
		_check_email(registered)


## After an email sign-in in the Steam build, links that account to Steam if
## Continue with Steam found none.
func _link_steam() -> void:
	if _steam_sign_in == null:
		return
	var linked: String = await _steam_sign_in.link_signed_in_account()
	if linked != "":
		set_status(linked, linked.begins_with("Signed in, but"))


## A Steam session: the Terms gate, then the characters, as an email sign-in.
func _on_steam_signed_in(session: Dictionary) -> void:
	_form.set_busy(true)
	var terms: Dictionary = await AccountSignIn.accept_terms(data_service, _terms.ask)
	if not terms["success"]:
		data_service.sign_out()
		_form.set_busy(false)
		set_status(terms["result"], true)
		return
	var got: Dictionary = await AccountSignIn.characters(data_service)
	_listed(got, session)
	if got["success"]:
		_check_email(false)


## Desktop auto-login: list the account's characters with the saved session token,
## no password. The data service and game server both accept the session token, so
## on success the picker opens signed in; on an expired/invalid token the saved
## session is dropped and the ordinary sign-in form is shown (prefilled email).
func resume(email: String) -> void:
	_form.prefill(email, "")
	_form.set_busy(true)
	set_status(tr("Signing in as %s ...") % email)
	var got: Dictionary = await AccountSignIn.characters(data_service)
	if got["success"]:
		last_email.save(email)
		_listed(got)
		_check_email(false)
	elif got.get("transient", false):
		# The service is down, not the session: keep it for the next launch.
		data_service.sign_out()
		_form.set_busy(false)
		_form.visible = true
		set_status(got["result"], true)
	else:
		saved_session.forget()
		data_service.sign_out()
		_form.set_busy(false)
		_form.visible = true
		set_status("Saved sign-in expired -- please sign in.")


## Select Character on the death screen: the account again, the session
## still held, the fallen one now in the graveyard; sign in only if that fails.
func return_after_death() -> void:
	visible = true
	_form.set_busy(true)
	set_status("Loading characters ...")
	var got: Dictionary = await AccountSignIn.characters(data_service)
	if not got["success"]:
		_form.set_busy(false)
		forget_characters("Your character was lost. Sign in to choose another.")
		return
	_listed(got)


## Back from a game to the characters already listed: lists them again, the one just
## played now first, under the status already showing. A failure keeps the old list.
func refresh_characters() -> void:
	if data_service == null or not _stage.visible:
		return
	var session := data_service.token
	var got: Dictionary = await AccountSignIn.characters(data_service)
	# They may have started another game or signed out while it loaded.
	if not got["success"] or not visible or not _stage.visible or data_service.token != session:
		return
	var said := _status.text
	var colour := _status.get_theme_color("font_color")
	_stage.show_account(got["characters"])
	_status.text = said
	_status.add_theme_color_override("font_color", colour)


## `steam_session` is the data service's answer when Steam signed in: then nothing
## is kept for the next launch, which signs in through Steam again.
func _listed(got: Dictionary, steam_session := {}) -> void:
	_form.set_busy(false)
	if got["success"]:
		_session_email = str(steam_session.get("email", ""))
		if steam_session.is_empty():
			last_email.save(_form.email_text())
			# Desktop only (path is empty elsewhere): keep the token, not the password,
			# so the next launch can resume() without a sign-in.
			saved_session.save(_form.email_text(), data_service.account_guid, data_service.token)
		_form.visible = false
		if _steam_sign_in != null:
			_steam_sign_in.visible = false
		# A Steam-only account's email is a placeholder; its name says who it is.
		_account.show_for(str(steam_session["accountName"]) if steam_session.get("platformOnly", false)
			else _signed_in_email())
		_stage.game_data = game_data
		_stage.show_account(got["characters"])
	else:
		set_status(got["result"], true)


## The account's email is now `email`: shown, kept for the next sign-in, and
## used by this session's form.
func _on_email_changed(email: String) -> void:
	_form.prefill(email, _form.password_text())
	_account.show_for(email)
	last_email.save(email)
	saved_session.save(email, data_service.account_guid, data_service.token)
	_account.show_confirm_email(false)
	set_status(tr("Your email is now %s and confirmed.") % email)


func _on_email_confirmed(_email: String) -> void:
	_account.show_confirm_email(false)
	set_status("Email confirmed.")


## The home screen's Confirm email: the account's current address, no code sent yet.
func _open_confirm_email() -> void:
	var account: Dictionary = await data_service.account_email()
	if account.is_empty():
		set_status(DataService.UNREACHABLE, true)
		return
	_confirm_email.open(str(account.get("email", "")), false)


## After a sign-in (not after a death): a new account is asked for the welcome
## email's code; any other account without a confirmed email gets the Confirm
## email button and a reminder, since it can't get a reset code. Quiet for
## guests, Steam-only accounts, and while the service can't send email at all.
func _check_email(registered: bool) -> void:
	_account.show_confirm_email(false)
	var account: Dictionary = await data_service.account_email()
	if account.is_empty() or not account.get("available", false) or account.get("verified", false) \
			or account.get("guest", false) or account.get("platformOnly", false):
		return
	_account.show_confirm_email(true)
	if registered:
		_confirm_email.open(str(account.get("email", "")))
		return
	set_status("Your email isn't confirmed, so a forgotten password can't be reset. Press Confirm email to confirm it.")
