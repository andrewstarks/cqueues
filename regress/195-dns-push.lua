#!/bin/sh
_=[[
	. "${0%%/*}/regress.sh"
	exec runlua "$0" "$@"
]]
require"regress".export".*"

local packet = require"cqueues.dns.packet"
local record = require"cqueues.dns.record"

local s = packet.section
local t = record.type
local c = record.class

-- decode anchors names (dns_d_expand appends a trailing '.'); compare on labels.
local function fqdn(name)
	return (string.gsub(name, "%.$", ""))
end

--
-- Build a packet with a QUESTION and a PTR ANSWER, then round-trip it
-- through the wire and confirm the answer reads back (RFC 1035 §3.3 PTR
-- rdata is a single domain-name; the codec compresses it).
--
local p = packet.new()

check(p:push(s.QUESTION, "_x._tcp.local", t.PTR, c.IN))
check(p:push(s.ANSWER, "_x._tcp.local", t.PTR, c.IN, 4500, "Inst._x._tcp.local"))

local q = packet.new()
check(q:load(p:dump()))

-- the question survived
local question
for rr in q:grep{ section = s.QUESTION } do
	question = rr
end
check(question, "question present")
check(fqdn(question:name()) == "_x._tcp.local", "question owner name")
check(question:type() == t.PTR, "question type PTR")

-- the PTR answer round-tripped, rdata and all
local answer
for rr in q:grep{ section = s.ANSWER } do
	answer = rr
end
check(answer, "answer present")
check(fqdn(answer:name()) == "_x._tcp.local", "answer owner name")
check(answer:type() == t.PTR, "answer type PTR")
check(answer:class() == c.IN, "answer class IN")
check(answer:ttl() == 4500, "answer ttl preserved")
check(fqdn(answer:host()) == "Inst._x._tcp.local", "answer PTR target")

--
-- SRV / A / AAAA round-trip (RFC 2782; A/AAAA are presentation-form
-- addresses marshalled via inet_pton).
--
local rec = packet.new()
check(rec:push(s.ANSWER, "Inst._x._tcp.local", t.SRV, c.IN, 120, {0, 0, 631, "host.local"}))
check(rec:push(s.ANSWER, "host.local", t.A, c.IN, 120, "192.0.2.7"))
check(rec:push(s.ANSWER, "host.local", t.AAAA, c.IN, 120, "2001:db8::7"))

local back = packet.new()
check(back:load(rec:dump()))

local srv, a, aaaa
for rr in back:grep{ section = s.ANSWER } do
	if rr:type() == t.SRV then srv = rr
	elseif rr:type() == t.A then a = rr
	elseif rr:type() == t.AAAA then aaaa = rr end
end

check(srv, "SRV present")
check(srv:priority() == 0, "SRV priority")
check(srv:weight() == 0, "SRV weight")
check(srv:port() == 631, "SRV port")
check(fqdn(srv:target()) == "host.local", "SRV target")

check(a, "A present")
check(a:addr() == "192.0.2.7", "A address")

check(aaaa, "AAAA present")
check(aaaa:addr() == "2001:db8::7", "AAAA address")

--
-- TXT preserves each character-string's boundary on the wire (RFC 6763 §6),
-- even though the decoder flattens them on read-back.
--
local txtp = packet.new()
check(txtp:push(s.ANSWER, "Inst._x._tcp.local", t.TXT, c.IN, 4500, {"rp=ipp/print", "x=y"}))
local txtwire = txtp:dump()

-- two distinct character-strings on the wire: <12>"rp=ipp/print"<3>"x=y"
check(txtwire:find("\12rp=ipp/print\3x=y", 1, true), "TXT strings keep their boundaries on the wire")

-- the same bytes as a single string serialize differently (one <15> octet)
local onep = packet.new()
check(onep:push(s.ANSWER, "Inst._x._tcp.local", t.TXT, c.IN, 4500, "rp=ipp/printx=y"))
check(onep:dump():find("\15rp=ipp/printx=y", 1, true), "single string is one character-string")
check(txtwire ~= onep:dump(), "boundary-preserved TXT differs from flattened TXT")

