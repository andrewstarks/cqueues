#!/bin/sh
_=[[
	. "${0%%/*}/regress.sh"
	exec runlua "$0" "$@"
]]
require"regress".export".*"

-- The .multicast_if option maps to IP_MULTICAST_IF / IPV6_MULTICAST_IF and
-- selects the interface used for outgoing multicast. The interface is named by
-- index (RFC 3493 sec 5.2: IPV6_MULTICAST_IF takes an unsigned int index; the
-- IPv4 path carries it in struct ip_mreqn's imr_ifindex) or by name, resolved
-- with if_nametoindex(3). Binding (and therefore the setsockopt) is deferred
-- until con:listen(), so a kernel rejection surfaces there as (nil, errno) --
-- never an optimistic success -- while an unknown interface name, which cannot
-- be resolved to an index, is rejected up front at construction.

local fileresult = auxlib.fileresult

-- Find a real, multicast-capable loopback interface named portably: lo0 on
-- macOS/BSD, lo on Linux, else fall back to index 1. Returns the first
-- candidate (name or index) that both resolves and binds.
local function loopback_if()
	for _, cand in ipairs{ "lo0", "lo", 1 } do
		local ok, so = pcall(socket.listen, { host = "127.0.0.1", port = 0, type = socket.SOCK_DGRAM, multicast_if = cand })
		if ok then
			so:onerror(function (s, op, why, lvl) return why end)
			if so:listen() then
				return cand
			end
		end
	end
end

check(cqueues.new():wrap(function ()
	local lo = loopback_if()
	check(lo ~= nil, "no usable loopback interface found for multicast_if")
	info("using loopback interface %s", tostring(lo))

	-- A valid interface is accepted and bind succeeds, for both families.
	local v4 = socket.listen{ host = "127.0.0.1", port = 0, type = socket.SOCK_DGRAM, multicast_if = lo }
	check(v4:listen())

	-- The family-aware path applies IPV6_MULTICAST_IF instead.
	local v6 = socket.listen{ host = "::1", port = 0, type = socket.SOCK_DGRAM, multicast_if = lo }
	check(v6:listen())

	-- A nonexistent interface index is rejected by the kernel; the real errno is
	-- surfaced rather than swallowed. The exact code is platform-specific, so we
	-- assert only that it failed with some errno.
	local bad = socket.listen{ host = "127.0.0.1", port = 0, type = socket.SOCK_DGRAM, multicast_if = 0x7ffffffe }
	bad:onerror(function (so, op, why, lvl) return why end)

	local ok, why, error = fileresult(bad:listen())
	info("bad multicast_if index -> %s error:%d (%s)", tostring(ok), error or 0, tostring(why))
	check(not ok, "bad multicast_if index unexpectedly accepted")
	check(error ~= nil, "expected an errno for a bad multicast_if index, got none")

	-- An unknown interface *name* cannot be resolved by if_nametoindex(3) and is
	-- rejected at construction, before any socket is created.
	local pok, perr = pcall(socket.listen, { host = "127.0.0.1", port = 0, type = socket.SOCK_DGRAM, multicast_if = "cqueues_no_such_if" })
	info("unknown multicast_if name -> ok:%s (%s)", tostring(pok), tostring(perr))
	check(not pok, "unknown multicast_if interface name unexpectedly accepted")
end):loop())

say("OK")
