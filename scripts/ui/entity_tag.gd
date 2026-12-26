class_name EntityTag
extends Control

## Everything pinned to one character: the name with its [guild] under it, the health and mana bars,
## the quest stars under them, and over its head the chips and the bubble
## (HeadStack).
##
## Godot Controls, positioned in screen space at the web client's own pixel
## sizes -- its uiLayer: name 16px bold with a 3px stroke just over the bars,
## bars as wide as the sprite and 4 tall, 28 under the feet; an enemy gets
## one bar over it only while hurt. The tag is placed at the sprite's screen
## top-left and sized to the sprite, so every child is an offset from it.

const BAR_HEIGHT := 7.0
const BAR_GAP := 2.0
const BAR_DROP := 28.0
const NAME_GAP := 5.0
## How far the guild label tucks up under the name, into its empty line padding.
const GUILD_TUCK := 3.0
const CHIP_LIFT := 18.0
const ENEMY_BAR_HEIGHT := 6.0
const ENEMY_BAR_LIFT := 12.0
## The quest star is drawn, not the U+2605 glyph the web font lacks; a larger
## black star behind it stands in for the number's stroke.
const STAR_ICON := 14
const STAR_OUTLINE := 18
const STAR_GAP := 3.0
## The supporter badge left of the name, drawn this many pixels square.
const BADGE_SIZE := 16
const BADGE_GAP := 3.0
## Enemy chips sit this far above the sprite top — clear of the damage numbers,
## which anchor at the hit point / sprite top and float ~30px up (fading as they
## go). Was -2 (right in the rise path), so numbers drew over the status pills.
const ENEMY_CHIP_LIFT := 22.0
const BACK := Color(0.133, 0.133, 0.133, 0.7)
const HP := Color("40c040", 0.9)
const MP := Color("4080e0", 0.9)
## A shield (barrier) on the HP bar: steel, after the health it protects.
const SHIELD := Color("c4ccd8", 0.95)
## Damage a Vampiric Gem banked: grey, opaque, in place of the end of the health it will
## take (the green stops where it starts), darkening in a throb that quickens as it nears landing.
const BANKED := Color("9e94a0", 0.95)
## The time left to siphon the bank: a crimson bar of its own under the MP bar, draining.
const BANK_FUSE := Color("d2003c")
const ENEMY_HP := Color(0.85, 0.2, 0.2)

static var name_style: LabelSettings = TagStyles.name_label()
static var star_style: LabelSettings = TagStyles.star_label()
static var guild_style: LabelSettings = TagStyles.guild_label()
## The name style in each colour asked for, shared by every tag.
static var _name_styles := {}
## Rows down the name label where its lowercase letters are centred; -1 until measured.
static var _letter_middle := -1.0

var _hp_back: ColorRect
var _hp: ColorRect
var _shield: ColorRect
var _banked: ColorRect
var _fuse_back: ColorRect
var _fuse: ColorRect
var _fuse_top := 0.0
var _mp_back: ColorRect
var _mp: ColorRect
var _name: Label
var _guild: Label
var _stars: Label
var _star_back: TextureRect
var _star: TextureRect
var _badge: TextureRect
var _head: HeadStack

