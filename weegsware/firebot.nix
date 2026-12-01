{ pkgs, ... }:
let
  sources = import ../_sources/generated.nix {
    inherit (pkgs)
      fetchgit
      fetchurl
      fetchFromGitHub
      dockerTools
      ;
  };

  desktopItem = pkgs.makeDesktopItem {
    name = "firebot";
    desktopName = "Firebot";
    comment = "Twitch chat bot, alerts and overlays";
    exec = "firebot %U";
    icon = "firebot";
    categories = [
      "Network"
      "Chat"
    ];
  };

  firebot = pkgs.stdenv.mkDerivation {
    pname = "firebot";
    version = pkgs.lib.removePrefix "v" sources.firebot.version;

    inherit (sources.firebot) src;

    # the release tarball has no top-level directory
    unpackPhase = ''
      mkdir source
      tar -xzf $src -C source
    '';
    sourceRoot = "source";

    nativeBuildInputs = with pkgs; [
      makeWrapper
      autoPatchelfHook
    ];

    buildInputs = with pkgs; [
      stdenv.cc.cc.lib
      gtk3
      nss
      nspr
      alsa-lib
      cups
      libdrm
      mesa
      expat
      libxkbcommon
      pango
      cairo
      at-spi2-atk
      at-spi2-core
      dbus
      libGL
      libgbm
      libx11
      libxcomposite
      libxdamage
      libxext
      libxfixes
      libxrandr
      libxcb
    ];

    # electron dlopens these by name at runtime, so autoPatchelf has to add them to the rpath itself
    runtimeDependencies = with pkgs; [
      (lib.getLib systemd)
      libGL
      libnotify
    ];

    installPhase = ''
      mkdir -p $out/opt/firebot $out/bin
      cp -r . $out/opt/firebot/

      # libnut.node is packed inside app.asar, out of autoPatchelf's reach, and dlopens these at startup
      makeWrapper "$out/opt/firebot/Firebot v5" $out/bin/firebot \
        --prefix LD_LIBRARY_PATH : ${
          pkgs.lib.makeLibraryPath [
            pkgs.libx11
            pkgs.libxtst
            pkgs.stdenv.cc.cc.lib
          ]
        }

      mkdir -p $out/share/applications
      cp ${desktopItem}/share/applications/* $out/share/applications/
      for size in 16 24 32 48 64 96 128 256 512; do
        mkdir -p $out/share/icons/hicolor/''${size}x''${size}/apps
        cp resources/linux/firebotsetup-icon/''${size}x''${size}.png \
           $out/share/icons/hicolor/''${size}x''${size}/apps/firebot.png
      done
    '';

    meta = {
      description = "Twitch chat bot with alerts and an OBS browser-source overlay";
      homepage = "https://firebot.app";
      license = pkgs.lib.licenses.gpl3Only;
      mainProgram = "firebot";
      platforms = [ "x86_64-linux" ];
    };
  };
in
{
  inherit firebot;
}
