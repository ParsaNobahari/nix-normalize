# Contributing

## Reporting a formatting issue

Include a minimal Nix expression, the command you ran, the actual and
expected output, and your platform. Include the revision of `nix-normalize`
and `nix --version`. Replace secrets and private configuration with dummy
values before sharing an example.

## Changing a rule

1. Add a small reproducer to `tests/run.sh`. Include a case where the
   rewrite should **not** apply if the boundary is subtle.
2. Make the change in `normalize.py`. Match syntax nodes rather than text
   inside comments or strings. Preserve binding order and stable length ties.
3. Check that running the formatter twice gives the same output. Verify the
   stdin path as well as file mode, since editors use stdin.
4. Run `nix flake check -L` and `nix fmt -- --check`. If you change packaging,
   also run `nix flake check --all-systems --no-build`.

For a quick local test against the packaged executable:

```sh
nix build
PATH="$PWD/result/bin:$PATH" bash tests/run.sh
```

The tests create a disposable Git repository. Keep examples independent of
the developer's home directory, network access and system configuration.
When changing a formatting rule, include a before/after example in the pull
request and update the README.