## The payload last drawn into the tag's children. They are positioned relative
## to the tag, so when the sprite size and these values are unchanged only the
## tag's own position moves -- which is the common case every frame the camera
## scrolls but the character's name/HP/mana did not change. Gating on them skips
## re-shaping the labels (reset_size) and recolouring the bars per entity per frame.
## A pooled tag is bound to one entity for its whole life, so the cache never goes stale.
var _drawn := false
var _drawn_size := 0.0
var _drawn_label := ""
var _drawn_colour := Color.BLACK
var _drawn_health := -1
var _drawn_max_health := -1
var _drawn_barrier := -1
var _drawn_banked := -1
var _drawn_mana := -1
var _drawn_max_mana := -1
var _drawn_stars := -1
var _drawn_guild := ""
var _drawn_badge: Texture2D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp_back = _rect(BACK)
	_hp = _rect(HP)
	_shield = _rect(SHIELD)
	_shield.visible = false
	_banked = _rect(BANKED)
	_banked.visible = false
	_fuse_back = _rect(BACK)
	_fuse_back.visible = false
	_fuse = _rect(BANK_FUSE)
	_fuse.visible = false
	_mp_back = _rect(BACK)
	_mp = _rect(MP)
	_name = Label.new()
	_name.label_settings = name_style
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_name)
	_guild = Label.new()
	_guild.label_settings = guild_style
	_guild.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_guild)
	_star_back = _icon(HudWidgets.star_icon(STAR_OUTLINE, Color.BLACK))
	_star = _icon(HudWidgets.star_icon(STAR_ICON))
	_badge = _icon(null)
	_badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_badge.stretch_mode = TextureRect.STRETCH_SCALE
	_badge.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_badge.size = Vector2(BADGE_SIZE, BADGE_SIZE)
	# Shown only by show_player for a supporter; enemy tags reuse this node.
	_badge.visible = false
	_stars = Label.new()
	_stars.label_settings = star_style
	_stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stars)
	_head = HeadStack.new()
	add_child(_head)


## A player at `at` (the sprite's screen top-left), `size` pixels square.
func show_player(at: Vector2, size: float, label: String, colour: Color, health: int,
		max_health: int, mana: int, max_mana: int, effects: Array, stacks: Array,
		bubble: Dictionary, stars := 0, guild := "", badge: Texture2D = null, barrier := 0,
		banked := 0, banked_until := 0) -> void:
	position = at
	if not _drawn or size != _drawn_size or label != _drawn_label or colour != _drawn_colour \
			or health != _drawn_health or max_health != _drawn_max_health or barrier != _drawn_barrier \
			or banked != _drawn_banked \
			or mana != _drawn_mana or max_mana != _drawn_max_mana or stars != _drawn_stars \
			or guild != _drawn_guild or badge != _drawn_badge:
		_drawn = true
		_drawn_size = size
		_drawn_label = label
		_drawn_colour = colour
		_drawn_health = health
		_drawn_max_health = max_health
		_drawn_barrier = barrier
		_drawn_banked = banked
		_drawn_mana = mana
		_drawn_max_mana = max_mana
		_drawn_stars = stars
		_drawn_guild = guild
		_drawn_badge = badge
		self.size = Vector2(size, size)
		var top := size + BAR_DROP
		_name.visible = label != ""
		_name.text = label
		var style := name_settings(colour)
		if _name.label_settings != style:
			_name.label_settings = style
		_name.reset_size()
		# A supporter's badge sits left of the name, and the two are centred under
		# the sprite together; the badge lines up with the letters, not the label box.
		_badge.visible = label != "" and badge != null
		var lead := BADGE_SIZE + BADGE_GAP if _badge.visible else 0.0
		var name_left := size * 0.5 - (lead + _name.size.x) * 0.5
		_name.position = Vector2(name_left + lead, top - NAME_GAP - _name.size.y).round()
		if _badge.visible:
			_badge.texture = badge
			_badge.position = Vector2(name_left, _name.position.y + letter_middle(_name) - BADGE_SIZE * 0.5).round()
		# The guild sits just under the name, and the bars drop below it.
		_guild.visible = label != "" and guild != ""
		if _guild.visible:
			_guild.text = "[%s]" % guild
			_guild.reset_size()
			_guild.position = Vector2(size * 0.5 - _guild.size.x * 0.5, top - NAME_GAP - GUILD_TUCK).round()
			top = _guild.position.y + _guild.size.y - 1.0
		var split := shield_split(health, max_health, barrier)
		var share := banked_share(health, banked, split.x)
		var grey := size * share
		_bar(_hp_back, _hp, BACK, HP, top, size, split.x - share)
		_shield.visible = split.y > 0.0
		if _shield.visible:
			_shield.position = Vector2(size * split.x, top)
			_shield.size = Vector2(size * split.y, BAR_HEIGHT)
		_banked.visible = grey > 0.0
		if _banked.visible:
			_banked.position = Vector2(size * split.x - grey, top)
			_banked.size = Vector2(grey, BAR_HEIGHT)
		_bar(_mp_back, _mp, BACK, MP, top + BAR_HEIGHT + BAR_GAP, size, fraction(mana, max_mana))
		# The blood bar takes a row of its own under the MP bar while anything is banked.
		_fuse_top = top + 2.0 * (BAR_HEIGHT + BAR_GAP)
		_fuse_back.visible = _banked.visible
		_fuse.visible = _banked.visible
		if _fuse_back.visible:
			_fuse_back.position = Vector2(0.0, _fuse_top)
			_fuse_back.size = Vector2(size, BAR_HEIGHT)
		# Under the bars, not over them as the web's line lands: its top meets the
		# name's baseline and covers the HP and MP bars.
		_show_stars(stars > 0)
		if stars > 0:
			_stars.text = str(stars)
			_stars.reset_size()
			var row := top + 2.0 * BAR_HEIGHT + BAR_GAP + 1.0
			if _fuse_back.visible:
				row += BAR_HEIGHT + BAR_GAP
			var left := size * 0.5 - (STAR_ICON + STAR_GAP + _stars.size.x) * 0.5
			_stars.position = Vector2(left + STAR_ICON + STAR_GAP, row).round()
			_star.position = Vector2(left, row + (_stars.size.y - STAR_ICON) * 0.5).round()
			_star_back.position = _star.position - Vector2.ONE * (STAR_OUTLINE - STAR_ICON) * 0.5
		_head.position = Vector2(size * 0.5, -CHIP_LIFT).round()
	_show_fuse(banked_until, size)
	# The head stack self-gates on its own content, so it is forwarded every frame.
	_head.show_stack(effects, stacks, bubble)


