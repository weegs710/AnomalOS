{
  lib,
  config,
  ...
}: let
  username = config.mySystem.user.name;
in {
  options.mySystem.eve-opsec.enable = lib.mkEnableOption "eve-opsec";
  config = lib.mkIf config.mySystem.eve-opsec.enable {
    # the tool is dropped in by hand and kept private; this only keeps it, its mask and its collection across reboots
    preservation.preserveAt."/persist".users.${username}.directories = [".local/share/eve-opsec"];
  };
}
