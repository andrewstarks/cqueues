-- cqueues built for Lua 5.5, with multicast socket support and the
-- packet:push RDATA encoder -- the transport + codec a DNS-SD/mDNS browser needs.
--
-- This fork carries three additive changes over upstream:
--   1. the current (5.5-aware) compat53 c-api shim overlaid into the vendored
--      copy -- upstream cqueues' own GNUmakefile already understands Lua 5.5
--      (KNOWN_APIS, lua55 paths, all5.5/install5.5 targets); the stale vendored
--      compat53 was the sole 5.5 build blocker;
--   2. multicast socket support: the .multicast_ttl/_hops/_loop/_if options,
--      sock:join/leave, sock:sendto/recvfrom, and socket.interfaces()
--      (src/socket.c, src/lib/socket.{c,h});
--   3. resource-record RDATA encoding in cqueues.dns.packet:push, including a
--      raw-RDATA escape hatch for rrtypes cqueues does not model -- e.g. an
--      mDNS NSEC (rrtype 47) negative response (src/dns.c, src/lib/dns.{c,h},
--      src/dns.packet.lua).
--
-- This is a NUMBERED release. The version (0.1-1) is what downstreams pin, via
-- a self-hosted rocks server (the `rocks` branch of this repo, served over
-- raw.githubusercontent). source.tag is frozen here forever; the next code
-- release is a NEW rockspec (0.2-1, ...) pinning a NEW tag, so old versions stay
-- installable. Consumers depend on `cqueues >= 0.1` and never name a git tag:
--   luarocks install \
--     --server=https://raw.githubusercontent.com/andrewstarks/cqueues/rocks \
--     cqueues 0.1
package = "cqueues"
version = "0.1-1"
source = {
   url = "git+https://github.com/andrewstarks/cqueues.git",
   tag = "lua55-dnssd-20260604b",
}
description = {
   summary = "Continuation Queues: async networking/threading for Lua (Lua 5.5 build, multicast sockets, dns packet:push RDATA)",
   homepage = "http://25thandclement.com/~william/projects/cqueues.html",
   license = "MIT/X11",
}
supported_platforms = {
   "linux",
   "bsd",
   "solaris",
}
dependencies = {
   "lua >= 5.5, < 5.6",
}
external_dependencies = {
   OPENSSL = {
      header = "openssl/ssl.h",
      library = "ssl",
   },
   CRYPTO = {
      header = "openssl/crypto.h",
      library = "crypto",
   },
}
build = {
   type = "make",
   makefile = "GNUmakefile",

   build_target = "all5.5",
   build_variables = {
      CPPFLAGS = '-I"$(OPENSSL_INCDIR)" -I"$(CRYPTO_INCDIR)"',
      CFLAGS = '$(CFLAGS)',
      LDFLAGS = '$(LIBFLAG) -L"$(OPENSSL_LIBDIR)" -L"$(CRYPTO_LIBDIR)"',
      bindir = "$(LUA_BINDIR)",
      includedir = "$(LUA_INCDIR)",
      libdir = "$(LUA_LIBDIR)",
   },

   install_target = "install5.5",
   install_variables = {
      prefix = "$(PREFIX)",
      lua55cpath = "$(LIBDIR)",
      lua55path = "$(LUADIR)",
      bindir = "$(BINDIR)",
   },
}
