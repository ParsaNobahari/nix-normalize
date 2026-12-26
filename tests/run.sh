#!/usr/bin/env bash
set -euo pipefail

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"

expect_status() {
  local expected=$1 actual=0
  shift
  "$@" || actual=$?
  if [[ $actual != "$expected" ]]; then
    echo "Expected exit $expected, got $actual: $*" >&2
    exit 1
  fi
}

cat > input <<'EOF'
{ lib, config, ... }: {
  networking = {
    # Keep the host name.
    hostName = config.hostSpec.hostName;
    firewall = { enable = true; };
  };
}
EOF
cat > expected <<'EOF'
{
  config,
  lib,
  ...
}:

{
  # Keep the host name.
  networking.hostName = config.hostSpec.hostName;
  networking.firewall.enable = true;
}
EOF

nix-normalize - < input | diff -u expected -
expect_status 1 nix-normalize --check - < input
nix-normalize --check - < expected
nix-normalize - < expected | diff -u expected -

cat > boundaries.nix <<'EOF'
{ name, option ? false, ... }: {
  dynamic = { ${name} = { a = 1; b = 2; }; };
  scoped = rec { a = 1; b = a; };
  nested = { inherit option; };
  empty = {};
  quoted = { "a.b" = 1; };
  order = [ 3 1 2 ];
}
EOF
nix-normalize boundaries.nix
grep -Fq 'dynamic.${name} = {' boundaries.nix
grep -Fq 'scoped = rec {' boundaries.nix
grep -Fq 'inherit option;' boundaries.nix
grep -Fq 'empty = { };' boundaries.nix
grep -Fq 'quoted."a.b" = 1;' boundaries.nix
nix-normalize --check boundaries.nix

git init -q
cp input 'tracked file.nix'
chmod +x 'tracked file.nix'
git add 'tracked file.nix'
mkdir modules
cp input modules/new.nix
cp input ignored.nix
echo ignored.nix > .gitignore
ln -s ignored.nix link.nix
expect_status 1 nix-normalize --check > report
grep -Fxq 'tracked file.nix' report
grep -Fxq 'modules/new.nix' report
cmp input 'tracked file.nix'
nix-normalize
cmp expected 'tracked file.nix'
test -x 'tracked file.nix'
cmp expected modules/new.nix
cmp input ignored.nix
test -L link.nix
nix-normalize --check

echo '{ broken = ; }' > invalid.nix
cp invalid.nix original
expect_status 2 nix-normalize invalid.nix 2> error
test -s error
cmp original invalid.nix
expect_status 2 nix-normalize missing.nix 2> error
