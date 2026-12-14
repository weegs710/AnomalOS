{
  config,
  lib,
  ...
}: let
  cfg = config.mySystem.fuck-data-brokers;
  homes = lib.filterAttrs (_: home: home.enable) config.hjem.users;
in {
  options.mySystem.fuck-data-brokers = {
    enable = lib.mkEnableOption "fuck-data-brokers, with a weekly run that writes the next letters and reminders";

    # off by default: the weekly run then only drafts, and the letters go out from send.html after a look
    send = lib.mkEnableOption ''
      sending the drafted letters and reading replies on the weekly run. Needs secrets/fuck-data-brokers-env.age,
      a dotenv file holding FDB_SMTP_PASS (and FDB_SMTP_HOST if the mailbox is not Gmail, Outlook, Yahoo or iCloud)
    '';
  };

  config = lib.mkIf (cfg.enable && cfg.send) {
    age.secrets.fuck-data-brokers-env = {
      file = ../../secrets/fuck-data-brokers-env.age;
      # the weekly run is a user unit, so the home's user reads it through EnvironmentFile
      owner = lib.mkMerge (lib.mapAttrsToList (name: _: name) homes);
    };
  };
}
