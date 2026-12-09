{lib, ...}: {
  options.mySystem.servers.enable = lib.mkEnableOption "servers";
}
