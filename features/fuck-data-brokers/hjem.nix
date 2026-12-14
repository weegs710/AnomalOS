{
  lib,
  osConfig,
  pkgs,
  ...
}: let
  cfg = osConfig.mySystem.fuck-data-brokers;
  fdb = pkgs.weegsware.fuck-data-brokers;
in {
  config = lib.mkIf cfg.enable {
    packages = [fdb];

    # state.json (the profile and every request sent) and the outbox; losing it on reboot would mean writing to every broker again.
    # the default path keeps the tool's own chmod 0700 on it, which it skips for a folder FDB_HOME names
    persist."/persist".directories = [
      {
        directory = ".fuck_data_brokers";
        mode = "0700";
      }
    ];

    systemd = {
      services.fuck-data-brokers = {
        description = "fuck-data-brokers: refresh the broker list, write the next letters and reminders";
        # nothing to do until `fuck-data-brokers setup` has written a profile
        unitConfig.ConditionPathExists = "%h/.fuck_data_brokers/state.json";
        serviceConfig =
          {
            Type = "oneshot";
            ExecStart = "${lib.getExe fdb} auto" + lib.optionalString cfg.send " --send --inbox";
            # seccomp-only hardening, which a user unit can apply without namespaces
            NoNewPrivileges = true;
            LockPersonality = true;
            RestrictRealtime = true;
            RestrictSUIDSGID = true;
            SystemCallArchitectures = "native";
            RestrictAddressFamilies = [
              "AF_UNIX"
              "AF_INET"
              "AF_INET6"
            ];
          }
          // lib.optionalAttrs cfg.send {
            EnvironmentFile = osConfig.age.secrets.fuck-data-brokers-env.path;
          };
      };

      timers.fuck-data-brokers = {
        description = "Run fuck-data-brokers weekly";
        timerConfig = {
          OnCalendar = "weekly";
          Persistent = true;
          RandomizedDelaySec = "1h";
        };
        wantedBy = ["timers.target"];
      };
    };
  };
}
