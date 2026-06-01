-- cqueues built for Lua 5.5.
--
-- This fork's only change from upstream is overlaying the current (5.5-aware)
-- compat53 c-api shim; upstream cqueues' own GNUmakefile already understands
-- Lua 5.5 (KNOWN_APIS, lua55 paths, all5.5/install5.5 targets). The stale
-- vendored compat53 was the sole blocker. See the lua55 branch.
package = "cqueues"
version = "scm-1"
source = {
   url = "git+https://github.com/andrewstarks/cqueues.git",
   branch = "lua55",
}
description = {
   summary = "Continuation Queues: async networking/threading for Lua (Lua 5.5 build)",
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
