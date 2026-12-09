{
  lib,
  osConfig,
  ...
}: {
  config = lib.mkIf osConfig.mySystem.vesktop.enable {
    # copy-type + writable (vesktop truncate-writes settings via writeFileSync; the store copy is 444 which would EACCES); gui edits get pulled back with `vesk-s`
    xdg.config.files = {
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
    persist."/persist".directories = [
      ".config/vesktop"
    ];
  };
}
