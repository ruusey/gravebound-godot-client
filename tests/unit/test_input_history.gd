extends GutTest

## The sent-line history the chat line steps through with Up and Down.


func test_up_steps_back_newest_first_and_stops_at_the_oldest():
	var history := InputHistory.new()
	for line in ["one", "two", "three"]:
		history.record(line)
	assert_eq(history.older(""), "three")
	assert_eq(history.older("three"), "two")
	assert_eq(history.older("two"), "one")
	assert_eq(history.older("one"), "one", "stays on the oldest")


func test_down_steps_forward_back_to_the_draft():
	var history := InputHistory.new()
	history.record("/who")
	history.record("/tp Ruu")
	assert_eq(history.older("half typ"), "/tp Ruu")
	assert_eq(history.older("/tp Ruu"), "/who")
	assert_eq(history.newer("/who"), "/tp Ruu")
	assert_eq(history.newer("/tp Ruu"), "half typ", "the draft that was being typed")
	assert_eq(history.newer("half typ"), "half typ", "nothing newer than the draft")


func test_it_keeps_only_the_last_ten():
	var history := InputHistory.new()
	for i in 12:
		history.record("line %d" % i)
	assert_eq(history.size(), InputHistory.DEFAULT_CAPACITY)
	var oldest := ""
	for i in 20:
		oldest = history.older(oldest)
	assert_eq(oldest, "line 2", "the first two fell off")


func test_a_repeat_and_a_blank_are_not_kept_twice():
	var history := InputHistory.new()
	history.record("/nexus")
	history.record("/nexus")
	history.record("   ")
	assert_eq(history.size(), 1)


func test_an_empty_history_leaves_the_line_alone():
	var history := InputHistory.new()
	assert_eq(history.older("typing"), "typing")
	assert_eq(history.newer("typing"), "typing")
