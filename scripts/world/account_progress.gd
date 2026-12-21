class_name AccountProgress
extends RefCounted

## What the account has earned that outlives a realm: the nine skill
## masteries (SkillsPacket) and the quest log with its star total
## (QuestStatePacket). Both are ours only, both arrive whole -- at login and
## whenever they change -- and neither is sent again on a realm change, so
## nothing here is cleared with the world.
##
## The quest log is the server's JSON, as the web client reads it:
## `{stars, quests: [{id, name, desc, cat, scoped, status, auto, repeatable,
## stars, objectives: [{label, type, progress, target}], rewards: [...]}]}`. A
## payload that does not parse empties the list rather than keeping a stale
## one, as the web's catch does.

const ACTIVE := "ACTIVE"
const AVAILABLE := "AVAILABLE"
const COMPLETE := "COMPLETE"

## XP per account-wide skill, by the server's ordinal (Mastery.SKILLS).
var mastery_xp: Array = [0, 0, 0, 0, 0, 0, 0, 0, 0]
## The public quest score, shown on the HUD and under our name.
var stars := 0
var quests: Array = []
## The quest log as it came, so another language can be read from its English.
var _quest_json := ""
## The wardrobe (WardrobeStatePacket): `{fame, worn, skin, classId, badges: [{id,
## owned, cost, earnable, from, until, allRequired, objectives: [{label, progress,
## target}]}], skins: [{id, classId, owned, cost}]}`. Names and art come from
## badges.json and animations.json. `wardrobe_requests` counts the server's asks to
## show it; `wardrobe_version` changes on every snapshot.
var badges: Array = []
var skins: Array = []
var worn_badge := 0
var worn_skin := 0
## Auras (cosmetic effects; not status effects): every one with owned/cost, the ids this
## character wears, and how many it may wear at once.
var auras: Array = []
var worn_auras: Array = []
var max_worn_auras := 3
var wardrobe_class := 0
var wardrobe_fame := 0
## The player's guild in the wardrobe: {name, key} ("" key when it has no badge yet); {} when not in one.
var wardrobe_guild := {}
var wardrobe_requests := 0
var wardrobe_version := 0
## Bumped on every change, so a view redraws only then.
var version := 0


func apply(name: String, data: Dictionary, local_id: int) -> void:
	if int(data.get("playerId", 0)) != local_id:
		return
	match name:
		"SkillsPacket":
			for index in Mastery.SKILLS.size():
				mastery_xp[index] = int(data.get("xp%d" % index, 0))
		"QuestStatePacket":
			stars = int(data.get("stars", 0))
			_quest_json = String(data.get("json", ""))
			_read_quests()
		"WardrobeStatePacket":
			var reader := JSON.new()
			var parsed: Variant = reader.data if reader.parse(String(data.get("json", ""))) == OK else null
			var snapshot: Dictionary = parsed if parsed is Dictionary else {}
			var badge_rows: Variant = snapshot.get("badges")
			var skin_rows: Variant = snapshot.get("skins")
			badges = badge_rows if badge_rows is Array else []
			skins = skin_rows if skin_rows is Array else []
			var aura_rows: Variant = snapshot.get("cosmeticEffects")
			auras = aura_rows if aura_rows is Array else []
			worn_auras = CosmeticEffects.ids_from_wire(snapshot.get("wornCosmeticEffects"))
			max_worn_auras = int(snapshot.get("maxWornCosmeticEffects", 3))
			worn_badge = int(snapshot.get("worn", 0))
			worn_skin = int(snapshot.get("skin", 0))
			wardrobe_class = int(snapshot.get("classId", 0))
			wardrobe_fame = int(snapshot.get("fame", 0))
			var guild: Variant = snapshot.get("guild")
			wardrobe_guild = guild if guild is Dictionary else {}
			wardrobe_version += 1
			if bool(data.get("open", false)):
				wardrobe_requests += 1
	version += 1


## The quest log again, in the language shown now.
func retranslate() -> void:
	_read_quests()
	version += 1


func _read_quests() -> void:
	# A JSON of its own, not JSON.parse_string: a payload that does not
	# parse is an answer here, not an engine error on the console.
	var reader := JSON.new()
	var parsed: Variant = reader.data if reader.parse(_quest_json) == OK else null
	var list: Variant = parsed.get("quests") if parsed is Dictionary else null
	quests = list if list is Array else []
	for quest in quests:
		_translate_quest(quest)


## Active first, then available, then complete, keeping the server's order
## within each -- the web's rank sort.
func sorted_quests() -> Array:
	var out: Array = []
	for status in [ACTIVE, AVAILABLE, COMPLETE]:
		for quest in quests:
			if status_of(quest) == status:
				out.append(quest)
	for quest in quests:
		if not status_of(quest) in [ACTIVE, AVAILABLE, COMPLETE]:
			out.append(quest)
	return out


## Whether a quest with an objective of `type` (a QuestObjectiveType name)
## is complete -- e.g. the vault quest, which retires the vault's hint.
func objective_complete(type: String) -> bool:
	for quest in quests:
		if status_of(quest) != COMPLETE:
			continue
		for objective in quest.get("objectives", []):
			if objective is Dictionary and String(objective.get("type", "")) == type:
				return true
	return false


## A quest's status, with the web's default for one that names none.
static func status_of(quest: Dictionary) -> String:
	return String(quest.get("status", AVAILABLE)).to_upper()


## The quest's wording arrives in English from the server; the data service translated it.
static func _translate_quest(quest: Variant) -> void:
	if not quest is Dictionary:
		return
	for field in ["name", "desc", "cat"]:
		if quest.get(field) is String:
			quest[field] = ServerText.of(quest[field])
	var objectives: Variant = quest.get("objectives")
	if objectives is Array:
		for objective in objectives:
			if objective is Dictionary and objective.get("label") is String:
				objective["label"] = ServerText.of(objective["label"])
