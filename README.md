<div align="center">

# clash-onering

**Mihomo (Clash Meta `v1.19.29`) + OneRing v2 Core Kit**

*Fokus build core Mihomo dengan OneRing v2 (`desync`, `front`, `split`, `real`), DNS/SNI guard, dan kompatibilitas `interface-name` di `proxy-groups`.*

[![Release](https://img.shields.io/github/v/release/jhopan/clash-onering?style=for-the-badge&logo=github&color=2ea44f)](https://github.com/jhopan/clash-onering/releases)
[![License](https://img.shields.io/badge/license-MIT-blue?style=for-the-badge)](LICENSE)
[![Engine](https://img.shields.io/badge/engine-Mihomo%20v1.19.29-orange?style=for-the-badge&logo=go)](https://github.com/MetaCubeX/mihomo)
[![Platforms](https://img.shields.io/badge/platform-Linux%20%7C%20Windows-lightgrey?style=for-the-badge)](#-download-prebuilt-binary)

```text
onering:REAL_DOMAIN:BUG_DOMAIN[:MODE]
   │                  │          └── desync (default) | front | split | real
   │                  └───────────── bug/CDN target (support.zoom.us, dll)
   └──────────────────────────────── domain asli (WS Host + verifikasi cert TLS)
```

</div>

---

## Status Uji Core (OneRing v2)

- **Teruji live di OpenWrt `23.05.5` (`linux/arm64` + OpenClash):**
  - Core `Mihomo Meta 1.19.29-onering` (`-tags with_gvisor`) berjalan normal di `stb-jhopan` dan `stb-naomi` dengan config eksisting (`interface-name` pada `proxy-groups` dan `tun.stack: gvisor`).
  - **Mode `desync` aktif di OpenClash (`user=nobody`):** log core mengonfirmasi injeksi Fake-SNI (`support.zoom.us`, `TTL=3`) mewarisi `SO_MARK` (`routing-mark: 666`) dan `SO_BINDTODEVICE` modem tanpa `EPERM`, lalu memecah ClientHello asli (`REAL`) agar diterima Cloudflare tanpa `403`.
  - **Panduan pakai lengkap:** **[docs/howtouse.md](docs/howtouse.md)** | **Riwayat perubahan:** **[CHANGELOG.md](CHANGELOG.md)**.

---

## Daftar Isi

- [Cara Kerja OneRing v2](#cara-kerja-onering-v2)
- [Build Core dari Source](#build-core-dari-source)
- [Download Prebuilt Binary](#download-prebuilt-binary)
- [Ringkasan Config Proxy & DNS (0-Leak)](#ringkasan-config-proxy--dns-0-leak)
- [Deploy ke OpenClash](#deploy-ke-openclash)
- [Ekosistem OneRing](#ekosistem-onering)

---

## Cara Kerja OneRing v2

Patch ditempatkan di `component/tls/onering*.go`, `transport/vmess/{tls,websocket}.go`, `adapter/outbound/{vless,vmess,trojan,hysteria,hysteria2,tuic}.go`, `adapter/parser.go`, `component/dialer/`, dan `adapter/outboundgroup/`:

| Mode | Format `servername` / `sni` | SNI Kawat (ClientHello) | Verifikasi Cert TLS | WS / gRPC / XHTTP `Host` | Cocok untuk |
|---|---|---|---|---|---|
| `desync` *(default)* | `onering:REAL:BUG` atau `:desync` | Fake **`BUG`** (`TTL=3`, `TCP_REPAIR` + `SOCK_RAW`) + split **`REAL`** | Strict ke `REAL` | **`REAL`** | **Cloudflare / CDN** (`server: support.zoom.us`), fallback otomatis ke `split` di non-root/Windows |
| `front` | `onering:REAL:BUG:front` | **`BUG`** | **Strict via `NameCertVerify = REAL`** | **`REAL`** | VPS langsung / origin yang mengizinkan fronting |
| `split` | `onering:REAL:BUG:split` | **`REAL`** (record ClientHello dipecah 2 + jeda 1 ms) | Strict ke `REAL` | **`REAL`** | Windows / non-root tanpa `CAP_NET_RAW` |
| `real` | `onering:REAL:BUG:real` | `REAL` | Strict ke `REAL` | `REAL` | Kompatibilitas v1 |

### Tambahan di Core `v1.19.29-onering`

- **Restorasi `interface-name` di `proxy-groups`:** Mihomo `v1.19.29` resmi menghapus `interface-name` di `proxy-groups`. Kit ini memulihkannya lewat context dialer (`select`, `fallback`, `url-test`, `load-balance`, dan `URLTest`) agar config multi-modem (`W1_VPN1`, `W2_VPN2`, `W3_VPN2`, `W*_DIRECT`) tetap berjalan langsung.
- **Alias `sni:` di `vless` / `vmess`:** key `sni:` otomatis dipetakan ke `servername` bila `servername:` tidak diisi.
- **DNS & Header Guard:** `dialer.parseAddr` menolak host mentah `onering:...`, dan `EffectiveHostName()` memastikan header HTTP `Host` / gRPC `:authority` / XHTTP `Host` selalu memakai `REAL`.

---

## Build Core dari Source

Repo ini berfokus pada pembuatan dan pemeliharaan binary core **Mihomo + OneRing v2**.

### Syarat

| Syarat | Info |
|---|---|
| Go `1.26+` | `go version` |
| Git | clone `MetaCubeX/mihomo` (`v1.19.29`) |
| Shell | Linux / macOS / Git Bash atau WSL di Windows |

### Perintah Build

```bash
# 1. Lihat daftar tag Mihomo terbaru
bash apply.sh --list

# 2. Clone + apply patch + build (sudah menyertakan -tags with_gvisor)
bash build.sh --ver v1.19.29 linux-arm64    # OpenWrt / STB ARM64
bash build.sh --ver v1.19.29 linux-amd64    # Linux x64 / VPS
bash build.sh --ver v1.19.29 linux-arm      # OpenWrt ARMv7
bash build.sh --ver v1.19.29 windows-amd64  # Windows x64
bash build.sh --ver v1.19.29 all            # arm64 + amd64 + win64

# 3. Verifikasi patch, unit test Go (component/tls), & binary
bash verify.sh
```

| Target | Platform | Output |
|---|---|---|
| `host` | OS sekarang | `dist/mihomo.<os>.<arch>.onering` |
| `linux-arm64` | Linux ARM64 | `dist/mihomo.linux.arm64.onering` |
| `linux-amd64` | Linux x64 | `dist/mihomo.linux.amd64.onering` |
| `linux-arm` | Linux ARMv7 (`GOARM=7`) | `dist/mihomo.linux.armv7.onering` |
| `windows-amd64` | Windows x64 | `dist/mihomo.windows.amd64.onering.exe` |
| `windows-arm64` | Windows ARM64 | `dist/mihomo.windows.arm64.onering.exe` |

---

## Download Prebuilt Binary

**[Releases](https://github.com/jhopan/clash-onering/releases)**

---

## Ringkasan Config Proxy & DNS (0-Leak)

Contoh proxy VLESS WS TLS dengan OneRing v2 `desync` (sertifikat diverifikasi strict ke `REAL`):

```yaml
proxies:
  - name: Jhopan-Neva-Zoom
    type: vless
    server: support.zoom.us
    port: 443
    uuid: UUID-KAMU
    network: ws
    tls: true
    skip-cert-verify: false
    servername: onering:vpn.domainmu.id:support.zoom.us:desync
    client-fingerprint: chrome
    ws-opts:
      path: /vless
      headers:
        Host: vpn.domainmu.id
    udp: true
```

Agar **0 DNS leak** (tidak ada query DNS polos keluar modem saat koneksi awal maupun browsing):

```yaml
hosts:
  "support.zoom.us":
    - 170.114.45.6
    - 170.114.46.6

dns:
  enable: true
  ipv6: false
  use-hosts: true
  enhanced-mode: redir-host
  default-nameserver:
    - 1.1.1.1
  nameserver:
    - "https://1.1.1.1/dns-query#Internet"
    - "https://dns.google/dns-query#Internet"
  proxy-server-nameserver:
    - 1.1.1.1
```

Detail lengkap (termasuk kill-switch OpenWrt, `SAFE_PATHS`, dan troubleshooting) ada di **[docs/howtouse.md](docs/howtouse.md)**.

---

## Deploy ke OpenClash

```bash
scp dist/mihomo.linux.arm64.onering root@ROUTER:/etc/openclash/core/clash_meta.new
ssh root@ROUTER '
  cp /etc/openclash/core/clash_meta /etc/openclash/core/clash_meta.bak
  rm -f /etc/openclash/core/clash_meta
  mv /etc/openclash/core/clash_meta.new /etc/openclash/core/clash_meta
  chmod 755 /etc/openclash/core/clash_meta
  /etc/openclash/core/clash_meta -v
'
```

> **Catatan OpenClash lawas (`0.46.050-beta`):** jika config memakai `external-ui: "/usr/share/openclash/ui"`, tambahkan `export SAFE_PATHS="/usr/share/openclash/ui"` di `/etc/init.d/openclash` dan `/usr/share/openclash/openclash.sh` (detail di [docs/howtouse.md](docs/howtouse.md)).

---

## Isi Repo

```text
clash-onering/
├── onering.patch      ← patch OneRing v2 + unit test + interface-name group
├── onering.go         ← helper ParseOneRing() di adapter/outbound
├── apply.sh           ← clone Mihomo & terapkan patch
├── build.sh           ← build core (-tags with_gvisor) multi-platform
├── verify.sh          ← cek patch, test component/tls, & binary
├── docs/howtouse.md   ← panduan pakai lengkap OneRing v2 & 0-leak OpenClash
├── CHANGELOG.md       ← catatan rilis & perubahan
├── LICENSE            ← MIT © JhopanStore
└── README.md
```

---

## Ekosistem OneRing

| Repo | Engine | Config Key |
|---|---|---|
| [xray-onering](https://github.com/jhopan/xray-onering) | Xray-core | `serverName` |
| [singbox-onering](https://github.com/jhopan/singbox-onering) | sing-box | `server_name` |
| **[clash-onering](https://github.com/jhopan/clash-onering)** ← kamu di sini | Mihomo/Clash | `servername` / `sni` |

---

## Credits & Lisensi

- **JhopanStore** — Developer `clash-onering` & OneRing v2 port
- **dharak36/xray-onering** — Inspirasi awal metode OneRing SNI
- **MetaCubeX/mihomo** — Engine upstream (GPL-3.0)

**Kit ini** (patch, script, docs): **MIT License** © JhopanStore
**Binary hasil build**: mengandung Mihomo (GPL-3.0 upstream)
