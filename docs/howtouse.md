# Panduan Pemakaian `clash-onering` (OneRing v2)

Kit ini berfokus pada **pembuatan core Mihomo (`v1.19.29-onering`)** dengan dukungan **OneRing v2** (`desync`, `front`, `split`, `real`), `interface-name` pada `proxy-groups`, dan proteksi anti-leak.

---

## 1. Build Core Sendiri

### Prasyarat
- **Go 1.26+** (`go version`)
- **Git**
- **Linux / macOS / Git Bash (Windows)**

### Langkah Build

```bash
# 1. Unduh Mihomo v1.19.29 dan terapkan patch OneRing v2
bash apply.sh v1.19.29

# 2. Build binary sesuai target (sudah memakai -tags with_gvisor)
bash build.sh linux-arm64     # OpenWrt / STB ARM64
bash build.sh linux-amd64     # Linux x64
bash build.sh windows-amd64   # Windows x64

# Atau satu perintah sekaligus:
bash build.sh --ver v1.19.29 linux-arm64

# 3. Verifikasi patch & unit test Go
bash verify.sh
```

Output binary ada di `dist/` (mis. `dist/mihomo.linux.arm64.onering`).

---

## 2. Deploy Core ke OpenClash (OpenWrt / STB)

1. Upload binary `mihomo.linux.arm64.onering`:

```bash
scp dist/mihomo.linux.arm64.onering root@192.168.11.1:/etc/openclash/core/clash_meta.new
```

2. Ganti core di STB (simpan backup core lama) dan verifikasi:

```sh
cp /etc/openclash/core/clash_meta /etc/openclash/core/clash_meta.bak
rm -f /etc/openclash/core/clash_meta
mv /etc/openclash/core/clash_meta.new /etc/openclash/core/clash_meta
chmod 755 /etc/openclash/core/clash_meta
/etc/openclash/core/clash_meta -v
```

3. **Wajib untuk OpenClash lama (`0.46.050-beta`) yang memakai `external-ui: "/usr/share/openclash/ui"`:**
   Mihomo `v1.19.29` memblokir path UI di luar `/etc/openclash` jika `SAFE_PATHS` belum di-export. Tambahkan di baris awal `/etc/init.d/openclash` dan `/usr/share/openclash/openclash.sh`:

```sh
export SAFE_PATHS="/usr/share/openclash/ui"
```

4. Matikan fitur **Auto-Update Core** di pengaturan OpenClash agar binary hasil build tidak tertimpa core standar.

---

## 3. Format Konfigurasi OneRing v2 di YAML

### Mode `desync` *(disarankan untuk bug Cloudflare / Zoom)*
- **`server`:** domain/IP bug (mis. `support.zoom.us`)
- **`servername` (atau `sni`):** `onering:DOMAIN_ASLI:BUG_DOMAIN:desync`
- **`skip-cert-verify`:** `false` (sertifikat diverifikasi strict ke domain asli)
- **`client-fingerprint`:** `chrome`
- **`ws-opts.headers.Host`:** domain asli Anda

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

> Di Linux/OpenWrt, mode `desync` membutuhkan `CAP_NET_ADMIN` dan `CAP_NET_RAW`. OpenClash menjalankannya otomatis melalui `capsh --user=nobody --addamb=...`, dan paket Fake-SNI mewarisi `SO_MARK` (`routing-mark`) serta `SO_BINDTODEVICE` (`interface-name`) dari koneksi Mihomo.

### Mode Lain (`front`, `split`, `real`)
- `:front` -> SNI kawat = `BUG`, cert diverifikasi strict ke `REAL` (`NameCertVerify`). Cocok hanya untuk VPS langsung tanpa blokir cross-account fronting.
- `:split` -> pecah record ClientHello `REAL` tanpa raw socket (Windows / non-root).
- `:real` -> perilaku OneRing v1 (`SNI = REAL` utuh).

---

## 4. Setting 0-Leak di OpenClash / Mihomo

1. **Pin IP Bug di `hosts:`** agar Mihomo tidak mengirim query DNS polos untuk `support.zoom.us` ke modem:

```yaml
hosts:
  "support.zoom.us":
    - 170.114.45.6
    - 170.114.46.6
  "cloudflare-dns.com":
    - 1.1.1.1
    - 1.0.0.1
  "dns.google":
    - 8.8.8.8
    - 8.8.4.4
```

2. **Paksa DNS Browsing Masuk Tunnel (`DoH #NamaGrup`):**

```yaml
dns:
  enable: true
  listen: 0.0.0.0:7874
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

3. **Blokir QUIC UDP:443 & Matikan IPv6:**
   - Set `ipv6: false` di YAML + `ipv6_enable='0'`, `ipv6_dns='0'`, `disable_udp_quic='1'`, `dnsmasq_noresolv='1'`, `enable_redirect_dns='1'` di OpenClash.
   - Tambah di awal `rules:`:
     ```yaml
     - AND,((NETWORK,udp),(DST-PORT,443)),REJECT
     ```
4. **Kill-Switch OpenWrt (`openclash_custom_firewall_rules.sh`):**
   Cegah trafik bocor langsung ke WAN jika `utun` turun dan blokir IPv6 non-lokal di `fw4`:

```sh
ip route replace blackhole default metric 999 table 354 2>/dev/null || true
nft insert rule inet fw4 forward iifname "br-lan" oifname != { "utun", "br-lan", "tailscale0" } ip daddr != @localnetwork drop 2>/dev/null || true
nft insert rule inet fw4 forward iifname "br-lan" meta nfproto ipv6 ip6 daddr != { ::1/128, fc00::/7, fe80::/10, ff00::/8 } drop 2>/dev/null || true
nft insert rule inet fw4 output meta skuid != 65534 meta nfproto ipv6 ip6 daddr != { ::1/128, fc00::/7, fe80::/10, ff00::/8 } drop 2>/dev/null || true
```

---

## 5. Verifikasi Uji Live

```sh
# 1. Cek versi core & validasi config
SAFE_PATHS=/usr/share/openclash/ui /etc/openclash/core/clash_meta -v
SAFE_PATHS=/usr/share/openclash/ui /etc/openclash/core/clash_meta -t -d /etc/openclash -f /etc/openclash/config/Jhopan_Store.yaml

# 2. Cek exit IP via TUN & proxy lokal
curl -4 -s https://api.ipify.org
curl -4 -s -x socks5h://USER:PASS@127.0.0.1:7891 https://api.ipify.org

# 3. Pastikan Fake-SNI desync aktif (saat log-level: debug sementara)
grep -i "OneRing desync" /tmp/openclash.log | tail -n 5
```
