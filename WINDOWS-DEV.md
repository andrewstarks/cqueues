# Windows development bootstrap

> **Fork-local dev note** (`andrewstarks/cqueues`). This documents *our*
> Windows-port workflow — it is **not** part of the cqueues library and must not
> land in an upstream `wahern/cqueues` PR (keep that diff limited to `src/`,
> `doc/`, `regress/`).

Windows support is planned and tracked as a **beads** epic. The plan and all
tickets live in a Dolt issue database that syncs over this fork's
`refs/dolt/data` git ref — **not** in the normal git tree. `.beads/` is
gitignored, so a fresh clone has no tickets until you pull them.

## Get the tickets on a fresh clone

Requires GitHub **SSH** keys on this machine (the Dolt remote uses `git+ssh://`).

```sh
bd init                                                              # create local .beads/ (prefix auto-detects: cqueues)
bd dolt remote add origin git+ssh://git@github.com/andrewstarks/cqueues.git
bd dolt pull
bd ready                                                             # should list cqueues-bp8.1
```

If the pull does not populate (cold-start Dolt quirks), the guaranteed fallback
is to copy the `.beads/` directory from the Mac into this clone.

## Where the work lives

- **Epic `cqueues-bp8`** — *windows support: wepoll (IOCP-backed epoll) port*.
  Run `bd show cqueues-bp8` for the full architecture and the 13-ticket plan, and
  `bd prime` to re-orient on the beads workflow.
- **Start at `cqueues-bp8.1`** — the wepoll spike. It is the only ready ticket;
  everything else gates behind it, and it *must* run on Windows (prove
  epoll-over-loopback, decide the fd-type and `WSAStartup` policy).
- **DNS-SD critical path:** `.1 → (.2 ∥ .3) → (.4 ∥ .5) → .6 → .13`.
  Signal/notify/thread only need stub-or-omit; multicast (`cqueues-bp8.13`) is
  the load-bearing Winsock piece for the ldnssd consumer.

## Approach in one paragraph

Preserve cqueues' readiness model — don't invert it to IOCP completion. Sit
[wepoll](https://github.com/piscisaureus/wepoll) (the epoll API implemented over
IOCP) underneath, vendored unmodified, so the coroutine scheduler and the
`(ok, errno)` idiom never change. All Windows socket code is quarantined in one
shim (`src/lib/compat_win32.{h,c}`) that plugs into the existing fd choke points
in `src/cqueues.h`; the two pollers (`src/cqueues.c`, `src/lib/kpoll.c`) each get
a parallel `ENABLE_WEPOLL` branch. `int fd` stays the public type, cast to
`SOCKET` only at the Winsock boundary.

## Toolchain

MinGW-w64 (matches the existing GNU make + gcc/clang build). The module builds as
a `.dll` linked against `-lws2_32`, not a `.so`/`.bundle`; details in ticket
`cqueues-bp8.3`. You can compile-check from the Mac with a mingw-w64 cross
toolchain, but behavior must be verified on Windows.
