{
  config,
  lib,
  pkgs,
  inputs,
  ...
}: {
  options.mySystem.xdg.enable = lib.mkEnableOption "xdg";
  config = lib.mkIf config.mySystem.xdg.enable {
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
  };
}
