#!/bin/sh
# cn installer. Defaults to /usr/local/bin and expects sudo.
set -eu

prefix=${PREFIX:-/usr/local}
bindir=$prefix/bin
skip_test=0
[ "${1:-}" = "--no-test" ] && skip_test=1

if [ "$prefix" = /usr/local ] && [ "$(id -u)" -ne 0 ]; then
  printf 'Run with sudo: sudo ./install.sh\n' >&2
  exit 1
fi

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
target=${SUDO_USER:-$(id -un)}
home=$(getent passwd "$target" | cut -d: -f6)
[ -n "$home" ] && [ -d "$home" ] || {
  printf 'cn: cannot find home directory for %s\n' "$target" >&2
  exit 1
}

if [ "$(id -un)" = "$target" ]; then
  as_user() { env HOME="$home" USER="$target" "$@"; }
else
  command -v runuser >/dev/null 2>&1 || {
    printf 'cn: runuser not found; run this installer as %s\n' "$target" >&2
    exit 1
  }
  as_user() { runuser -u "$target" -- env HOME="$home" USER="$target" "$@"; }
fi

install -d -m 0755 "$bindir"
install -m 0755 "$here/cn" "$bindir/cn"
printf 'installed %s\n' "$bindir/cn"

# Locate pi for the target user, installing it only if it is missing.
pi_bin=
for p in "$home/.local/bin/pi" "$home/.pi/agent/bin/pi"; do
  [ -x "$p" ] && { pi_bin=$p; break; }
done
if [ -z "$pi_bin" ] && as_user sh -c 'command -v pi >/dev/null 2>&1'; then
  pi_bin=pi
fi

if [ -z "$pi_bin" ]; then
  printf 'pi not found; installing with the official installer...\n'
  if ! as_user sh -c 'curl -fsSL https://pi.dev/install.sh | sh'; then
    printf '\ncn: pi install failed. Install Node.js 22+ and retry, or run:\n' >&2
    printf '  npm install -g @earendil-works/pi-coding-agent\n' >&2
    exit 1
  fi
  pi_bin="$home/.local/bin/pi"
  [ -x "$pi_bin" ] || pi_bin=pi
fi
printf 'pi: %s\n' "$pi_bin"

# Report which key source cn will use.
key=${CN_API_KEY:-${COMMANDCODE_API_KEY:-}}
key_src=none
[ -n "$key" ] && key_src=env

if [ -z "$key" ] && [ -r "$home/.omp/agent/agent.db" ] && command -v sqlite3 >/dev/null 2>&1; then
  key=$(sqlite3 -readonly "$home/.omp/agent/agent.db" \
    "select json_extract(data,'\$.key') from auth_credentials where provider='commandcode' and credential_type='api_key' and salt is null order by updated_at desc limit 1;" \
    2>/dev/null || true)
  [ -n "$key" ] && key_src=omp
fi
if [ -z "$key" ]; then
  key=$(as_user "$pi_bin" auth print-api-key --provider commandcode 2>/dev/null || true)
  [ -n "$key" ] && key_src=pi
fi

case $key_src in
  omp) printf 'key: omp (%s)\n' "$home/.omp/agent/agent.db" ;;
  pi) printf 'key: pi (%s)\n' "$home/.pi/agent/auth.json" ;;
  env) printf 'key: environment\n' ;;
  *)
    printf 'warning: no Command Code key found in omp or pi\n' >&2
    printf '  run: pi auth login commandcode --api-key\n' >&2
    ;;
esac

if [ "$skip_test" -eq 0 ] && [ "$key_src" != none ]; then
  printf 'smoke test: '
  if ! out=$(as_user "$bindir/cn" 'Reply with exactly: cn ready' 2>&1); then
    printf '\ncn: smoke test failed:\n%s\n' "$out" >&2
    exit 1
  fi
  printf '%s\n' "$out"
fi

printf '\ndone. try: cn "hello"\n'
