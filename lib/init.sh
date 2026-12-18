#!/usr/bin/env bash
# demoshot init [FILE]: writes a starter scenes file, then says what to do next.
set -euo pipefail
case ${1:-} in -h | --help) echo "Usage: demoshot init [FILE]   (default: docs/demo/scenes.sh)" && exit ;; esac
f=${1:-docs/demo/scenes.sh}
[[ -e $f ]] && { echo "demoshot init: $f exists; not touching it" >&2; exit 1; }
mkdir -p "$(dirname "$f")"
cp "$DEMOSHOT_LIB/starter.sh" "$f" && chmod 644 "$f"
cat <<MSG
wrote $f
next:  demoshot --check $f        then look at ~/.cache/demoshot/last/intro.sheet.jpg
       demoshot --out docs $f     when it looks right

To record from a Nix flake (\`nix run .#media\`), add this to flake.nix:

  inputs.demoshot = { url = "github:gotoel/demoshot"; inputs.nixpkgs.follows = "nixpkgs"; };

  # in outputs, for each system (pkgs), next to packages:
  apps.\${system}.media = {
    type = "app";
    program = toString (pkgs.writeShellScript "media" ''
      exec \${demoshot.packages.\${system}.default.override {
        extraPackages = [ self.packages.\${system}.default ]; # your app, and tools the scenes run
      }}/bin/demoshot --out docs $f "\$@"
    '');
  };
MSG
