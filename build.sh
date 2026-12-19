#!/usr/bin/env bash
# build.sh — build portable Mihomo/SmartCore OneRing binary
# Developer: Frdmx-Wrt
#
#   bash build.sh --smart linux-arm64
#   bash build.sh --ver Alpha all
#   bash build.sh --ver alpha-smart-g6a80483 linux-arm64
#   bash build.sh --ver v1.19.29 all
#   bash build.sh host
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

SRC="${SRC:-mihomo}"
DIST="${DIST:-dist}"
SMART_REPO="${SMART_REPO:-https://github.com/vernesong/mihomo.git}"
SMART_BRANCH="${SMART_BRANCH:-Alpha}"
LDFLAGS="${LDFLAGS:--s -w}"
MARKER="func ParseOneRing"
MH_VER_LABEL="${MH_VER_LABEL:-unknown-onering}"
XVer=""
SMART_REF=""
SMART_MODE=0
FORCE_APPLY=0
TARGETS=()

usage() {
  cat <<'EOF'
usage:
  bash build.sh [options] [target]

targets:
  host | linux-arm64 | linux-amd64 | linux-arm
  windows-amd64 | windows-arm64 | all
  custom <goos> <goarch> [extra env...]

options:
  --smart, -s     clone/update branch Alpha terbaru dari vernesong/mihomo + apply OneRing
  --ver, -v VER   clone/unduh Mihomo VER ("Alpha", "smart", atau "alpha-smart-g<sha>" untuk SmartCore) + apply OneRing
  --force, -f     re-clone base dari nol
  --help, -h

examples:
  bash build.sh --smart linux-arm64
  bash build.sh --smart --force all
  bash build.sh --ver alpha-smart-g6a80483 linux-arm64
  bash build.sh --ver v1.19.29 linux-arm64
  bash build.sh host
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --smart|-s) SMART_MODE=1; shift ;;
    --ver|-v) shift; XVer="${1:?version required}"; shift ;;
    --force|-f) FORCE_APPLY=1; shift ;;
    --help|-h) usage; exit 0 ;;
    custom) TARGETS=("$@"); break ;;
    -*) echo "[-] unknown option: $1" >&2; usage >&2; exit 2 ;;
    *) TARGETS+=("$1"); shift ;;
  esac
done

[ ${#TARGETS[@]} -eq 0 ] && TARGETS=(host)

case "${XVer,,}" in
  alpha|smart)
    SMART_MODE=1
    XVer=""
    ;;
  alpha-smart-g*)
    SMART_MODE=1
    SMART_REF="${XVer#alpha-smart-g}"
    SMART_REF="${SMART_REF%-onering}"
    XVer=""
    ;;
  alpha-smart-*)
    SMART_MODE=1
    SMART_REF="${XVer#alpha-smart-}"
    SMART_REF="${SMART_REF%-onering}"
    XVer=""
    ;;
esac

prepare_smart() {
  if [ "$FORCE_APPLY" -eq 1 ] && [ -d "$SRC" ]; then
    rm -rf "$SRC"
  fi

  if [ -d "$SRC/.git" ]; then
    git -C "$SRC" remote set-url origin "$SMART_REPO"
    git -C "$SRC" config remote.origin.fetch "+refs/heads/*:refs/remotes/origin/*"
  fi

  if [ -n "$SMART_REF" ]; then
    if [ ! -d "$SRC/.git" ]; then
      echo "[*] cloning $SMART_REPO (full untuk checkout $SMART_REF)..."
      rm -rf "$SRC"
      git clone --branch "$SMART_BRANCH" "$SMART_REPO" "$SRC"
    else
      echo "[*] fetching $SMART_REPO ($SMART_BRANCH) untuk checkout $SMART_REF..."
      if [ -f "$SRC/.git/shallow" ]; then
        git -C "$SRC" fetch --unshallow origin "$SMART_BRANCH"
      else
        git -C "$SRC" fetch origin "$SMART_BRANCH"
      fi
    fi
    git -C "$SRC" checkout --force "$SMART_REF"
    git -C "$SRC" clean -fdx
  else
    if [ ! -d "$SRC/.git" ]; then
      echo "[*] cloning $SMART_REPO ($SMART_BRANCH)..."
      rm -rf "$SRC"
      git clone --branch "$SMART_BRANCH" --depth 1 "$SMART_REPO" "$SRC"
    else
      echo "[*] updating existing $SRC ($SMART_BRANCH)..."
      git -C "$SRC" fetch --depth 1 origin "+refs/heads/${SMART_BRANCH}:refs/remotes/origin/${SMART_BRANCH}"
      git -C "$SRC" checkout -B "$SMART_BRANCH" "origin/${SMART_BRANCH}"
      git -C "$SRC" reset --hard "origin/${SMART_BRANCH}"
      git -C "$SRC" clean -fdx
    fi
  fi

  local short_sha
  short_sha="$(git -C "$SRC" rev-parse --short=7 HEAD)"
  local label="alpha-smart-g${short_sha}"
  echo "$label" > "$SRC/.onering-base"
  echo "[*] SmartCore base: $label — $(git -C "$SRC" log -1 --format='%h (%ci) %s')"

  cp "$ROOT/onering.go" "$SRC/adapter/outbound/onering.go"
  git -C "$SRC" apply --check "$ROOT/onering.patch"
  git -C "$SRC" apply "$ROOT/onering.patch"
}

