{
  description = "Record demos of Linux apps on a hidden Wayland desktop";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      forAll =
        f: nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] (s: f nixpkgs.legacyPackages.${s});
    in
    {
      packages = forAll (pkgs: rec {
        demoshot = pkgs.callPackage ./nix/package.nix { };
        default = demoshot;
      });
      # nix run .#demo: makes this README's pictures (into ./docs) with demoshot itself.
      apps = forAll (pkgs: {
        demo = {
          type = "app";
          program = "${pkgs.writeShellScript "demoshot-demo" ''
            exec ${
              nixpkgs.lib.getExe (
                pkgs.callPackage ./nix/package.nix {
                  extraPackages = [
                    pkgs.foot
                    pkgs.imv
                  ];
                  fontPackages = [ pkgs.jetbrains-mono ];
                }
              )
            } --out docs demo/demo.sh "$@"
          ''}";
        };
      });
      overlays.default = final: _: { demoshot = final.callPackage ./nix/package.nix { }; };
      formatter = forAll (pkgs: pkgs.nixfmt);
    };
}
