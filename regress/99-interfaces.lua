#!/bin/sh
_=[[
	. "${0%%/*}/regress.sh"
	exec runlua "$0" "$@"
]]
require"regress".export".*"

-- socket.interfaces() enumerates the host's interfaces via getifaddrs(3),
-- returning a name-keyed table of { name, index, up/running/loopback/
-- multicast/broadcast/pointopoint flags, addrs = {{family, addr}, ...} }. It is
-- the discovery half of interface-scoped multicast: the name/index of a
-- multicast-capable interface feeds socket:join / the .multicast_if option, so
-- the caller can pick a link rather than rely on the kernel default. A real
-- failure surfaces as (nil, errno) -- never an optimistic success.

local fileresult = auxlib.fileresult

local ifs, why, error = fileresult(socket.interfaces())
check(ifs ~= nil, "socket.interfaces() failed: %s (%d)", tostring(why), error or 0)
check(type(ifs) == "table", "expected a table of interfaces")

-- Every host has a loopback interface; find it by its flag, portably (its name
-- is lo0 on macOS/BSD, lo on Linux). It must carry the loopback flag, be up,
-- and resolve to a nonzero if_nametoindex.
local loop
for name, iface in pairs(ifs) do
	check(iface.name == name, "interface table key %q != .name %q", tostring(name), tostring(iface.name))
	check(type(iface.index) == "number", "interface %q has no numeric index", tostring(name))
	check(type(iface.addrs) == "table", "interface %q has no addrs array", tostring(name))
	for _, t in ipairs(iface.addrs) do
		check(t.family == socket.AF_INET or t.family == socket.AF_INET6,
			"interface %q addr has unexpected family %s", tostring(name), tostring(t.family))
		check(type(t.addr) == "string" and #t.addr > 0, "interface %q addr is not a string", tostring(name))
	end
	if iface.loopback then
		loop = iface
	end
end

check(loop ~= nil, "no loopback interface reported by socket.interfaces()")
info("loopback interface %s index %d up=%s multicast=%s addrs=%d",
	loop.name, loop.index, tostring(loop.up), tostring(loop.multicast), #loop.addrs)
check(loop.up, "loopback interface is not up")
check(loop.index > 0, "loopback interface has a zero index")

-- The loopback carries 127.0.0.1 and/or ::1; assert at least one of those is
-- present and that the family/addr pairing is consistent.
local saw_v4, saw_v6 = false, false
for _, t in ipairs(loop.addrs) do
	if t.family == socket.AF_INET and t.addr == "127.0.0.1" then saw_v4 = true end
	if t.family == socket.AF_INET6 and t.addr == "::1" then saw_v6 = true end
end
check(saw_v4 or saw_v6, "loopback reported neither 127.0.0.1 nor ::1")

-- The enumerated name+index actually drives an interface-scoped join: pick the
-- loopback and join the mDNS group on it (matching 97-multicast-join.lua).
check(cqueues.new():wrap(function ()
	local so = socket.listen{ host = "127.0.0.1", port = 0, type = socket.SOCK_DGRAM }
	so:onerror(function (s, op, w, lvl) return w end)
	check(so:listen())
	if loop.multicast then
		check(so:join("224.0.0.251", loop.name), "join on enumerated loopback name failed")
		check(so:leave("224.0.0.251", loop.name))
		check(so:join("224.0.0.251", loop.index), "join on enumerated loopback index failed")
		check(so:leave("224.0.0.251", loop.index))
	else
		info("loopback is not multicast-capable here; skipping the join leg")
	end
end):loop())

say("OK")
