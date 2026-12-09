{
  lib,
  osConfig,
  pkgs,
  ...
}: let
  gpartedWithTools = pkgs.gparted.override {withAllTools = true;};
  # the FITS (cfitsio) loader carries unfixed CVEs and goes unused here
  ueberzugppNoFits = pkgs.ueberzugpp.override {
    vips = pkgs.vips.overrideAttrs (old: {
      mesonFlags = old.mesonFlags ++ ["-Dcfitsio=disabled"];
    });
  };
  # basic is the one password store needing no keyring; its key is public and tuta saves every login, so its folder is not persisted
  tutaNoKeyring = pkgs.symlinkJoin {
    inherit (pkgs.tutanota-desktop) name;
    paths = [pkgs.tutanota-desktop];
    nativeBuildInputs = [pkgs.makeWrapper];
    postBuild = "wrapProgram $out/bin/tutanota-desktop --add-flags --password-store=basic";
  };
  tutaUnpacked = pkgs.appimageTools.extract {inherit (pkgs.tutanota-desktop) pname version src;};
  # env set inside the sudo shell -- PAM clobbers XDG_DATA_DIRS back to root's profile otherwise, hiding the user's theme
  gpartedSafe = pkgs.writeShellScriptBin "gparted-safe" ''
    trap 'systemctl --user start udiskie' EXIT
    systemctl --user stop udiskie
    sudo sh -c "export GDK_BACKEND=wayland WAYLAND_DISPLAY='$WAYLAND_DISPLAY' XDG_RUNTIME_DIR='$XDG_RUNTIME_DIR' GTK_THEME=adw-gtk3-dark XDG_CONFIG_HOME='$HOME/.config' XDG_DATA_DIRS='$XDG_DATA_DIRS'; exec ${gpartedWithTools}/bin/gparted"
  '';
in {
  config = lib.mkIf osConfig.mySystem.desktop.enable {
    packages = with pkgs; [
      adwaita-icon-theme
      cachix
      tutaNoKeyring
      zathura
      file-roller
      gpartedWithTools
      gpartedSafe
      libGL
      libnotify
      libportal
      libx11
      libxcursor
      libxi
      libxinerama
      libxrandr
      libxxf86vm
      lm_sensors
      mesa
      qview
      tremc
      ueberzugppNoFits
      unzipNLS
      xdg-dbus-proxy
      ffmpeg
    ];

    # an app listed here never writes its own launcher, which would shadow the system one and pin a path gc removes
    xdg.config.files."tuta_integration/no_integration" = {
      text = "${tutaUnpacked}/tutanota-desktop\n";
      # tuta ignores a list it cannot write, so a store link will not do
      type = "copy";
      permissions = "0644";
    };

    persist."/persist".directories = [
      ".config/qView"
      ".config/zathura"
      ".config/cachix"
      ".local/share/zathura"
      ".local/share/bluetui"
    ];
  };
}
