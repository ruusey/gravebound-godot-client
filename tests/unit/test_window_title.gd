extends GutTest

## The native window's title bar reads the client name and its release version.


func test_release_version_reads_with_a_v():
	assert_eq(WindowTitle.text("1.1.42"), "GraveBound Client v1.1.42")


func test_a_tag_style_version_is_not_doubled():
	assert_eq(WindowTitle.text("v1.1.42"), "GraveBound Client v1.1.42")


func test_dev_runs_say_dev():
	assert_eq(WindowTitle.text("dev"), "GraveBound Client (dev)")


func test_no_version_is_just_the_name():
	assert_eq(WindowTitle.text(""), "GraveBound Client")
