{
  description = "Normalize Nix module headers and flatten attribute paths";

  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-26.11";

  outputs =
    { nixpkgs, self }:
    let
      eachSystem = nixpkgs.lib.genAttrs [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
    in
    {
      packages = eachSystem (
        system:
        let
          nix-normalize = nixpkgs.legacyPackages.${system}.callPackage ./package.nix { };
        in
        {
          inherit nix-normalize;
          default = nix-normalize;
        }
      );

      formatter = eachSystem (system: self.packages.${system}.default);

      checks = eachSystem (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          cli =
            pkgs.runCommand "nix-normalize-tests"
              {
                nativeBuildInputs = [
                  pkgs.gitMinimal
                  self.packages.${system}.default
                ];
              }
              ''
                bash ${./tests/run.sh}
                touch "$out"
              '';
        }
      );
    };
}
