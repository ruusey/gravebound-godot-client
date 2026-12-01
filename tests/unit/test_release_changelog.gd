extends GutTest

## The update dialog's "what's new": commits grouped under the release that shipped
## them, newest first, with readable bodies.


static func _commit(sha: String, message: String) -> Dictionary:
	return {"sha": sha, "commit": {"message": message}}


static func _tag(name: String, sha: String) -> Dictionary:
	return {"name": name, "commit": {"sha": sha}}


func test_commits_group_under_the_tag_that_shipped_them_newest_release_first():
	var commits := [_commit("a", "One"), _commit("b", "Two"), _commit("c", "Three")]
	var groups := ReleaseChangelog.group(commits, [_tag("v1.0.1", "a"), _tag("v1.0.2", "c")], "v1.0.2")
	assert_eq(groups.map(func(g: Dictionary) -> String: return g["version"]), ["v1.0.2", "v1.0.1"])
	assert_eq(groups[0]["commits"].map(func(c: Dictionary) -> String: return c["subject"]), ["Three", "Two"],
		"newest change first inside a release")
	assert_eq(groups[1]["commits"][0]["subject"], "One")


func test_commits_past_the_last_tag_go_under_the_latest_release():
	var groups := ReleaseChangelog.group([_commit("a", "One"), _commit("b", "Two")], [], "v2.0.0")
	assert_eq(groups.size(), 1)
	assert_eq(groups[0]["version"], "v2.0.0")
	assert_eq(groups[0]["commits"].size(), 2)


func test_a_message_unwraps_its_paragraphs_and_drops_author_trailers():
	var parsed := ReleaseChangelog.parse_message(
		"Subject line\n\nFirst paragraph wrapped\nover two lines.\n\nSecond one.\n\nCo-Authored-By: Someone <a@b.c>\n")
	assert_eq(parsed["subject"], "Subject line")
	assert_eq(parsed["body"], "First paragraph wrapped over two lines.\nSecond one.")


func test_list_items_in_a_body_stay_on_their_own_lines():
	var parsed := ReleaseChangelog.parse_message("Subject\n\n- first item\n  continues\n- second item")
	assert_eq(parsed["body"], "- first item continues\n- second item")


func test_bbcode_has_a_heading_per_release_and_a_bullet_per_change():
	var groups := [{"version": "v1.0.2", "commits": [{"subject": "Fix [thing]", "body": "Why it broke."}]}]
	var text := ReleaseChangelog.to_bbcode(groups, Color.GOLD, Color.GRAY)
	assert_string_contains(text, "v1.0.2")
	assert_string_contains(text, ReleaseChangelog.BULLET + " [b]Fix [lb]thing][/b]", "brackets shown literally")
	assert_string_contains(text, "Why it broke.")


func test_the_bbcode_parses_without_error_in_a_label():
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	add_child_autofree(label)
	var groups := [{"version": "v1", "commits": [{"subject": "A", "body": "b\nc"}, {"subject": "D", "body": ""}]}]
	label.text = ReleaseChangelog.to_bbcode(groups, Color.GOLD, Color.GRAY, 3)
	var shown := label.get_parsed_text()
	assert_string_contains(shown, "v1")
	assert_string_contains(shown, "A")
	assert_string_contains(shown, "3 more changes not shown")
	assert_false(shown.contains("[indent]"), "tags were parsed, not printed")
