#!/usr/bin/env bash
# verify.sh — cek patch OneRing Mihomo/SmartCore + binary
# Developer: Frdmx-Wrt
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"
fail=0

[ "${1:-}" = "--help" ] || [ "${1:-}" = "-h" ] && { echo "usage: bash verify.sh [binary]"; exit 0; }

echo "=== Mihomo/Clash OneRing verify (Frdmx-Wrt) ==="

[ -f onering.patch ] && echo "OK onering.patch" || { echo "FAIL onering.patch"; fail=1; }
[ -f onering.go ] && grep -q "func ParseOneRing" onering.go && echo "OK onering.go" || { echo "FAIL onering.go"; fail=1; }

base_pin=""
expected_ver=""
if [ -d mihomo ]; then
  grep -q "func ParseOneRing" mihomo/adapter/outbound/onering.go 2>/dev/null && echo "OK tree onering.go" || { echo "FAIL tree onering.go"; fail=1; }
  for f in vless vmess trojan hysteria hysteria2 tuic; do
    grep -qE "EffectiveHostName|ParseOneRing" "mihomo/adapter/outbound/${f}.go" 2>/dev/null \
      && echo "OK $f patched" || { echo "FAIL $f"; fail=1; }
  done
  grep -q "OneRingSpec" mihomo/component/tls/onering.go 2>/dev/null && echo "OK component/tls/onering.go" || { echo "FAIL component/tls/onering.go"; fail=1; }
  grep -q "InterfaceFromContext" mihomo/component/dialer/options.go 2>/dev/null && echo "OK group interface-name restored" || { echo "FAIL group interface-name"; fail=1; }

  if [ -f mihomo/.onering-base ]; then
    base_pin="$(tr -d '\r\n' < mihomo/.onering-base)"
    expected_ver="${base_pin#v}-onering"
    echo "OK base pin $base_pin"
    if [ -d mihomo/.git ]; then
      head_sha="$(git -C mihomo rev-parse --short=7 HEAD)"
      case "$base_pin" in
        alpha-smart-g*)
          pin_sha="${base_pin#alpha-smart-g}"
          if [ "$pin_sha" = "$head_sha" ]; then
            echo "OK HEAD SHA cocok ($head_sha)"
          else
            echo "FAIL HEAD SHA beda: pin=$pin_sha head=$head_sha"
            fail=1
          fi
          ;;
      esac
    fi
  else
    echo "FAIL missing mihomo/.onering-base"
    fail=1
  fi
else
  echo "SKIP no mihomo tree (run apply.sh)"
fi

BIN="${1:-}"
[ -z "$BIN" ] && BIN="$(ls -t dist/mihomo.*.onering* 2>/dev/null | head -1 || true)"
if [ -n "${BIN:-}" ] && [ -f "$BIN" ]; then
  echo "BIN: $BIN ($(wc -c < "$BIN" | tr -d ' ') bytes)"
  if "$BIN" -v >/tmp/mh-ver.txt 2>&1 || "$BIN" version >/tmp/mh-ver.txt 2>&1; then
    head -3 /tmp/mh-ver.txt | sed 's/^/  /'
    if [ -n "$expected_ver" ]; then
      if grep -qF "$expected_ver" /tmp/mh-ver.txt; then
        echo "OK binary version cocok ($expected_ver)"
      else
        echo "FAIL binary version tidak cocok (harap: $expected_ver)"
        fail=1
      fi
    else
      echo "OK version runs"
    fi
  else
    echo "SKIP cannot exec (cross-build?)"
  fi
else
  echo "SKIP no binary"
fi

if command -v go >/dev/null && [ -d mihomo/component/tls ]; then
  (cd mihomo && go test ./component/tls/... ./component/dialer/... ./adapter/outboundgroup/...) || fail=1
fi

[ "$fail" -eq 0 ] && echo ADHOC_VERIFY_PASS || { echo ADHOC_VERIFY_FAIL; exit 1; }
