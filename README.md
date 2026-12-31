# blood-lg

A modern, hardened, single-binary **Network Looking Glass** written in [Blood](https://github.com/blood-lang/blood) on top of [`blood-net`](https://github.com/z23/blood-net).

Built as a clean-room replacement for legacy Python/Node looking glasses with first-class **Arista EOS (+VRF)** support, a built-in **BMP v3 RIB** collector, live **RPKI-RTR (ROV + ASPA)** validation, **SQLite WAL** caching & shareable snapshots, and a zero-build embedded Web UI.

## Status (`v0.1.0`)

- Verified end-to-end with unit tests, `http.TestServer` integration tests, `blood lint` (0 findings), and interactive browser testing of `--demo` mode.
- Designed and unit-tested against Arista EOS (+VRF) `| json` outputs, BMP v3 streams, and RPKI-RTR v2/v1; initial production burn-in against live EOS routers, BMP speakers, and Routinator/StayRTR instances is next — use `blood-lg test` to validate each device before exposing it publicly.

## Highlights

- **Single native binary, zero runtime dependencies** — no Python, no Redis, no Node/npm build pipeline, no `pickle`.
- **Dual data plane:**
  - **Live Arista EOS (+VRF) over SSH (`net.cli`)** — structured `| json` BGP parsing, VRF-aware `show bgp vrf <VRF>` / `ping vrf <VRF>` / `traceroute vrf <VRF>` with configurable `source_in_vrf`, `ProxyJump` (`-J`), `known_hosts_file`, strict `HostKeyPolicy`, and per-device concurrency caps.
  - **Built-in BMP v3 collector (`net.bgp.io`)** — sub-millisecond BGP exact/LPM route, community, and linear-time AS-path regex lookups straight from RAM without touching router VTYs.
- **Built-in RPKI-RTR (RFC 6810 / RFC 8210 v2 + v1 fallback)** — live **ROV** (`Valid` / `Invalid` / `Unknown`) and **ASPA** upstream path verification overlaid onto both BMP and EOS routes.
- **Interactive Web UI:**
  - Vantage-point cards with VRF / BMP / EOS badges and multi-location fan-out.
  - Structured BGP route tables with client-side filter, community labeling/filtering, RPKI ROV & ASPA badges, and **interactive inline SVG AS-path DAG** visualization.
  - Structured traceroute hop table (with MPLS labels, RTT sparkbars, loss %) and ping KPI cards.
  - Shareable snapshots (`/?share=<id>`) with server-hashed delete tokens, browser query history, dark/light theme, and live BMP/RPKI telemetry modal.
- **Hardened by construction:**
  - Zero `std.Unsafe`, zero custom C files.
  - Strict input validation: IPv4/IPv6 class filtering, IPv6 zone rejection, `?` help-key & control/Unicode/shell-metacharacter rejection, BGP community grammar, linear-time `pkg/regex` (ReDoS-proof), server-side `select` allowlist checks, empty-target rejection.
  - Pre-body 16 KiB limit, non-blocking `http.WorkerPool`, trusted-proxy right-to-left client IP extraction, IPv6 `/64` + global rate limiting enabled by default, configurable `cors_origins` allowlist + `OPTIONS` preflight, sanitized public error messages (never leaking router IPs, CLI prompts, or credentials), and Prometheus `/metrics`.

## Quick Start (Demo Mode)

Run immediately with zero routers or external services:

```bash
blood build --release blood_lg.main -o target/blood-lg
./target/blood-lg serve --demo --bind 127.0.0.1:8080
```

Open `http://127.0.0.1:8080` to explore:
- **Sydney Edge 01** (`BMP v3 + EOS` hybrid global table)
- **Sydney Edge 01 (VRF INET)** (`EOS JSON + VRF INET`, including custom `BGP Peer Table` select directive)
- **Melbourne Core 01** (`BMP Only` vantage point)
- Pre-seeded RPKI Valid (`1.1.1.1`, `8.8.8.8`, `2606:4700:4700::1111`), RPKI Invalid hijack (`198.51.100.0/24`), and ASPA customer/valley-leak routes (`203.0.113.0/24`).

## Production Deployment

1. Copy [`examples/blood-lg.toml`](examples/blood-lg.toml) to `/etc/blood-lg/blood-lg.toml` and edit your devices, VRFs, BMP/RPKI settings, and `trusted_proxies`.
2. Validate the configuration:
   ```bash
   blood-lg check --config /etc/blood-lg/blood-lg.toml
   ```
3. Verify live connectivity to a router:
   ```bash
   blood-lg test --config /etc/blood-lg/blood-lg.toml syd-edge01-inet --target 1.1.1.1
   ```
4. Start the daemon bound to **loopback** behind a TLS reverse proxy (Caddy / NGINX / Envoy):
   ```bash
   blood-lg serve --config /etc/blood-lg/blood-lg.toml
   ```

> **Reverse-proxy note:** Bind `[server].bind` to loopback (`127.0.0.1:8080` or `[::1]:8080`) behind a reverse proxy that sets `X-Forwarded-For` (or a custom `client_ip_header`). Forwarding headers are intentionally ignored on non-loopback binds so direct clients cannot spoof rate-limit buckets.

## Workspace Layout

| Package | Namespace | Responsibility |
| --- | --- | --- |
| `pkg/core` | `lg.core` | Domain types, sanitized errors, TOML config + `${ENV}` expansion, strict validation, EOS (+VRF) command planner |
| `pkg/parse` | `lg.parse` | Arista EOS `\| json` BGP parser, community filter/labeler, traceroute & ping parsers, layered AS-path DAG builder |
| `pkg/exec` | `lg.exec` | Per-device concurrency limiter, live RPKI-RTR (ROV+ASPA), BMP v3 collector + RIB, Arista SSH `net.cli` executor |
| `pkg/store` | `lg.store` | SQLite WAL query cache, share snapshots with BLAKE3-hashed delete tokens, anonymized audit log |
| `pkg/enrich` | `lg.enrich` | Public-unicast-only DNS A/AAAA resolution, bounded cached PTR lookups, ASN organization annotations |
| `pkg/web` | `lg.web` | `http.WorkerPool` REST API, trusted-proxy IPv6 `/64` rate limiter, CORS, Prometheus `/metrics`, embedded SPA |
| `cmd/blood-lg` | `blood_lg` | `serve` (live / `--demo`), `check`, and `test` CLI daemon with graceful `SIGINT`/`SIGTERM` drain |

## Roadmap

- Additional router/daemon drivers: Juniper JunOS, FRRouting, BIRD, Cisco IOS-XR / NX-OS
- Passive BGP-4 feed sessions into the in-memory RIB alongside BMP v3
- Live RDAP / Team Cymru ASN & prefix enrichment
- Optional native TLS termination

## Development

```bash
blood pkg lock
blood check
blood lint
blood test
blood build --release blood_lg.main -o target/blood-lg
```
