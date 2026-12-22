class_name ChatRow
extends RichTextLabel

## One line of the chat log: a SYSTEM line in the server's colour, a player
## line with the sender's name in their chat role's colour and what they
## said after it -- the web client's `[name]` span inside a plain line.
##
## A RichTextLabel because a Label has one colour, and the name and the
## message are two. The markup is built here and the player's own text is
## escaped into it, every `[` written as `[lb]`, so nothing typed into chat
## can open a tag: "[color=red]" said in chat reads as those characters.
##
## An item the message names (ChatItemLinks) is drawn as its sprite and its
## name in brackets, so players see what is being sold or asked for.

const FONT_SIZE := 12
const SYSTEM_COLOUR := Color(1.0, 0.85, 0.4)
const PLAYER_COLOUR := Color(0.9, 0.9, 0.95)
# A /tell private message: whole line in this blue. The server tags the direction in
# the `to` (chat-role) field -- IN is received ("From X"), OUT is the sender's echo.
const WHISPER_COLOUR := Color(0.37, 0.66, 1.0)
const WHISPER_IN := ChatLog.WHISPER_IN
const WHISPER_OUT := ChatLog.WHISPER_OUT
# A /g guild message: whole line in this green.
const GUILD_COLOUR := Color(0.4, 0.9, 0.4)
const ITEM_COLOUR := Color(1.0, 0.84, 0.42)
# Stands in for the message while the line around it is built.
const MESSAGE_SLOT := "\u001f"

## Set by the chat panel; without it items stay plain text.
var links: ChatItemLinks


func _init(width: float, font_size := FONT_SIZE) -> void:
	bbcode_enabled = true
	fit_content = true
	scroll_active = false
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	custom_minimum_size.x = width
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_theme_font_size_override("normal_font_size", font_size)
	if font_size < FONT_SIZE:
		add_theme_font_override("normal_font", PhoneLayout.small_font(font_size))
	add_theme_color_override("font_outline_color", Color.BLACK)
	add_theme_constant_override("outline_size", 4 if font_size >= 10 else 2)


func show_line(line: Dictionary) -> void:
	add_theme_color_override("default_color",
		SYSTEM_COLOUR if ChatLog.is_system(line) else PLAYER_COLOUR)
	var pieces: Array = links.split(String(line.get("message", ""))) if links != null else []
	if not pieces.any(func(piece: Dictionary) -> bool: return piece.has("item_id")):
		text = markup(line)
		visible = true
		return
	var around := frame(line).split(MESSAGE_SLOT)
	# Emptying text clears the tag stack; clear() alone would bring the old text back on a redraw.
	text = ""
	append_text(around[0])
	append_pieces(self, links, pieces, ITEM_COLOUR)
	append_text(around[1] if around.size() > 1 else "")
	visible = true


## Appends ChatItemLinks pieces to `label`: text escaped, each item as its sprite (at
## 1.4x the label's font size), a gap, and its name in brackets in `colour`. Bubbles use
## it too. The gap is an empty image, not a space, which the pixel font trims to nothing.
static func append_pieces(label: RichTextLabel, item_links: ChatItemLinks, pieces: Array, colour: Color) -> void:
	var icon := icon_size(label)
	for piece in pieces:
		if piece.has("item_id"):
			var item_id: int = piece["item_id"]
			var texture := item_links.content.item_texture(item_id)
			if texture != null:
				label.add_image(texture, icon, icon)
				label.add_image(_gap(), gap_size(label), 1)
			label.append_text("[color=#%s][lb]%s][/color]" % [colour.to_html(false), escaped(item_links.name_of(item_id))])
		else:
			label.append_text(escaped(String(piece["text"])))


static func icon_size(label: RichTextLabel) -> int:
	return int(label.get_theme_font_size("normal_font_size") * 1.4)


## Between an item's sprite and its bracket: a quarter of the sprite, at least 3px.
static func gap_size(label: RichTextLabel) -> int:
	return maxi(3, icon_size(label) / 4)


static var _gap_texture: ImageTexture


static func _gap() -> ImageTexture:
	if _gap_texture == null:
		var blank := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		blank.fill(Color(0, 0, 0, 0))
		_gap_texture = ImageTexture.create_from_image(blank)
	return _gap_texture


## Hidden as well as emptied, so the log sits on the panel's bottom margin
## whatever its length. An empty row still has a height, and the Labels this
## replaced left a log of one line five empty rows up the screen.
func blank() -> void:
	text = ""
	visible = false


## The line as the label draws it. `to` on a player line is the sender's
## chat role (ChatLog keeps the server's field as it came).
static func markup(line: Dictionary) -> String:
	return frame(line).replace(MESSAGE_SLOT, escaped(String(line.get("message", ""))))


## The line's markup with MESSAGE_SLOT where the message goes.
static func frame(line: Dictionary) -> String:
	var message := MESSAGE_SLOT
	if ChatLog.is_system(line):
		return message
	var from := String(line.get("from", ""))
	var role := String(line.get("to", ""))
	# A /tell private message: the whole line in whisper blue, prefixed with the
	# direction. `from` is the other player (sender on IN, recipient on the OUT echo).
	if role == WHISPER_IN or role == WHISPER_OUT:
		var direction := String(TranslationServer.translate("From") if role == WHISPER_IN else TranslationServer.translate("To"))
		return "[color=#%s]%s [lb]%s]: %s[/color]" % [
			WHISPER_COLOUR.to_html(false), direction, escaped(from), message]
	if role == ChatLog.GUILD:
		return TranslationServer.translate("[color=#%s]Guild [lb]%s]: %s[/color]") % [GUILD_COLOUR.to_html(false), escaped(from), message]
	var colour := NameColours.chat_sender(from, role)
	return "[color=#%s][lb]%s][/color]: %s" % [colour.to_html(false), escaped(from), message]


static func escaped(raw: String) -> String:
	return raw.replace(MESSAGE_SLOT, "").replace("[", "[lb]")
