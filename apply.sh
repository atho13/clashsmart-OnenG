#!/usr/bin/env bash
# apply.sh — pilih branch Alpha (SmartCore) atau tag Mihomo → clone/update → apply patch OneRing
# Developer: Frdmx-Wrt
#
#   bash apply.sh
#   bash apply.sh Alpha
#   bash apply.sh --force Alpha
#   bash apply.sh v1.19.35
#   bash apply.sh --list
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

REPO_URL="${REPO_URL:-https://github.com/vernesong/mihomo.git}"
OUT_DIR="${OUT_DIR:-mihomo}"
PATCH="${PATCH:-onering.patch}"
ONERING_GO="${ONERING_GO:-onering.go}"
DEFAULT_REF="Alpha"
MARKER="func ParseOneRing"
FORCE=0
MH_VER="${MH_VER:-}"

usage() {
  cat <<'EOF'
usage:
  bash apply.sh [options] [ref]

options:
  --force, -f     re-clone even if tree exists
  --list, -l      list recent branches & tags
  --help, -h

ref:
  Branch "Alpha" (default, SmartCore terbaru) atau tag rilis seperti v1.19.35

env:
  REPO_URL=...  MH_VER=...  OUT_DIR=...  PATCH=...
EOF
}

list_tags() {
  echo "[*] recent refs from $REPO_URL..."
  git ls-remote --heads --tags --refs "$REPO_URL" 2>/dev/null | awk -F/ '{print $NF}' | grep -v '\^{}' | sort -V | tail -20 || true
}

while [ $# -gt 0 ]; do
  case "$1" in
    --force|-f) FORCE=1; shift ;;
    --list|-l) list_tags; exit 0 ;;
    --help|-h) usage; exit 0 ;;
    -*) echo "[-] unknown option: $1" >&2; usage >&2; exit 2 ;;
    *) MH_VER="$1"; shift ;;
  esac
done

MH_VER="${MH_VER:-$DEFAULT_REF}"
case "${MH_VER,,}" in
  alpha|smart) MH_VER="Alpha" ;;
  v*) ;;
  [0-9]*) MH_VER="v$MH_VER" ;;
esac

if [ ! -f "$PATCH" ] || [ ! -f "$ONERING_GO" ]; then
  echo "[-] missing $PATCH or $ONERING_GO" >&2
  exit 1
fi

need_clone=0
need_update=0
if [ "$FORCE" -eq 1 ] || [ ! -d "$OUT_DIR/.git" ]; then
  need_clone=1
else
  pinned=""
  [ -f "$OUT_DIR/.onering-base" ] && pinned="$(tr -d '\r\n' < "$OUT_DIR/.onering-base")"
  if [ "$MH_VER" = "Alpha" ]; then
    case "$pinned" in
      alpha-smart-*) need_update=1 ;;
      *) echo "[*] base pin ${pinned:-unknown} → Alpha (re-clone)"; need_clone=1 ;;
    esac
  elif [ -n "$pinned" ] && [ "$pinned" != "$MH_VER" ]; then
    echo "[*] base pin $pinned → $MH_VER (re-clone)"
    need_clone=1
  fi
fi

if [ "$need_clone" -eq 1 ]; then
  echo "[*] clone $REPO_URL ($MH_VER) → $OUT_DIR"
  rm -rf "$OUT_DIR"
  if ! git clone --depth 1 --branch "$MH_VER" "$REPO_URL" "$OUT_DIR"; then
    echo "[-] clone gagal. cek ref: bash apply.sh --list" >&2
    exit 1
  fi
elif [ "$need_update" -eq 1 ]; then
  echo "[*] update $OUT_DIR ke HEAD terbaru $MH_VER"
  git -C "$OUT_DIR" remote set-url origin "$REPO_URL"
  git -C "$OUT_DIR" fetch --depth 1 origin "+refs/heads/${MH_VER}:refs/remotes/origin/${MH_VER}"
  git -C "$OUT_DIR" checkout -B "$MH_VER" "origin/${MH_VER}"
  git -C "$OUT_DIR" reset --hard "origin/${MH_VER}"
  git -C "$OUT_DIR" clean -fdx
else
  echo "[*] $OUT_DIR ada (ref $MH_VER) — skip clone"
fi

if [ "$MH_VER" = "Alpha" ]; then
  SHORT_SHA="$(git -C "$OUT_DIR" rev-parse --short=7 HEAD)"
  BASE_LABEL="alpha-smart-g${SHORT_SHA}"
else
  BASE_LABEL="$MH_VER"
fi
echo "$BASE_LABEL" > "$OUT_DIR/.onering-base"

TLS_DIR="$OUT_DIR/adapter/outbound"
ONERING_DST="$TLS_DIR/onering.go"

if [ ! -d "$TLS_DIR" ]; then
  echo "[-] missing $TLS_DIR" >&2
  exit 1
fi

if grep -q "$MARKER" "$ONERING_DST" 2>/dev/null; then
  echo "[+] OneRing already applied. skip."
else
  echo "[*] copy onering.go → $ONERING_DST"
  cp "$ROOT/$ONERING_GO" "$ONERING_DST"

  echo "[*] apply $PATCH"
  if ! git -C "$OUT_DIR" apply --whitespace=nowarn "$ROOT/$PATCH"; then
    echo "[-] git apply failed for base $BASE_LABEL" >&2
    echo "    try: git -C $OUT_DIR apply --reject $ROOT/$PATCH" >&2
    rm -f "$ONERING_DST"
    exit 1
  fi
  grep -q "$MARKER" "$ONERING_DST" || { echo "[-] verify failed"; exit 1; }
  echo "[+] OneRing patch applied"
fi

echo "[+] core ready: $ROOT/$OUT_DIR  (base=$BASE_LABEL)"
echo "[+] next: bash build.sh [target]  |  bash build.sh --ver $MH_VER all"
