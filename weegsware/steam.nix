{
  pkgs,
  inputs,
  ...
}: let
  # bunDeps is let-bound upstream with no override hook, and its hash doesn't match the tree this bun installs
  millenniumNix =
    builtins.readFile "${inputs.millennium}/millennium.nix"
    |> builtins.replaceStrings ["sha256-o0wv6vG1YZR9TcgytD9CDf8zBei4Ulhl59Mo9C6C+vs="] ["sha256-WdqZqCAXzs7O+SnGD3U9cLnyBSv9psBAamY++/2dIJg="]
    |> builtins.toFile "millennium.nix";

  # the bunDeps hash is keyed to the bun version upstream pins, so bun comes from that tree's package file
  millennium = pkgs.callPackage millenniumNix {
    inherit (inputs.millennium.inputs) millennium-src;
    bun = pkgs.callPackage "${inputs.millennium.inputs.nixpkgs-bun}/pkgs/by-name/bu/bun/package.nix" {};
  };
in {
  steam = pkgs.steam.override {
    extraArgs = "-nobigpicture";

    extraLibraries = pkgs: [
      millennium
      pkgs.pkgsi686Linux.openssl
      pkgs.openssl
    ];

    # Millennium reads these to find its libs from inside the FHS env
    extraEnv = {
      MILLENNIUM_RUNTIME_PATH = "${millennium}/lib/libmillennium_x86.so";
      MILLENNIUM_RUNTIME_PATH_X64 = "${millennium}/lib/libmillennium_x64.so";
    };

    # steam loads these as libXtst.so.6, which is how Millennium gets into the 32-bit, webhelper and 64-bit client processes
    extraProfile = ''
      ln -sf ${millennium}/lib/libmillennium_bootstrap_x86.so "$HOME/.local/share/Steam/ubuntu12_32/libXtst.so.6"
      ln -sf ${millennium}/lib/libmillennium_bootstrap_hhx64.so "$HOME/.local/share/Steam/ubuntu12_64/libXtst.so.6"
      mkdir -p "$HOME/.local/share/Steam/steamrt64"
      ln -sf ${millennium}/lib/libmillennium_bootstrap_x64.so "$HOME/.local/share/Steam/steamrt64/libXtst.so.6"
    '';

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
  };
}
