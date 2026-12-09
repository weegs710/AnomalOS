{
  lib,
  config,
  ...
}: let
  username = config.mySystem.user.name;
in {
  options.mySystem.vesktop.enable = lib.mkEnableOption "vesktop";
  config = lib.mkIf config.mySystem.vesktop.enable {
    # electron links the daemonless speechd-minimal, so the speech flag makes libspeechd autospawn a missing binary and crash a child on every launch
    environment.sessionVariables.NIXOS_SPEECH = "False";

    # copy-type + writable (vesktop truncate-writes settings via writeFileSync; the store copy is 444 which would EACCES); gui edits get pulled back with `vesk-s`
    hjem.users.${username}.xdg.config.files = {
      "vesktop/settings.json" = {
        source = ./settings.json;
        type = "copy";
        clobber = false;
        permissions = "0644";
      };
      "vesktop/settings/settings.json" = {
        source = ./vencord-settings.json;
        type = "copy";
        clobber = false;
        permissions = "0644";
      };
    };

    # sessionData/ holds the discord login; state.json + themes are runtime-written -- persist so login survives the tmpfs reboot
    preservation.preserveAt."/persist".users.${username}.directories = [
      ".config/vesktop"
    ];
  };
}
