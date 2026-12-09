{
  lib,
  osConfig,
  pkgs,
  ...
}: let
  dmemcg-booster = import ./_dmemcg-booster.nix {inherit pkgs lib;};

  materialTheme = pkgs.fetchFromGitHub {
    owner = "kuska1";
    repo = "Material-Theme";
    rev = "32b6c127aab294c6f7c79ba7d3a12c717cc67227";
    hash = "sha256-3IQAZNsKXMpBu1ecMdJzoU1EvIW19fS1yOR2MbNUlZw=";
  };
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
        ".config/millennium"
        ".config/openra"
        ".local/share/Steam"
        ".local/share/millennium"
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
      # C copies only when the target is missing, so a theme already on disk is never overwritten
      "d %h/.local/share/Steam/millennium 0755 - - -"
      "d %h/.local/share/Steam/millennium/themes 0755 - - -"
      "C %h/.local/share/Steam/millennium/themes/Material-Theme - - - - ${materialTheme}"
    ];

    systemd.services.dmemcg-booster-user = {
      description = "dmemcg-booster user service";
      # umbriel does activate graphical-session-pre.target; default.target here predates the migration
      wantedBy = ["default.target"];
      serviceConfig.ExecStart = "${dmemcg-booster}/bin/dmemcg-booster";
    };
  };
}
