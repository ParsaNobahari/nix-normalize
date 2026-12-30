{
  gitMinimal,
  nix,
  nixfmt,
  python3,
  tree-sitter-grammars,
  writeShellApplication,
}:

writeShellApplication {
  name = "nix-normalize";
  meta.description = "Format Nix code with consistent module headers and dotted attribute paths";
  meta.mainProgram = "nix-normalize";
  runtimeInputs = [
    nix
    nixfmt
    gitMinimal
  ];
  text = ''
    exec ${python3.withPackages (ps: [ ps.tree-sitter ])}/bin/python3 \
      ${./normalize.py} ${tree-sitter-grammars.tree-sitter-nix}/parser "$@"
  '';
}
