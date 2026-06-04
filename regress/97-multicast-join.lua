#!/bin/sh
_=[[
	. "${0%%/*}/regress.sh"
	exec runlua "$0" "$@"
]]
require"regress".export".*"

-- socket:join(group [, interface]) / socket:leave(group [, interface]) map to
-- IP_ADD_MEMBERSHIP / IPV6_JOIN_GROUP (and the DROP/LEAVE counterparts),
-- selected by the address family of the group string (RFC 1112 sec 7.1's
-- JoinHostGroup model; RFC 3493 sec 5.2 for IPv6). The interface is selected by
-- index -- name (if_nametoindex(3)) or number -- via the protocol-independent
-- RFC 3678 group_req API where available. Applied at call time on the live
-- socket: a kernel rejection (e.g. a non-multicast group) surfaces as
-- (nil, errno) -- never an optimistic success -- while an unparseable group or
-- an unknown interface name is rejected up front as a Lua argument error.

local fileresult = auxlib.fileresult

local function new_dgram(host)
	local so = socket.listen{ host = host, port = 0, type = socket.SOCK_DGRAM }
	so:onerror(function (s, op, why, lvl) return why end)
	return so
end

-- Find a real, multicast-capable loopback interface named portably: lo0 on
-- macOS/BSD, lo on Linux, else index 1. An unspecified interface (index 0) is
-- not portable -- some kernels (e.g. macOS) require an explicit interface and
-- reject 0 -- so the tests join on a named/indexed loopback. Returns the first
-- candidate (name or index) that both binds and joins. join() raises on an
-- unknown name (if_nametoindex returns 0), so probe under pcall.
local function loopback_if()
	for _, cand in ipairs{ "lo0", "lo", 1 } do
		local so = new_dgram("127.0.0.1")
		if so:listen() then
			local ok, joined = pcall(so.join, so, "224.0.0.251", cand)
			if ok and joined then
				so:leave("224.0.0.251", cand)
				return cand
			end
		end
	end
end

check(cqueues.new():wrap(function ()
	local lo = loopback_if()
	check(lo ~= nil, "no usable loopback interface found for multicast join")
	info("using loopback interface %s", tostring(lo))

	-- IPv4: join then leave 224.0.0.251 on the loopback interface.
	local v4 = new_dgram("127.0.0.1")
	check(v4:listen())
	check(v4:join("224.0.0.251", lo))
	check(v4:leave("224.0.0.251", lo))

	-- IPv6: the family-aware path applies IPV6_JOIN_GROUP / IPV6_LEAVE_GROUP.
	local v6 = new_dgram("::1")
	check(v6:listen())
	check(v6:join("FF02::FB", lo))
	check(v6:leave("FF02::FB", lo))

	-- A non-multicast (but well-formed) group is rejected by the kernel; the
	-- real errno is surfaced rather than swallowed. The exact code is
	-- platform-specific, so we assert only that it failed with some errno.
	local bad = new_dgram("127.0.0.1")
	check(bad:listen())

	local ok, why, error = fileresult(bad:join("127.0.0.1", lo))
	info("join non-multicast group -> %s error:%d (%s)", tostring(ok), error or 0, tostring(why))
	check(not ok, "join of a non-multicast group unexpectedly succeeded")
	check(error ~= nil, "expected an errno for a non-multicast group, got none")

	-- An unparseable group cannot be turned into a sockaddr and is rejected at
	-- the call site, before any setsockopt.
	local pok = pcall(v4.join, v4, "cqueues.no.such.group", lo)
	check(not pok, "unparseable multicast group unexpectedly accepted")

	-- An unknown interface *name* cannot be resolved by if_nametoindex(3) and is
	-- likewise rejected up front.
	local nok = pcall(v4.join, v4, "224.0.0.251", "cqueues_no_such_if")
	check(not nok, "unknown join interface name unexpectedly accepted")
end):loop())

say("OK")