if [ "$SMART_MODE" -eq 1 ]; then
  prepare_smart
elif [ -n "$XVer" ]; then
  apply_args=("$XVer")
  [ "$FORCE_APPLY" -eq 1 ] && apply_args=(--force "$XVer")
  echo "[*] ensure base $XVer + OneRing"
  bash "$ROOT/apply.sh" "${apply_args[@]}"
  MH_VER_LABEL="${XVer#v}-onering"
fi

if [ ! -d "$SRC" ]; then
  echo "[-] $SRC missing. pakai: bash build.sh --smart all" >&2
  exit 1
fi
if ! grep -q "$MARKER" "$SRC/adapter/outbound/onering.go" 2>/dev/null; then
  echo "[-] OneRing belum di tree. jalankan: bash build.sh --smart atau bash apply.sh" >&2
  exit 1
fi

base_pin=""
[ -f "$SRC/.onering-base" ] && base_pin="$(tr -d '\r\n' < "$SRC/.onering-base")"
[ -n "$base_pin" ] && echo "[*] building base=$base_pin" && MH_VER_LABEL="${base_pin#v}-onering"

mkdir -p "$DIST"

build_one() {
  local goos="$1" goarch="$2" out="$3"
  shift 3 || true
  local extra=("$@")
  echo "[*] $out  ($goos/$goarch ${extra[*]:-})"
  (
    cd "$SRC"
    MOD_PATH="$(awk '/^module /{print $2; exit}' go.mod | tr -d '\r')"
    env CGO_ENABLED=0 GOOS="$goos" GOARCH="$goarch" ${extra[@]+"${extra[@]}"} \
      go build -tags with_gvisor -trimpath \
      -ldflags="$LDFLAGS -X ${MOD_PATH}/constant.Version=${MH_VER_LABEL}" \
      -o "../$DIST/$out" .
  ) && ls -lh "$DIST/$out" || { echo "[-] build failed: $out" >&2; return 1; }
}

do_target() {
  local target="$1"; shift || true
  case "$target" in
    host)
      local goos goarch ext=""
      goos="$(go env GOOS)"; goarch="$(go env GOARCH)"
      [ "$goos" = "windows" ] && ext=".exe"
      build_one "$goos" "$goarch" "mihomo.${goos}.${goarch}.onering${ext}"
      ;;
    linux-arm64) build_one linux arm64 mihomo.linux.arm64.onering ;;
    linux-amd64) build_one linux amd64 mihomo.linux.amd64.onering ;;
    linux-arm)   build_one linux arm mihomo.linux.armv7.onering GOARM=7 ;;
    windows-amd64) build_one windows amd64 mihomo.windows.amd64.onering.exe ;;
    windows-arm64) build_one windows arm64 mihomo.windows.arm64.onering.exe ;;
    all)
      build_one linux arm64 mihomo.linux.arm64.onering
      build_one linux amd64 mihomo.linux.amd64.onering
      build_one windows amd64 mihomo.windows.amd64.onering.exe
      ;;
    custom)
      local goos="${1:?goos}"; shift
      local goarch="${1:?goarch}"; shift
      local ext=""; [ "$goos" = "windows" ] && ext=".exe"
      build_one "$goos" "$goarch" "mihomo.${goos}.${goarch}.onering${ext}" "$@"
      ;;
    *) echo "[-] unknown target: $target" >&2; usage >&2; exit 2 ;;
  esac
}

if [ "${TARGETS[0]}" = "custom" ]; then
  do_target "${TARGETS[@]}"
else
  for t in "${TARGETS[@]}"; do do_target "$t"; done
fi

echo "[+] done → $ROOT/$DIST/"
[ -n "$base_pin" ] && echo "[+] base Mihomo $base_pin + OneRing (Frdmx-Wrt)"
ls -lh "$DIST" | sed -n '1,20p'