-- and it still round-trips through grep (decode flattens to concatenated content)
local txtback = packet.new()
check(txtback:load(txtwire))
local txt
for rr in txtback:grep{ section = s.ANSWER, type = t.TXT } do txt = rr end
check(txt, "TXT present")
check(txt:data() == "rp=ipp/printx=y", "TXT decodes to flattened content")

-- a malformed address returns (nil, EINVAL), never an optimistic success
local bad = packet.new()
local badok, badwhy = bad:push(s.ANSWER, "host.local", t.A, c.IN, 120, "not.an.address")
check(not badok, "bad address rejected")
check(badwhy == errno.EINVAL, "bad address returns EINVAL")

--
-- The mDNS class top bit passes through: cache-flush on a response record
-- (RFC 6762 §10.2) / unicast-response on a question (§5.4). toconst() would
-- otherwise reject IN|0x8000 as an unknown class.
--
local TOPBIT = 0x8000

local fp = packet.new()
check(fp:push(s.ANSWER, "host.local", t.A, {flush = true}, 120, "192.0.2.7"))

local fback = packet.new()
check(fback:load(fp:dump()))
local frr
for rr in fback:grep{ section = s.ANSWER } do frr = rr end
check(frr, "cache-flush record present")
check(frr:class() == c.IN + TOPBIT, "cache-flush bit set on class")

-- the numeric form (IN with the bit already set) is equivalent
local np = packet.new()
check(np:push(s.ANSWER, "host.local", t.A, c.IN + TOPBIT, 120, "192.0.2.7"))
check(np:dump() == fp:dump(), "numeric top-bit class equals {flush=true}")

-- a base class with the bit cleared still round-trips as a plain class
local plain = packet.new()
check(plain:push(s.ANSWER, "host.local", t.A, c.IN, 120, "192.0.2.7"))
local prr
for rr in plain:load(plain:dump()):grep{ section = s.ANSWER } do prr = rr end
check(prr:class() == c.IN, "plain class has no top bit")

--
-- Section order is enforced: pushing a QUESTION after an ANSWER already
-- exists must fail rather than silently corrupt the packet.
--
local ooo = packet.new()
check(ooo:push(s.ANSWER, "_x._tcp.local", t.PTR, c.IN, 4500, "Inst._x._tcp.local"))
local ok, why = ooo:push(s.QUESTION, "_x._tcp.local", t.PTR, c.IN)
check(not ok, "out-of-order push rejected")
check(type(why) == "number", "out-of-order push returns a numeric error")

--
-- Raw-RDATA escape hatch: for an rrtype cqueues does not model, give the
-- numeric type code and the already-encoded RDATA, taken verbatim. mDNS NSEC
-- (rrtype 47) negative responses are built this way (RFC 6762 §6.1). The
-- decode side parses unknown types, so the record round-trips through grep.
--
local NSEC = 47
check(record.NSEC == nil, "rrtype 47 is expected to be unmodeled")

-- opaque-to-cqueues rdata: a next-domain name plus a type-bitmap window.
local nsecrd = "\4host\5local\0".."\0\1\64"

local rawp = packet.new()
check(rawp:push(s.ANSWER, "host.local", NSEC, c.IN, 120, nsecrd))

local rawback = packet.new()
check(rawback:load(rawp:dump()))
local raw
for rr in rawback:grep{ section = s.ANSWER } do raw = rr end
check(raw, "raw record present")
check(raw:type() == NSEC, "raw record type 47")
check(fqdn(raw:name()) == "host.local", "raw record owner name")
check(raw:class() == c.IN, "raw record class IN")
check(raw:ttl() == 120, "raw record ttl preserved")
check(raw:rdata() == nsecrd, "raw RDATA preserved verbatim")

-- an unmodeled rrtype given by name (rather than a numeric code) is rejected
local nameok = pcall(function ()
	packet.new():push(s.ANSWER, "host.local", "NSEC", c.IN, 120, nsecrd)
end)
check(not nameok, "unmodeled type given by name is rejected")

say("OK")
