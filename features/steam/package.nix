{pkgs, ...}:
pkgs.steam.override {
  extraPkgs = pkgs: [
    # Gaming tools (for portability)
    pkgs.mangohud
    pkgs.gamescope
    pkgs.gamemode

    # Gamescope dependencies
    pkgs.libxcursor
    pkgs.libxi
    pkgs.libxinerama
    pkgs.libxscrnsaver
    pkgs.libpng
    pkgs.libpulseaudio
    pkgs.libvorbis
    pkgs.stdenv.cc.cc.lib
    pkgs.libkrb5
    pkgs.keyutils
  ];
}
