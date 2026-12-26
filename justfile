default:
    @just --list

build:
    nix build

check:
    nix flake check

check-all:
    nix flake check --all-systems

fmt:
    nix fmt

fmt-check:
    nix fmt -- --check

help:
    nix run . -- --help

verify: check fmt-check help

# Try the published CLI and format a sample from stdin.
remote:
    nix run github:ParsaNobahari/nix-normalize -- --help
    echo '{ lib, config, ... }: { networking = { firewall = { enable = true; }; }; }' | nix run github:ParsaNobahari/nix-normalize -- -

auth:
    gh auth status

[confirm('Publish a GitHub release from the current commit?')]
release version notes='': verify
    gh release create {{quote(version)}} --target "$(git rev-parse HEAD)" --title {{quote('nix-normalize ' + version)}} {{if notes == '' { '--generate-notes' } else { '--notes ' + quote(notes) }}}
