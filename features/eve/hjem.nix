{
  lib,
  osConfig,
  pkgs,
  sources,
  ...
}: let
  # .NET FailFasts at startup when no ICU is present in the FHS rootfs
  evelens = pkgs.appimageTools.wrapType2 {
    inherit (sources.evelens) pname version src;
    extraPkgs = p: [p.icu];
  };
in {
  config = lib.mkIf osConfig.mySystem.eve.enable {
    packages = [
      evelens
      pkgs.pyfa
    ];

    # config.nu resolves the bare filename relative to itself, so this has to land beside it
    xdg.config.files."nushell/eve.nu".source = ./eve.nu;

    # ESI tokens and the cached SDE are runtime-written, so no module can own them declaratively
    persist."/persist".directories = [
      ".config/EveLens"
      ".pyfa"
    ];
  };
}
