{
  lib,
  osConfig,
  ...
}: {
  config = lib.mkIf osConfig.mySystem.eve-opsec.enable {
    # the tool is dropped in by hand and kept private; this only keeps it, its mask and its collection across reboots
    persist."/persist".directories = [".local/share/eve-opsec"];
  };
}
