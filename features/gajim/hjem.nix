{
  lib,
  osConfig,
  pkgs,
  ...
}: let
  gajim = pkgs.gajim.overrideAttrs (old: {
    # gst-plugins-rs provides gtk4paintablesink -- without it the animated image pipeline fails and GIFs open twice
    buildInputs = old.buildInputs ++ [pkgs.gst_all_1.gst-plugins-rs];
  });
in {
  config = lib.mkIf osConfig.mySystem.gajim.enable {
    packages = [
      gajim
    ];

    persist."/persist".directories = [
      ".local/share/gajim"
      ".config/gajim"
    ];
  };
}
