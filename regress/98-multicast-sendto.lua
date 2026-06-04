#!/bin/sh
_=[[
	. "${0%%/*}/regress.sh"
	exec runlua "$0" "$@"
]]
require"regress".export".*"

-- socket:sendto(data, host, port) / socket:recvfrom([maxlen]) carry the peer
-- address explicitly, for unconnected datagram sockets where send/recv have no
-- fixed peer. They map to sendmsg(2)/recvmsg(2) with msg_name set: the
-- destination on send, the source filled in on receive (POSIX sendmsg/recvmsg;
-- man 2 recvmsg). Returning the source is what makes RFC 6762 sec 6's
-- source-port filter enforceable from Lua. Both bypass I/O buffering -- a
-- datagram is one framed message, not a byte stream. A failed syscall surfaces
-- as (nil, errno) -- never an optimistic success -- and an unparseable host or
-- out-of-range port is rejected up front as a Lua argument error.

local fileresult = auxlib.fileresult

local function new_dgram(host)
	local so = socket.listen{ host = host, port = 0, type = socket.SOCK_DGRAM }
	so:onerror(function (s, op, why, lvl) return why end)
	return so
end

-- The bound (host, port) of a listening datagram socket, via localname.
local function nameof(so)
	check(so:listen())
	local af, host, port = so:localname()
	check(host and port, "could not determine bound datagram address")
	return host, port
end

check(cqueues.new():wrap(function ()
	-- IPv4: sendto one loopback socket from another, recvfrom the bytes AND
	-- the source host/port -- which must match the sender's bound address.
	local rx = new_dgram("127.0.0.1")
	local tx = new_dgram("127.0.0.1")
	local rxhost, rxport = nameof(rx)
	local txhost, txport = nameof(tx)

	check(tx:sendto("hello-v4", rxhost, rxport))

	check(cqueues.poll(rx, 1))
	local data, srchost, srcport = rx:recvfrom()
	info("v4 recvfrom -> %q from %s:%s (sender %s:%s)", tostring(data), tostring(srchost), tostring(srcport), tostring(txhost), tostring(txport))
	check(data == "hello-v4", "datagram payload mismatch")
	check(srchost == txhost, "source host mismatch")
	check(srcport == txport, "source port mismatch -- RFC 6762 sec 6 filter would be unenforceable")

	-- IPv6 (::1) leg: exercises the AF_INET6 sa_pton/sa_port path on both ends.
	local rx6 = new_dgram("::1")
	local tx6 = new_dgram("::1")
	local rx6host, rx6port = nameof(rx6)
	local tx6host, tx6port = nameof(tx6)

	check(tx6:sendto("hello-v6", rx6host, rx6port))

	check(cqueues.poll(rx6, 1))
	local data6, src6host, src6port = rx6:recvfrom()
	info("v6 recvfrom -> %q from %s:%s (sender %s:%s)", tostring(data6), tostring(src6host), tostring(src6port), tostring(tx6host), tostring(tx6port))
	check(data6 == "hello-v6", "datagram payload mismatch (v6)")
	check(src6port == tx6port, "source port mismatch (v6)")

	-- A short maxlen truncates the datagram; recvfrom reports ENOBUFS rather
	-- than silently returning a shortened message (man 2 recvmsg, MSG_TRUNC).
	check(tx:sendto("0123456789", rxhost, rxport))
	check(cqueues.poll(rx, 1))
	local tdata, why, error = fileresult(rx:recvfrom(4))
	info("recvfrom maxlen=4 of a 10-byte datagram -> %s error:%d (%s)", tostring(tdata), error or 0, tostring(why))
	check(tdata == nil, "truncated datagram unexpectedly returned data")
	check(error ~= nil, "expected an errno for a truncated datagram, got none")

	-- An unparseable destination address cannot be turned into a sockaddr and
	-- is rejected at the call site, before any sendmsg.
	local bok = pcall(tx.sendto, tx, "data", "cqueues.no.such.host", rxport)
	check(not bok, "unparseable sendto host unexpectedly accepted")

	-- An out-of-range port is likewise an argument error.
	local pok = pcall(tx.sendto, tx, "data", rxhost, 70000)
	check(not pok, "out-of-range sendto port unexpectedly accepted")
end):loop())

say("OK")
