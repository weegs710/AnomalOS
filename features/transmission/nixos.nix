{
  config,
  lib,
  pkgs,
  ...
}: let
  username = config.mySystem.user.name;

  transmissionAdd = pkgs.makeDesktopItem {
    name = "transmission-add";
    desktopName = "Add to Transmission";
    exec = "${lib.getExe' config.services.transmission.package "transmission-remote"} --add %u";
    mimeTypes = [
      "application/x-bittorrent"
      "x-scheme-handler/magnet"
    ];
    noDisplay = true;
  };
in
  lib.mkIf config.services.transmission.enable {
    services.transmission = {
      package = pkgs.transmission_4;
      group = "media";
      openPeerPorts = true;
      settings = {
        download-dir = "/mnt/media/torrents";
        rpc-whitelist = "127.0.0.1";
        rpc-whitelist-enabled = true;
        rpc-host-whitelist-enabled = true;
        rpc-host-whitelist = "localhost,127.0.0.1";
        encryption = 1;
        ratio-limit = 0;
        ratio-limit-enabled = true;
        umask = 2;
        download-queue-size = 9999;
        download-queue-enabled = true;
      };
    };

    preservation.preserveAt."/persist".directories = ["/var/lib/transmission"];

    users.users.${username}.packages = [transmissionAdd];

    preservation.preserveAt."/persist".users.${username}.directories = [
      ".config/transmission"
    ];
  }