## Every frame while banked: the fuse drains and the grey throbs faster.
func _show_fuse(banked_until: int, width: float) -> void:
	if not _banked.visible:
		return
	var left := bank_left(banked_until)
	_banked.color = BANKED.darkened(1.0 - bank_pulse(left))
	_fuse.position = Vector2(0.0, _fuse_top)
	_fuse.size = Vector2(width * left, BAR_HEIGHT)


## The name style in `colour`. Its own LabelSettings, because a
## LabelSettings colour wins over a theme override -- set that way, the local
## player's green never showed and every name drew white.
## Rows down `label` to the middle of its lowercase letters (an "x"), from the
## font's own glyph metrics; half the label's height if they can't be read.
static func letter_middle(label: Label) -> float:
	if _letter_middle < 0.0:
		_letter_middle = label.size.y * 0.5
		var font: Font = name_style.font if name_style.font != null else ThemeDB.fallback_font
		var font_size := name_style.font_size
		var server := TextServerManager.get_primary_interface()
		var rids := font.get_rids() if font != null else []
		if not rids.is_empty():
			var glyph := server.font_get_glyph_index(rids[0], font_size, "x".unicode_at(0), 0)
			var offset := server.font_get_glyph_offset(rids[0], Vector2i(font_size, 0), glyph)
			var extent := server.font_get_glyph_size(rids[0], Vector2i(font_size, 0), glyph)
			if extent.y > 0.0:
				_letter_middle = font.get_ascent(font_size) + offset.y + extent.y * 0.5
	return _letter_middle


static func name_settings(colour: Color) -> LabelSettings:
	if not _name_styles.has(colour):
		var style := name_style.duplicate() as LabelSettings
		style.font_color = colour
		_name_styles[colour] = style
	return _name_styles[colour]


