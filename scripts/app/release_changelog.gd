class_name ReleaseChangelog
extends RefCounted

## What changed between the running build and the latest release, from GitHub's
## compare and tags APIs: the commits grouped under the release tag that shipped
## them, newest release first, rendered as BBCode for the update dialog.

## Trailer lines that say who wrote a commit, not what it changed.
const TRAILERS := ["co-authored-by:", "signed-off-by:"]
## Drawn in HudWidgets.TEXT_FONT, which has it (the pixel game font does not).
const BULLET := "•"


## Groups `commits` (the compare API's list, oldest first) under the tags in `tags`
## (the tags API's list) that point at them; commits after the last tagged one go
## under `latest_tag`. Returns [{version, commits: [{subject, body}]}], newest first.
static func group(commits: Array, tags: Array, latest_tag: String) -> Array:
	var tag_at := {}
	for tag in tags:
		if tag is Dictionary and tag.get("commit") is Dictionary:
			tag_at[String(tag["commit"].get("sha", ""))] = String(tag.get("name", ""))
	var groups: Array = []
	var pending: Array = []
	for entry in commits:
		if not (entry is Dictionary) or not (entry.get("commit") is Dictionary):
			continue
		pending.append(parse_message(String(entry["commit"].get("message", ""))))
		var sha := String(entry.get("sha", ""))
		if tag_at.has(sha):
			groups.append({"version": tag_at[sha], "commits": pending})
			pending = []
	if not pending.is_empty():
		groups.append({"version": latest_tag, "commits": pending})
	groups.reverse()
	for release in groups:
		release["commits"].reverse()
	return groups


## A commit message as its subject line and its body, the body's wrapped lines
## joined back into paragraphs and its author trailers dropped.
static func parse_message(message: String) -> Dictionary:
	var lines := message.replace("\r", "").split("\n")
	var subject := lines[0].strip_edges() if lines.size() > 0 else ""
	var paragraphs: Array = []
	var current := ""
	for i in range(1, lines.size()):
		var line := lines[i].strip_edges()
		if TRAILERS.any(func(trailer: String) -> bool: return line.to_lower().begins_with(trailer)):
			continue
		if line.is_empty():
			if not current.is_empty():
				paragraphs.append(current)
				current = ""
		elif line.begins_with("- ") or line.begins_with("* "):
			if not current.is_empty():
				paragraphs.append(current)
			current = line
		else:
			current = line if current.is_empty() else current + " " + line
	if not current.is_empty():
		paragraphs.append(current)
	return {"subject": subject, "body": "\n".join(paragraphs)}


## The groups as BBCode: each release a heading, each commit a bullet with its
## body beneath in a dimmer colour. `more` counts commits the compare left out.
static func to_bbcode(groups: Array, heading: Color, body: Color, more := 0) -> String:
	var out := PackedStringArray()
	var dim := body.to_html(false)
	for release in groups:
		out.append("[font_size=17][color=#%s]%s[/color][/font_size]" % [heading.to_html(false), _escape(release["version"])])
		for change in release["commits"]:
			out.append("[indent]%s [b]%s[/b][/indent]" % [BULLET, _escape(change["subject"])])
			if not String(change["body"]).is_empty():
				out.append("[indent][indent][color=#%s][font_size=12]%s[/font_size][/color][/indent][/indent]" % [dim, _escape(change["body"])])
		out.append("")
	if more > 0:
		out.append(TranslationServer.translate("[color=#%s]...and %d more changes not shown.[/color]" if more > 1
			else "[color=#%s]...and %d more change not shown.[/color]") % [dim, more])
	return "\n".join(out).strip_edges()


## Commit text shown literally: an opening bracket would start a BBCode tag.
static func _escape(text: String) -> String:
	return text.replace("[", "[lb]")
