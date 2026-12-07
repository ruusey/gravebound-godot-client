extends GutTest

## Where the login screen's server picker pings each server.

const USEAST := {"name": "us-east", "slug": "useast", "host": "100.55.103.226", "route": "/ws/useast"}


func test_a_server_behind_the_ingress_is_pinged_through_it():
	# The registry's host is the node's own address (127.0.0.1 on the shared box), never the player's.
	assert_eq(ServerPing.url(USEAST, "https://grave-bound.com"), "https://grave-bound.com/ping/useast")


func test_without_the_ingress_the_node_is_pinged_on_its_admin_port():
	assert_eq(ServerPing.url(USEAST, "http://10.0.0.5:8080"), "http://100.55.103.226:8088/admin/ping")


func test_a_local_server_is_pinged_on_localhost():
	assert_eq(ServerPing.url({"local": true, "host": "127.0.0.1"}, "https://grave-bound.com"),
		"http://127.0.0.1:8088/admin/ping")
