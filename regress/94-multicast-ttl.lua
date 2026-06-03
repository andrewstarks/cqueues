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
end):loop())

say("OK")
