{
  lib,
  osConfig,
  pkgs,
  ...
}: let
  transmissionAdd = pkgs.makeDesktopItem {
    name = "transmission-add";
    desktopName = "Add to Transmission";
    exec = "${lib.getExe' osConfig.services.transmission.package "transmission-remote"} --add %u";
    mimeTypes = [
      "application/x-bittorrent"
      "x-scheme-handler/magnet"
    ];
    noDisplay = true;
  };
in
  lib.mkIf osConfig.services.transmission.enable {
    packages = [transmissionAdd];

    persist."/persist".directories = [
      ".config/transmission"
    ];
  }
