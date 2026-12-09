{
  lib,
  config,
  ...
}: {
  options.mySystem.vesktop.enable = lib.mkEnableOption "vesktop";
  config = lib.mkIf config.mySystem.vesktop.enable {
    # electron links the daemonless speechd-minimal, so the speech flag makes libspeechd autospawn a missing binary and crash a child on every launch
    environment.sessionVariables.NIXOS_SPEECH = "False";
  };
}
