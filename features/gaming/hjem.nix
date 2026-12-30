{
  lib,
  osConfig,
  pkgs,
  ...
}: let
  dmemcg-booster = import ./_dmemcg-booster.nix {inherit pkgs lib;};
in {
  config = lib.mkIf osConfig.mySystem.gaming.enable {
    packages = with pkgs; [
      (openraPackages.engines.bleed.overrideAttrs {
        postPatch = "";
      })
      weegsware.steam
    ];

    persist."/persist" = {
      directories = [
        ".config/openra"
        ".local/share/Steam"
        ".local/share/umu"
      ];
      files = [
        ".steam/registry.vdf"
        ".steam/exportedsettings.json"
      ];
    };

    tmpfiles = [
      # an L rule cannot replace a directory, so these links must exist before anything creates .steam/steam
      "d %h/.steam 0755 - - -"
      "L %h/.steam/steam - - - - %h/.local/share/Steam"
      "L %h/.steam/root - - - - %h/.local/share/Steam"
    ];

    systemd.services.dmemcg-booster-user = {
      description = "dmemcg-booster user service";
      # umbriel does activate graphical-session-pre.target; default.target here predates the migration
      wantedBy = ["default.target"];
      serviceConfig.ExecStart = "${dmemcg-booster}/bin/dmemcg-booster";
    };
  };
}
