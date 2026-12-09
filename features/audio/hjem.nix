{
  osConfig,
  pkgs,
  lib,
  ...
}:
lib.mkIf osConfig.services.pipewire.enable {
  packages = with pkgs; [
    pamixer
  ];

  persist."/persist".directories = [
    ".config/pulse"
    ".local/state/wireplumber"
  ];
}
