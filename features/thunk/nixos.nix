{lib, ...}: {
  options.mySystem.thunk.enable = lib.mkEnableOption "thunk";
}
