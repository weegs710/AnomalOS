{
  lib,
  osConfig,
  pkgs,
  ...
}: let
  phinger-cursors-dark-hyprcursor = pkgs.stdenvNoCC.mkDerivation {
    pname = "phinger-cursors-dark-hyprcursor";
    version = "2.1";

    src = ./phinger-cursors-dark-hyprcursor;

    dontBuild = true;

    installPhase = ''
      mkdir -p $out/share/icons/phinger-cursors-dark-hyprcursor
      cp -r $src/* $out/share/icons/phinger-cursors-dark-hyprcursor/
    '';

    meta = {
      description = "Phinger cursors dark variant in hyprcursor format";
      homepage = "https://github.com/phisch/phinger-cursors";
      license = lib.licenses.cc-by-sa-40;
      platforms = lib.platforms.linux;
    };
  };
in {
  config = lib.mkIf osConfig.mySystem.xdg.enable {
    packages = [
      pkgs.phinger-cursors
      pkgs.adw-gtk3
      phinger-cursors-dark-hyprcursor
    ];

    persist."/persist".directories = [
      ".config/dconf"
      ".config/gtk-3.0"
      ".config/gtk-4.0"
    ];

    xdg.config.files = {
      "gtk-3.0/settings.ini".source = ./gtk3-settings.ini;
      "gtk-4.0/settings.ini".source = ./gtk4-settings.ini;
      "mimeapps.list".source = ./mimeapps.list;
    };

    xdg.data.files = {
      "icons/default/index.theme".source = ./index.theme;
    };
  };
}
