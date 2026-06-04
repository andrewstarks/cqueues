#!/bin/sh
_=[[
	. "${0%%/*}/regress.sh"
	exec runlua "$0" "$@"
]]
require"regress".export".*"

-- The .multicast_ttl / .multicast_hops option maps to IP_MULTICAST_TTL /
-- IPV6_MULTICAST_HOPS. Binding (and therefore the setsockopt) is deferred
-- until con:listen(), so option errors surface there -- never as an
-- optimistic success.

local fileresult = auxlib.fileresult

check(cqueues.new():wrap(function ()
	-- A valid TTL is accepted and bind succeeds.
	local con = socket.listen{ host = "127.0.0.1", port = 0, type = socket.SOCK_DGRAM, multicast_ttl = 4 }
	check(con:listen())

	-- An out-of-range TTL is rejected by the kernel; the real errno is
	-- surfaced, not swallowed. macOS and Linux both EINVAL a value > 255.
	local bad = socket.listen{ host = "127.0.0.1", port = 0, type = socket.SOCK_DGRAM, multicast_ttl = 256 }
	bad:onerror(function (so, op, why, lvl) return why end)

	local ok, why, error = fileresult(bad:listen())
	info("bad multicast_ttl -> %s error:%d (%s)", tostring(ok), error or 0, tostring(why))
	check(not ok, "bad multicast_ttl unexpectedly accepted")
	check(error == errno.EINVAL, "expected EINVAL, got %s (%s)", tostring(error), tostring(why))

	-- IPv6: the same option spells IPV6_MULTICAST_HOPS (RFC 3493 sec 5.2),
	-- an int hop limit -- -1 selects the kernel default, 0..255 are used
	-- as-is, and other values EINVAL. A valid hop count binds the v6 socket.
	local con6 = socket.listen{ host = "::1", port = 0, type = socket.SOCK_DGRAM, multicast_hops = 4 }
	check(con6:listen())

	-- An out-of-range hop count surfaces the kernel's EINVAL, like the v4 leg.
	local bad6 = socket.listen{ host = "::1", port = 0, type = socket.SOCK_DGRAM, multicast_hops = 256 }
	bad6:onerror(function (so, op, why, lvl) return why end)

	local ok6, why6, error6 = fileresult(bad6:listen())
	info("bad multicast_hops -> %s error:%d (%s)", tostring(ok6), error6 or 0, tostring(why6))
	check(not ok6, "bad multicast_hops unexpectedly accepted")
	check(error6 == errno.EINVAL, "expected EINVAL, got %s (%s)", tostring(error6), tostring(why6))
end):loop())

say("OK")
