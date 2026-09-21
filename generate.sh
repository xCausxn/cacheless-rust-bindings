#!/usr/bin/env bash
set -euo pipefail

SPACETIME="${SPACETIME:-spacetime}"
HOST=https://bitcraft-early-access.spacetimedb.com

# the live modules are on spacetime 2.x (V10 module defs), a 1.x cli cannot read them
if ! "$SPACETIME" --version | grep -q 'tool version 2\.'; then
  echo "error: $SPACETIME is not a 2.x cli (try: spacetime version use 2.10.1)" >&2
  exit 1
fi

# generate into a scratch dir so a failure leaves the existing bindings untouched
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# spacetime 2.x insists on a module dir existing even when --module-def is given
mkdir "$tmp/spacetimedb"

generate() { # <database> <out name>
  curl -fsS "$HOST/v1/database/$1/schema?version=10" | jq '{"V10": .}' > "$tmp/$2.json"
  (cd "$tmp" && "$SPACETIME" generate --module-def "$2.json" --lang rust --out-dir "$2" -y)
  test -f "$tmp/$2/mod.rs"
}

generate bitcraft-live-global global
generate bitcraft-live-12 region

# strip message for version
# ST_VER='1\.4\.0'
# ST_REV=''
# find src -name "*.rs" -type f -exec \
#   perl -i -0pe "s|\n\n// This was generated using spacetimedb cli version $ST_VER \(commit $ST_REV\)\.||g" {} +

# patch all DbUpdate fields to be pub
perl -i -pe '/pub struct DbUpdate \{/ .. /^\}/ and s/^(\s+)(\w+:[^:])/$1pub $2/' "$tmp/global/mod.rs" "$tmp/region/mod.rs"

for out in global region; do
  rm -rf "src/$out"
  mv "$tmp/$out" "src/$out"
done

perl -i -pe "s/^version = .*$/version = \"$(date -u +%Y.%-m.%-d)\"/" Cargo.toml
