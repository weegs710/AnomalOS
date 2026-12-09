{
  config,
  lib,
  pkgs,
  inputs,
  ...
}: let
  username = config.mySystem.user.name;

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
  options.mySystem.xdg.enable = lib.mkEnableOption "xdg";
  config = lib.mkIf config.mySystem.xdg.enable {
    users.users.${username}.packages = [
      pkgs.phinger-cursors
      pkgs.adw-gtk3
      phinger-cursors-dark-hyprcursor
    ];

    environment.sessionVariables = {
      EDITOR = "zeditor --wait";
      TERMINAL = "kitty";
      VISUAL = "zeditor --wait";
      XDG_TERMINAL_EDITOR = "kitty";
      XDG_DATA_DIRS = [
        "$HOME/.local/share"
      ];
      XCURSOR_PATH = ["${pkgs.phinger-cursors}/share/icons"];
    };

    programs.dconf.profiles.user.databases = [
      {
        settings = {
          "org/gnome/desktop/interface" = {
            gtk-theme = "adw-gtk3";
            icon-theme = "Adwaita";
            color-scheme = "prefer-dark";
            cursor-theme = "phinger-cursors-dark";
            cursor-size = lib.gvariant.mkInt32 32;
          };
        };
      }
    ];

    preservation.preserveAt."/persist".users.${username}.directories = [
      ".config/dconf"
      ".config/gtk-3.0"
      ".config/gtk-4.0"
    ];

    hjem.users.${username} = {
      xdg.config.files = {
        "gtk-3.0/settings.ini".source = ./gtk3-settings.ini;
        "gtk-4.0/settings.ini".source = ./gtk4-settings.ini;
        "mimeapps.list".source = ./mimeapps.list;
      };

      xdg.data.files = {
        "icons/default/index.theme".source = ./index.theme;
      };
    };
  };
}
