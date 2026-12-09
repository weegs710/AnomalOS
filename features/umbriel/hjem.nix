{
  lib,
  osConfig,
  pkgs,
  ...
}: {
  config = lib.mkIf osConfig.programs.umbriel.enable {
    packages = with pkgs; [
      wl-clipboard
      grim
      satty
    ];
  };
}
