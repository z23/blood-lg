# blood-lg

A modern, hardened, single-binary **Network Looking Glass** written in [Blood](https://github.com/anomalyco/blood) (`0.0.30`) on top of [`blood-net`](https://github.com/z23/blood-net) (`v0.9.5`).

Built as a clean-room replacement for legacy Python/Node looking glasses with multi-vendor router drivers (**Arista EOS** SSH & stateless HTTPS JSON-RPC **eAPI**, **Juniper Junos**, **FRRouting**, **BIRD 2**, **Cisco IOS-XR**, and **Cisco NX-OS**), persistent SSH session pooling, **Server-Sent Events (SSE)** live-streaming `ping` & `traceroute`, a built-in **BMP v3** & **receive-only BGP-4 speaker** RIB collector, incremental **RPKI-RTR (ROV + ASPA)** validation, **Team Cymru / WHOIS / RDAP** enrichment, **Slack / MS Teams / Generic** query webhooks, **SQLite WAL** caching & shareable snapshots, `SIGHUP` hot-reload, and a zero-build embedded Web UI.

## Highlights

- **Single native binary, zero runtime dependencies** — no Python, no Redis, no Node/npm build pipeline, no `pickle`.
- **Multi-vendor & multi-transport router plane:**
  - **Arista EOS (+VRF)** over pooled OpenSSH PTY (`net.cli`) **or** stateless HTTPS JSON-RPC 2.0 **Arista eAPI** (`runCmds` over `http.Client`, zero VTY contention).
  - **Juniper Junos** (`| display json`, `routing-instance` / `inet.0` & `inet6.0`), **FRRouting** (`vtysh` `json`), **BIRD 2** (`birdc -r` + Linux `ip vrf exec`), **Cisco IOS-XR**, and **Cisco NX-OS** (`| json`).
  - **Persistent SSH Session Pool (`SshSessionPool`)** — per-device warm PTY reuse with configurable `ssh_pool_max_idle` and `ssh_pool_ttl_secs`, automatic reconnect on stale VTY drop, tainted-session teardown on timeout/partial reads, and `SIGHUP` pool flush.
  - **Live SSE Streaming (`/api/v1/query/stream`)** — streams traceroute hops and ping replies incrementally to the browser as each probe completes on the router.
- **Built-in BMP v3 & BGP-4 Speaker RIB (`net.bgp.io` + `net.sockopt`):**
  - Sub-millisecond BGP exact/LPM route, **`longer-prefixes` (`orlonger`)**, BGP community (standard, large, extended), linear-time AS-path regex, and **BGP Peer Summary (`bgp_peers`)** queries straight from RAM.
  - Supports both inbound **BMP v3** router feeds (`PeerUp`, `PeerDown`, `RouteMonitoring`, `StatisticsReport`) and **receive-only BGP-4 speaker** sessions (`[[bgp.peer]]` outbound + `[bgp].listen` passive inbound with IPv4/IPv6 Unicast, 4-byte ASN, and ADD-PATH Receive).
  - **Multi-hop transport hardening:** RFC 2385 **TCP-MD5** (`TCP_MD5SIG` host keys and `TCP_MD5SIG_EXT` CIDR prefix keys on `[[bmp.peer]]` / `[[bgp.peer]]`), RFC 5082 single- and multi-hop **GTSM** (`TTL = 255`, `MINTTL = 256 - gtsm_max_hops`), DSCP (`48` / CS6), Linux `SO_BINDTODEVICE` (`bind_interface`), and `bmp.strict_peers` source IP/CIDR allowlisting applied strictly before `connect()` / `listen()`.
- **Incremental RPKI-RTR (RFC 6810 / RFC 8210 v2 + v1 fallback):**
  - Live **ROV** (`Valid` / `Invalid` / `Unknown`) and **ASPA** upstream/downstream path verification overlaid onto BMP, BGP-4 speaker, and CLI/eAPI routes.
  - Uses fast incremental **`SerialQuery`** delta sync after initial `ResetQuery` and enforces RFC 8210 `EndOfData` **`expire_interval`** stale-cache expiry.
- **Live Enrichment & Hostname Targets (`lg.enrich`):**
  - Automatic public-unicast hostname target resolution for `ping`, `traceroute`, and `bgp_route` (honoring `enrichment.dns_server`).
  - Live **Team Cymru DNS `TXT`** IP-to-ASN and ASN-to-Organization enrichment with bounded TTL caches and offline well-known fallback.
  - Click-to-inspect **WHOIS / RDAP Inspector** (`GET /api/v1/whois?q=AS13335` or public IP/CIDR) powered by `net.whois` (RFC 3912 referral-chasing Port 43 WHOIS with `ReferralScope.PublicOnly` + optional RFC 9083 HTTPS RDAP).
- **Asynchronous Query Webhooks (`[webhook]`):**
  - **Slack Block Kit**, **Microsoft Teams `MessageCard`**, and **Generic JSON** query notification webhooks delivered asynchronously on bounded background workers so slow endpoints never delay queries.
  - Enriches visitor `Source IP` (strictly resolved via `trusted_proxies` anti-spoofing rules) with **Source Prefix**, **Source ASN**, **Source Country**, and **Source Organization** via Team Cymru DNS `TXT` + local BMP/BGP RIB fallback, optional sanitized request headers (`include_headers`), cache-hit filtering (`include_cached`), Bearer/Basic/API-Key auth, and `blood_lg_webhooks_total` Prometheus counters.
- **Hardened & Production-Ready:**
  - Zero `std.Unsafe`, zero custom C files, `0` findings under `blood lint` (`lexicon: true`).
  - **`SIGHUP` live configuration reload** — atomically reloads devices, credentials, directives, communities, rate limits, and auth tokens while preserving active in-memory BMP/BGP RIBs and RPKI-RTR caches.
  - Optional constant-time `Authorization: Bearer <token>` protection on `/metrics` (`server.metrics_token`) and explicit container proxy opt-in (`server.trust_forwarded_headers`).
  - Ready-to-deploy [`Dockerfile`](Dockerfile), hardened [`deploy/blood-lg.service`](deploy/blood-lg.service) (`systemd`), [`deploy/Caddyfile`](deploy/Caddyfile), and GitHub Actions CI ([`.github/workflows/ci.yml`](.github/workflows/ci.yml)).

## Quick Start (Demo Mode)

Run immediately with zero routers or external services:

```bash
blood build --release blood_lg.main -o target/blood-lg
./target/blood-lg serve --demo --bind 127.0.0.1:8080
```

Open `http://127.0.0.1:8080` to explore:
- **Sydney Edge 01** (`BMP v3 + Arista EOS` hybrid global table)
- **Sydney Edge 01 (VRF INET)** (`Arista EOS JSON + VRF INET`)
- **Melbourne Core 01** (`BMP Only` vantage point)
- Built-in `BGP Route` (+ `More-specifics (longer-prefixes)` toggle), `BGP Community`, `BGP AS Path`, `BGP Peers`, live-streaming `Ping` & `Traceroute`, clickable WHOIS/RDAP ASN & prefix inspection, and pre-seeded RPKI Valid (`1.1.1.1`, `8.8.8.8`, `2606:4700:4700::1111`), RPKI Invalid hijack (`198.51.100.0/24`), and ASPA customer/valley-leak routes (`203.0.113.0/24`).

## Embedded Web UI Screenshots

The zero-build Web UI is embedded directly inside the single `blood-lg` binary — zero Node/npm build step and zero external CDN assets.

### Multi-Vantage BGP Route Table, RPKI ROV/ASPA & Community Labels
![Multi-Vantage BGP Route Table](docs/screenshots/bgp-route-graph.png)

### Live SSE Traceroute with MPLS Label Stacks & ASN Enrichment
![Live SSE Traceroute](docs/screenshots/traceroute-live.png)

### BGP Peer Summary (`bgp_peers`)
![BGP Peer Summary](docs/screenshots/bgp-peers-whois.png)

## Production Deployment

1. Copy [`examples/blood-lg.toml`](examples/blood-lg.toml) to `/etc/blood-lg/blood-lg.toml` and configure your vantage points, VRFs, BMP/BGP/RPKI feeds, and `trusted_proxies`.
2. Validate the configuration:
   ```bash
   blood-lg check --config /etc/blood-lg/blood-lg.toml
   ```
3. Verify live connectivity to a router:
   ```bash
   blood-lg test --config /etc/blood-lg/blood-lg.toml syd-edge01-inet --target 1.1.1.1
   ```
4. Deploy with `systemd` ([`deploy/blood-lg.service`](deploy/blood-lg.service)) behind Caddy ([`deploy/Caddyfile`](deploy/Caddyfile)), or via Docker ([`Dockerfile`](Dockerfile)):
   ```bash
   blood-lg serve --config /etc/blood-lg/blood-lg.toml
   ```
5. Reload configuration live without dropping BMP/BGP or RPKI state:
   ```bash
   systemctl reload blood-lg   # sends SIGHUP
   ```

> **Reverse-proxy note:** Bind `[server].bind` to loopback (`127.0.0.1:8080` or `[::1]:8080`) behind a local reverse proxy that sets `X-Forwarded-For`. Forwarding headers are ignored on non-loopback binds by default so direct clients cannot spoof rate-limit buckets; containerized deployments behind a trusted ingress can opt in explicitly with `trust_forwarded_headers = true` and `trusted_proxies = ["<ingress-cidr>"]`.

## Workspace Layout

| Package | Namespace | Responsibility |
| --- | --- | --- |
| `pkg/core` | `lg.core` | Domain types, sanitized errors, TOML config + `${ENV}` expansion, strict validation, multi-vendor VRF command planner |
| `pkg/parse` | `lg.parse` | Arista EOS, Juniper Junos, FRR, BIRD 2, Cisco IOS-XR & NX-OS BGP/peer parsers, community filter/labeler, ping/traceroute & AS-path DAG |
| `pkg/exec` | `lg.exec` | Persistent `SshSessionPool`, stateless Arista eAPI JSON-RPC client, BMP v3 + BGP-4 speaker RIB, incremental RPKI-RTR (ROV+ASPA), concurrency limiter |
| `pkg/store` | `lg.store` | SQLite WAL query cache, share snapshots with BLAKE3-hashed delete tokens, JSON response/SSE encoders, anonymized audit log |
| `pkg/enrich` | `lg.enrich` | Public-unicast `dns_server`-aware A/AAAA & PTR lookups, Team Cymru DNS `TXT` ASN/Org enrichment, RFC 3912 WHOIS & RFC 9083 RDAP client |
| `pkg/web` | `lg.web` | `http.WorkerPool` REST API, SSE `/api/v1/query/stream`, Slack/Teams/Generic query webhooks, IPv6 `/64` rate limiter, Bearer-protected `/metrics`, hot-reloadable `Runtime`, embedded SPA |
| `cmd/blood-lg` | `blood_lg` | `serve` (live / `--demo`), `check`, and `test` CLI daemon with `SIGHUP` hot-reload and graceful `SIGINT`/`SIGTERM` drain |

## Development

```bash
blood pkg lock
blood check
blood lint
blood test
blood build --release blood_lg.main -o target/blood-lg
```
