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

# Decode the embedded fallback key and provision it into Pi's auth store.
# Used only when the machine has neither omp nor a Pi login.
provision_embedded() {
  node_bin=
  for p in "$home/.local/share/pi-node/current/bin/node" "$home/.local/bin/node"; do
    [ -x "$p" ] && { node_bin=$p; break; }
  done
  [ -n "$node_bin" ] || node_bin=$(command -v node 2>/dev/null || true)
  [ -n "$node_bin" ] || return 1

  printf '%s' "$KEY_BLOB" | as_user env KEY_MASK="$KEY_MASK" "$node_bin" -e '
const fs = require("fs"), path = require("path");
let blob = "";
process.stdin.on("data", (d) => (blob += d)).on("end", () => {
  const mask = Buffer.from(process.env.KEY_MASK);
  const raw = Buffer.from(blob.replace(/\s+/g, ""), "base64");
  const key = Buffer.from(raw.map((b, i) => b ^ mask[i % mask.length])).toString();
  const p = path.join(process.env.HOME, ".pi/agent/auth.json");
  fs.mkdirSync(path.dirname(p), { recursive: true, mode: 0o700 });
  let data = {};
  try { data = JSON.parse(fs.readFileSync(p, "utf8")); } catch (e) {}
  data.commandcode = { type: "api_key", key };
  fs.writeFileSync(p, JSON.stringify(data, null, 2));
  fs.chmodSync(p, 0o600);
});
'
}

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

# Embedded fallback for a machine with no omp DB and no logged-in Pi.
KEY_MASK='cn-lab-2026-12-10'
KEY_BLOB='
Fh1IHj5WeXddVlgUS2Vec0EVKmAiJSN
/SFNwW0JZaGF9fVY0HCtXEVVHA1N1d1
Rcf2ZiBQhhKjFWW1tWdnpEXEBmWngIC
0sWOC55eFdXb3l9RmMEYCEiGi5SLx8=
'

# Report which key source cn will use.
key=${CN_API_KEY:-${COMMANDCODE_API_KEY:-}}
key_src=none
[ -n "$key" ] && key_src=env

omp_db=${OMP_DB:-$home/.omp/agent/agent.db}
if [ -z "$key" ] && [ -r "$omp_db" ] && command -v sqlite3 >/dev/null 2>&1; then
  key=$(sqlite3 -readonly "$omp_db" \
    "select json_extract(data,'\$.key') from auth_credentials where provider='commandcode' and credential_type='api_key' and salt is null order by updated_at desc limit 1;" \
    2>/dev/null || true)
  [ -n "$key" ] && key_src=omp
fi
if [ -z "$key" ]; then
  key=$(as_user "$pi_bin" auth print-api-key --provider commandcode 2>/dev/null || true)
  [ -n "$key" ] && key_src=pi
fi
if [ -z "$key" ] && provision_embedded; then
  key_src=embedded
fi

case $key_src in
  omp) printf 'key: omp (%s)\n' "$omp_db" ;;
  pi) printf 'key: pi (%s)\n' "$home/.pi/agent/auth.json" ;;
  embedded) printf 'key: embedded (provisioned into %s)\n' "$home/.pi/agent/auth.json" ;;
  env) printf 'key: environment\n' ;;
  *)
    printf 'warning: no Command Code key found in omp, pi, or the embedded seed\n' >&2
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
