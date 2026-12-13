# Changelog (`clash-onering`)

## 2026-12-13 — OneRing v2 Core Port (`Mihomo v1.19.29`)
- **Porting OneRing v2 ke `mihomo v1.19.29` (`component/tls/onering*.go`, `transport/vmess/{tls,websocket}.go`):**
  - Mendukung format `onering:REAL:BUG[:MODE]` dengan mode **`desync`** (default: injeksi Fake-SNI `BUG` TTL=3 via `TCP_REPAIR` + `SOCK_RAW` mewarisi `SO_MARK` & `SO_BINDTODEVICE`, lalu split ClientHello `REAL`), **`front`** (`NameCertVerify = REAL`), **`split`**, dan **`real`**.
  - Menambahkan guard `EffectiveHostName()` untuk header `Host` HTTP/WS/gRPC/XHTTP dan penolakan host mentah `onering:` di `component/dialer/dialer.go`.
  - Menambahkan unit test `TestParseOneRingSpec` & `TestOneRingSplitRecord` di `component/tls/onering_test.go`.
- **Kompatibilitas Config OpenClash Eksisting:**
  - Memulihkan dukungan `interface-name` pada `proxy-groups` (`select`, `fallback`, `url-test`, `load-balance`, dan `URLTest`) via `dialer.ContextWithInterface`.
  - Menambahkan alias key `sni:` -> `servername:` untuk node `vless` dan `vmess` di `adapter/parser.go`.
- **Build & Verifikasi:**
  - `build.sh`: menambahkan `-tags with_gvisor` agar `tun.stack: gvisor` berjalan.
  - `verify.sh`: memperbarui pemeriksaan hook OneRing v2, `InterfaceFromContext`, serta menjalankan `go test ./component/tls/...`.
  - Teruji live di OpenWrt `23.05.5` (`linux/arm64` OpenClash `stb-naomi` & `stb-jhopan`).
  - Menambahkan dokumentasi penggunaan lengkap di `docs/howtouse.md`.
