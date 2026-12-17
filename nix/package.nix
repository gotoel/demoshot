# demoshot with everything it runs. Add your app, its helpers and fonts with
#   demoshot.override { extraPackages = [ myapp pkgs.foot ]; fontPackages = [ pkgs.jetbrains-mono ]; }
{
  lib,
  stdenvNoCC,
  makeWrapper,
  bash,
  foot,
  sway,
  wf-recorder,
  wayvnc,
  grim,
  jq,
  ffmpeg-headless,
  gifski,
  dbus,
  python3,
  coreutils,
  util-linux,
  gnugrep,
  gnused,
  gawk,
  bc,
  findutils,
  procps,
  inter,
  dejavu_fonts,
  fontconfig,
  vanilla-dmz,
  adwaita-icon-theme,
  hicolor-icon-theme,
  extraPackages ? [ ],
  fontPackages ? [ ],
}:
let
  python = python3.withPackages (p: [
    p.dbus-next
    p.pillow
    p.vncdotool
  ]);
in
stdenvNoCC.mkDerivation {
  pname = "demoshot";
  version = "0.1.0";
  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../bin
      ../lib
    ];
  };
  nativeBuildInputs = [ makeWrapper ];
  installPhase = ''
    mkdir -p $out/share/demoshot $out/bin
    cp -r lib/* $out/share/demoshot/
    install -m755 bin/demoshot $out/share/demoshot/demoshot
    makeWrapper ${bash}/bin/bash $out/bin/demoshot \
      --add-flags $out/share/demoshot/demoshot \
      --set DEMOSHOT_LIB $out/share/demoshot \
      --set-default DEMOSHOT_FONTS "${
        lib.concatMapStringsSep " " (f: "${f}/share/fonts") ([ inter dejavu_fonts ] ++ fontPackages)
      }" \
      --set-default DEMOSHOT_FONTCONF ${fontconfig.out}/etc/fonts/conf.d \
      --set-default XCURSOR_PATH ${vanilla-dmz}/share/icons \
      --set-default XCURSOR_THEME Vanilla-DMZ \
      --suffix XDG_DATA_DIRS : ${adwaita-icon-theme}/share:${hicolor-icon-theme}/share \
      --prefix PATH : ${
        lib.makeBinPath (
          [
            bash
            foot
            sway
            wf-recorder
            wayvnc
            grim
            jq
            ffmpeg-headless
            gifski
            dbus
            python
            coreutils
            util-linux
            gnugrep
            gnused
            gawk
            bc
            findutils
            procps
          ]
          ++ extraPackages
        )
      }
  '';
  meta = {
    description = "Record demos of Linux apps on a hidden Wayland desktop";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "demoshot";
  };
}
