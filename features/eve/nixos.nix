{
  lib,
  config,
  ...
}: {
  options.mySystem.eve.enable = lib.mkEnableOption "eve";
  config = lib.mkIf config.mySystem.eve.enable {
    mySystem.nushell.extraConfig = ''

      use eve.nu *
    '';
  };
}
