{
  lib,
  osConfig,
  ...
}: {
  config = lib.mkIf osConfig.mySystem.writing-tools.enable {
    xdg.data.files."pandoc/defaults/defaults.yaml".source = ./pandoc-defaults.yaml;
  };
}
