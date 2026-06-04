#!/bin/sh
_=[[
	. "${0%%/*}/regress.sh"
	exec runlua "$0" "$@"
]]
require"regress".export".*"

-- The .multicast_loop option maps to IP_MULTICAST_LOOP / IPV6_MULTICAST_LOOP
-- and controls whether outgoing multicast is looped back to the sending host
-- (RFC 3493 sec 5.2). Binding (and therefore the setsockopt) is deferred until
-- con:listen(), so an option error would surface there -- never as an
-- optimistic success. The Lua surface is a boolean, so both 0 and 1 are the
-- only values reachable and both are accepted by the kernel.

check(cqueues.new():wrap(function ()
	-- IPv4: disabling and enabling loopback both bind cleanly.
	local off = socket.listen{ host = "127.0.0.1", port = 0, type = socket.SOCK_DGRAM, multicast_loop = false }
	check(off:listen())

	local on = socket.listen{ host = "127.0.0.1", port = 0, type = socket.SOCK_DGRAM, multicast_loop = true }
	check(on:listen())

	-- IPv6: the family-aware path applies IPV6_MULTICAST_LOOP instead.
	local v6 = socket.listen{ host = "::1", port = 0, type = socket.SOCK_DGRAM, multicast_loop = false }
	check(v6:listen())
end):loop())

say("OK")
