#!/bin/sh
# Runs install.sh against a stub release and stub package tools. Run: sh linux/install.test.sh
set -u
dir=$(cd "$(dirname "$0")" && pwd)
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
failures=0

mkdir "$root/bin" "$root/assets"
printf 'package' >"$root/assets/pkg"
sum=$(shasum -a 256 "$root/assets/pkg" 2>/dev/null || sha256sum "$root/assets/pkg")
sum=${sum%% *}

release() { # digest, names...
  digest=$1; shift
  {
    echo '{'; echo '  "name": "Edge 9.9.9",'; echo '  "assets": ['
    for name in "$@"; do
      printf '    {\n      "name": "%s",\n      "uploader": {\n        "login": "x"\n      },\n      "digest": "sha256:%s",\n      "browser_download_url": "file://%s"\n    },\n' "$name" "$digest" "$root/assets/pkg"
    done
    echo '  ]'; echo '}'
  } >"$root/release.json"
}
stub() { printf '#!/bin/sh\n%s\n' "$2" >"$root/bin/$1"; chmod +x "$root/bin/$1"; }
reset() {
  rm -f "$root/bin"/* "$root/installed"
  stub uname 'case $1 in -s) echo Linux ;; -m) echo "${STUB_ARCH:-x86_64}" ;; esac'
  stub id 'echo 0'
  command -v sha256sum >/dev/null || stub sha256sum 'shasum -a 256 "$@"'
}
apt() {
  stub apt-get "echo \"\$*\" >>'$root/installed'"
  stub dpkg-query 'for p; do :; done; case " $STUB_INSTALLED " in *" $p "*) case "$*" in *Status*) printf "install ok installed" ;; *) printf "9.9.9-1" ;; esac ;; *) exit 1 ;; esac'
}
dnf() {
  stub dnf "echo \"\$*\" >>'$root/installed'"
  stub rpm 'for p; do :; done; case " $STUB_INSTALLED " in *" $p "*) printf "9.9.9-1" ;; *) exit 1 ;; esac'
}
# Only the stubs and the basic tools, so the host's own package managers stay out of sight.
tools="$root/tools"; mkdir "$tools"
for tool in sh awk curl mktemp chmod rm cut grep cat shasum sha256sum; do
  path=$(command -v "$tool") && ln -s "$path" "$tools/$tool"
done

check() { # label, expected output, expected install line or "-"
  out=$(PATH="$root/bin:$tools" EDGE_RELEASE_URL="file://$root/release.json" STUB_INSTALLED="${STUB_INSTALLED:-}" STUB_ARCH="${STUB_ARCH:-x86_64}" sh "$dir/install.sh" 2>&1)
  got=$(cat "$root/installed" 2>/dev/null || echo -)
  case "$out" in *"$2"*) ;; *) echo "FAIL $1: output: $out"; failures=$((failures + 1)); return ;; esac
  case "$got" in *"$3"*) echo "ok $1" ;; *) echo "FAIL $1: installed: $got"; failures=$((failures + 1)) ;; esac
}

all="Edge-9.9.9-arm64.dmg edge-local_9.9.9-1_amd64.deb edge-local_9.9.9-1_arm64.deb edge-local-9.9.9-1.x86_64.rpm edge-local-9.9.9-1.aarch64.rpm"

release "$sum" $all
reset; apt; check "apt x64" "is installed" "edge-local_9.9.9-1_amd64.deb"
reset; apt; STUB_ARCH=aarch64; check "apt arm64" "is installed" "edge-local_9.9.9-1_arm64.deb"
reset; dnf; check "dnf arm64" "is installed" "edge-local-9.9.9-1.aarch64.rpm"
STUB_ARCH=x86_64
reset; dnf; check "dnf x64" "is installed" "edge-local-9.9.9-1.x86_64.rpm"
STUB_INSTALLED=edge-local
reset; apt; check "apt up to date" "already the latest" "-"
reset; dnf; check "dnf up to date" "already the latest" "-"
STUB_INSTALLED=magnitude-desktop
reset; apt; check "apt upstream present" "cannot be installed beside it" "-"
reset; dnf; check "dnf upstream present" "cannot be installed beside it" "-"
STUB_INSTALLED=
STUB_ARCH=riscv64; reset; apt; check "unsupported cpu" "not riscv64" "-"; STUB_ARCH=x86_64
reset; check "unsupported distribution" "needs apt" "-"
release 0000 $all
reset; apt; check "bad checksum" "does not match" "-"
release "$sum" Edge-9.9.9-arm64.dmg
reset; apt; check "no package" "no .deb package" "-"

[ "$failures" = 0 ] || { echo "$failures failed"; exit 1; }
