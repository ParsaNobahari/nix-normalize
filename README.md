# nix-normalize

Make Nix options easy to find. `nix-normalize` turns nested assignments into
searchable dotted paths and gives simple module headers a consistent layout.
It uses [nixfmt](https://github.com/NixOS/nixfmt) for the rest of the formatting.

**Before**

```nix
{ lib, config, ... }: {
  networking = {
    hostName = config.hostSpec.hostName;
    firewall = { enable = true; };
  };
}
```

**After**

```nix
{
  config,
  lib,
  ...
}:

{
  networking.hostName = config.hostSpec.hostName;
  networking.firewall.enable = true;
}
```

Now `git grep -F networking.firewall.enable` finds the assignment directly.

## Try it

With [Nix](https://nixos.org/download/) and flakes enabled, try it without cloning:

```sh
echo '{ a = { b = 1; c = 2; }; }' | nix run github:ParsaNobahari/nix-normalize -- -
nix run github:ParsaNobahari/nix-normalize -- --help
```

To try it on another project, keep the target project as the working
directory. The flake path selects the tool; the working directory selects
the files.

```sh
tool=github:ParsaNobahari/nix-normalize
cd /path/to/your/nix-config
nix run "$tool" -- --check       # preview
nix run "$tool" -- flake.nix     # format one file
nix run "$tool"                  # format the working tree
git diff
```

## Command line

```text
nix-normalize [--check] [FILE ...]
nix-normalize [--check] -
```

| Invocation | Behavior |
| --- | --- |
| `nix-normalize` or `nix-normalize .` | Format tracked and non-ignored untracked `.nix` files under the current Git directory. |
| `nix-normalize a.nix b.nix` | Format specific files in place. No Git repository required. |
| `nix-normalize --check` | Print paths that would change, without writing. |
| `nix-normalize -` | Read stdin and write formatted Nix to stdout. |
| `nix-normalize --check -` | Check stdin using the exit status only. |

Exit codes: **0** success, **1** formatting needed in check mode,
**2** invalid input or a processing error.

Automatic discovery skips symlinks and missing files. Explicit file arguments
bypass Git ignores. The tool writes each changed file by replacing it in the
same directory, preserving permission bits. Each file is independent: an error
stops the batch but does not roll back earlier files.

## Formatting rules

- Flatten plain attribute sets, including sets with multiple assignments.
  Keep the original binding order.
- Sort list entries and names in `inherit (pkgs)` or `inherit (pkgs.*)`
  shortest first. Count characters in each formatted expression, excluding
  surrounding indentation and attached comments. Ties keep their order.
  **List order can affect behavior.** Lists under `command`, `args`, `extraArgs`,
  `commandLineArgs`, `params`, `layout` and `pipeline` keep their order.
  Review other positional lists before applying changes.
- Keep boundaries where flattening could change meaning: recursive sets,
  `inherit`, empty sets, quoted or computed parent keys, and function calls.
  For instance, `users.${name} = { a = 1; b = 2; };` stays grouped so
  `${name}` is not repeated.
- Sort simple top-level function arguments alphabetically, one per line,
  with `...` last. Leave arguments with defaults or comments to nixfmt.
- Keep comments as comments. Commented-out examples are not rewritten as
  active option paths.

### How changes are checked

1. [tree-sitter-nix](https://github.com/nix-community/tree-sitter-nix)
   identifies bindings and their source ranges.
2. `nixfmt --strict --verify` formats the rewritten text. A final pass
   standardizes the top-level header.
3. `nix-instantiate --parse` checks that flattening and formatting preserve
   the original expression. Sorting then intentionally changes entry order.
   If entries moved, the tool checks the final formatting against the sorted
   expression.

This compares syntax without evaluating your configuration. It is not a
proof of runtime equivalence: comments and source positions are not covered
by the comparison. Review the diff and run your project's usual checks.
Files must be parseable as standalone Nix expressions.

## Integrations

### `nix fmt`

Declare the GitHub input in your project's `flake.nix`:

```nix
{
  inputs.nix-normalize.url = "github:ParsaNobahari/nix-normalize";

  outputs = { nix-normalize, ... }: {
    formatter = nix-normalize.formatter;
  };
}
```

Then run `nix fmt`, `nix fmt -- file.nix`, or `nix fmt -- --check`.
For an existing `perSystem` block in flake-parts, set
`formatter = inputs.nix-normalize.packages.${system}.default;` instead.

### Nixvim and Conform

With `inputs` available in your module:

```nix
{ inputs, pkgs, ... }:
let
  tool = inputs.nix-normalize.packages.${pkgs.stdenv.hostPlatform.system}.default;
in
{
  programs.nixvim.plugins.conform-nvim = {
    enable = true;
    settings = {
      formatters_by_ft.nix = [ "nix-normalize" ];
      formatters.nix-normalize = {
        command = "${tool}/bin/nix-normalize";
        args = [ "-" ];
      };
      format_on_save.timeout_ms = 2000;
    };
  };
}
```

For other editors, configure `nix-normalize -` as a stdin formatter for Nix.
Use one formatter on save so another tool does not undo the header layout.

## Development

The flake uses its own package as its formatter. Run `just` to list recipes,
`just verify` to check the local CLI and formatting, and `just remote` to
try the published version. `just fmt` formats this checkout in place.
Maintainers can run `just release v0.1.0` after pushing the release commit.
GitHub requires **Contents: Read and write** on this repository for releases.

The flake exposes `packages.default`, `packages.nix-normalize`, `formatter`
and `checks.cli` for `x86_64-linux`, `aarch64-linux` and `aarch64-darwin`.
The package can also be built with `pkgs.callPackage ./package.nix { }`.

```sh
nix flake check                         # build and run the CLI tests
nix flake check --all-systems --no-build # evaluate every target
nix fmt -- --check                      # check this repository's Nix files
```

See [CONTRIBUTING.md](CONTRIBUTING.md) for the test strategy and how to
report a formatting issue.