## An enemy: a bar over it only while hurt, chips over that.
func show_enemy(at: Vector2, width: float, health: int, max_health: int, effects: Array,
		stacks: Array, immune: Array = []) -> void:
	position = at
	if not _drawn or width != _drawn_size or health != _drawn_health or max_health != _drawn_max_health:
		_drawn = true
		_drawn_size = width
		_drawn_health = health
		_drawn_max_health = max_health
		size = Vector2(width, width)
		_name.visible = false
		_guild.visible = false
		_show_stars(false)
		_badge.visible = false
		_shield.visible = false
		_banked.visible = false
		_fuse_back.visible = false
		_fuse.visible = false
		_mp_back.visible = false
		_mp.visible = false
		var hurt := health < max_health
		_hp_back.visible = hurt
		_hp.visible = hurt
		if hurt:
			_bar(_hp_back, _hp, Color(0, 0, 0, 0.6), ENEMY_HP, -ENEMY_BAR_LIFT, width,
				fraction(health, max_health), ENEMY_BAR_HEIGHT)
		_head.position = Vector2(width * 0.5, -ENEMY_CHIP_LIFT).round()
	# The head stack self-gates on its own content, so it is forwarded every frame.
	_head.show_stack(effects, stacks, {}, immune)


func chip_count() -> int:
	return _head.chip_count()


func has_bubble() -> bool:
	return _head.has_bubble()


## The chips over its head in its parent's (the screen's) space; empty with none.
func chip_column() -> Rect2:
	var chips := _head.chip_rect()
	return Rect2(chips.position + _head.position + position, chips.size) if chips.has_area() else chips


## A maximum the client has not learned yet reads as full, not as empty; the
## web client does the same.
static func fraction(current: int, maximum: int) -> float:
	if maximum <= 0:
		return 1.0
	return clampf(float(current) / float(maximum), 0.0, 1.0)


## How much of an HP bar is health and how much shield, as (health, shield) shares of its
## width. The bar stretches to fit health plus shield when together they pass the
## maximum, so the shield always shows in full after the health it protects.
## The share of an HP bar's width that banked damage will take when it lands, given the
## health's own share: drawn at the end of the health, never more than all of it.
static func banked_share(health: int, banked: int, hp_share: float) -> float:
	if health <= 0 or banked <= 0:
		return 0.0
	return hp_share * float(mini(banked, health)) / float(health)


## How much of the bank's hold is still to run: 1 just banked, 0 landing.
static func bank_left(banked_until: int, now := -1) -> float:
	var at := Time.get_ticks_msec() if now < 0 else now
	return clampf(float(banked_until - at) / float(GemCatalog.BANK_HOLD_MS), 0.0, 1.0)


## The banked grey's alpha: a throb once a second just after banking, quickening to five
## a second as it lands. The phase is the integral of that rising rate, so it never jumps.
static func bank_pulse(left: float) -> float:
	var hold := GemCatalog.BANK_HOLD_MS / 1000.0
	var elapsed := (1.0 - clampf(left, 0.0, 1.0)) * hold
	return 0.6 + 0.4 * cos(TAU * (elapsed + 2.0 * elapsed * elapsed / hold))


static func shield_split(health: int, maximum: int, barrier: int) -> Vector2:
	var shield := maxi(0, barrier)
	if maximum <= 0:
		return Vector2(1.0, 0.0)
	var span := float(maxi(maximum, maxi(0, health) + shield))
	var hp := clampf(float(health) / span, 0.0, 1.0)
	return Vector2(hp, clampf(float(shield) / span, 0.0, 1.0 - hp))


func _bar(back: ColorRect, fill: ColorRect, back_colour: Color, fill_colour: Color, top: float,
		width: float, filled: float, height := BAR_HEIGHT) -> void:
	back.visible = true
	fill.visible = true
	back.color = back_colour
	fill.color = fill_colour
	back.position = Vector2(0.0, top)
	back.size = Vector2(width, height)
	fill.position = Vector2(0.0, top)
	fill.size = Vector2(width * filled, height)


func _show_stars(shown: bool) -> void:
	_stars.visible = shown
	_star.visible = shown
	_star_back.visible = shown


func _icon(texture: Texture2D) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(icon)
	return icon


func _rect(colour: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = colour
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)
	return rect
