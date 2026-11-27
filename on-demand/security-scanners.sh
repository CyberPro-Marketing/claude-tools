#!/usr/bin/env bash
# Installs the security scanners the security skills call, for one session:
#   gitleaks     secrets in a repository and its history        (MIT)
#   osv-scanner  known-vulnerable and known-malicious packages  (Apache-2.0)
#   guarddog     malware signs in npm packages                  (Apache-2.0)
#   dnstwist     registered lookalikes of a domain              (Apache-2.0)
# On demand, not at session start: 115 s and 238 MB on a fresh container
# (0 s on a repeat run), measured 2026-11-27, and most sessions never run one. The security-scanners skill
# (tools/security-scanners.sh) tells Claude to run this.
#
# Gitleaks and OSV-Scanner are built with Go from the Go module proxy, because
# GitHub release downloads are refused here (see CLAUDE.md). Every version is
# pinned; bump one on purpose, then rerun the tests in CLAUDE.md.
#
# sslyze is left out on purpose: a TLS scanner run inside a cloud session
# reads the session gateway's certificate, not the site's. Use tls-check.
set -euo pipefail

GITLEAKS=v8.30.1
OSV=v2.7.1
GUARDDOG=3.2.0
DNSTWIST=20250130
DNSPYTHON=2.9.2
SCAN_VENV=/opt/security-venv
GUARDDOG_VENV=/opt/guarddog-venv
log() { printf '[security-scanners-setup] %s\n' "$*"; }

built() { # built <binary> <module> <version>: is this exact version installed?
  [ -x "/usr/local/bin/$1" ] && go version -m "/usr/local/bin/$1" 2>/dev/null | grep -qE "mod[[:space:]]+$2[[:space:]]+$3([[:space:]]|\$)"
}
pyver() { # pyver <venv> <package>: the installed version, or nothing
  "$1/bin/python" -c "import importlib.metadata as m; print(m.version('$2'))" 2>/dev/null || true
}
venv() { # venv <dir> <package>...
  local dir=$1; shift
  # Python 3.12 when the container has it: that is what these pins were tested on.
  local py; py=$(command -v python3.12 || command -v python3)
  if command -v uv >/dev/null || [ -x "$HOME/.local/bin/uv" ]; then
    local uv; uv=$(command -v uv || echo "$HOME/.local/bin/uv")
    "$uv" venv -q --clear --python "$py" "$dir"
    "$uv" pip install -q --python "$dir/bin/python" "$@"
  else
    rm -rf "$dir"; "$py" -m venv "$dir"
    "$dir/bin/pip" install -q "$@"
  fi
}

command -v go >/dev/null || { log "Go is missing; cannot build gitleaks or osv-scanner"; exit 1; }

if built gitleaks github.com/zricethezav/gitleaks/v8 "$GITLEAKS"; then
  log "gitleaks already installed ($GITLEAKS)"
else
  # The version flag is what `gitleaks version` prints; without it, it says
  # "version is set by build process".
  GOBIN=/usr/local/bin go install \
    -ldflags "-X github.com/zricethezav/gitleaks/v8/version.Version=${GITLEAKS#v}" \
    "github.com/zricethezav/gitleaks/v8@$GITLEAKS"
  log "installed gitleaks $GITLEAKS"
fi

if built osv-scanner github.com/google/osv-scanner/v2 "$OSV"; then
  log "osv-scanner already installed ($OSV)"
else
  GOBIN=/usr/local/bin go install "github.com/google/osv-scanner/v2/cmd/osv-scanner@$OSV"
  log "installed osv-scanner $OSV"
fi

if [ "$(pyver "$SCAN_VENV" dnstwist)" = "$DNSTWIST" ]; then
  log "dnstwist already installed ($DNSTWIST)"
else
  venv "$SCAN_VENV" "dnstwist[full]==$DNSTWIST" "dnspython==$DNSPYTHON"
  log "installed dnstwist $DNSTWIST"
fi
ln -sf "$SCAN_VENV/bin/dnstwist" /usr/local/bin/dnstwist

if [ "$(pyver "$GUARDDOG_VENV" guarddog)" = "$GUARDDOG" ]; then
  log "guarddog already installed ($GUARDDOG)"
else
  venv "$GUARDDOG_VENV" "guarddog==$GUARDDOG"
  log "installed guarddog $GUARDDOG"
fi
ln -sf "$GUARDDOG_VENV/bin/guarddog" /usr/local/bin/guarddog

log "gitleaks, osv-scanner, guarddog, dnstwist ready"
