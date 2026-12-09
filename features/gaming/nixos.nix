{
  config,
  lib,
  pkgs,
  ...
}: let
  dmemcg-booster = import ./_dmemcg-booster.nix {inherit pkgs lib;};
in {
  options.mySystem.gaming.enable = lib.mkEnableOption "gaming";
  config = lib.mkIf config.mySystem.gaming.enable {
    programs.nix-ld.enable = true;

    hardware.graphics.enable32Bit = true;
    hardware.steam-hardware.enable = true;

    networking.firewall = {
      allowedTCPPorts =
        [
          4000 # Median XL Sigma LAN host (TCP/IP games)
        ]
        ++ (lib.range 23243 23262);
      allowedUDPPorts = [
        23253
        23243
      ];
    };

    programs = {
      gamescope.enable = true;
      gamemode.enable = true;
    };

    systemd.services.dmemcg-booster-system = {
      description = "dmemcg-booster system service";
      wantedBy = ["multi-user.target"];
      # it only talks to the system bus and writes root-owned dmem files under /sys/fs/cgroup
      serviceConfig = {
        ExecStart = "${dmemcg-booster}/bin/dmemcg-booster --use-system-bus";
        CapabilityBoundingSet = "";
        NoNewPrivileges = true;
        ProtectSystem = "strict";
        ReadWritePaths = ["/sys/fs/cgroup"];
        ProtectHome = true;
        PrivateTmp = true;
        PrivateDevices = true;
        PrivateNetwork = true;
        ProtectKernelTunables = true;
        ProtectKernelModules = true;
        ProtectKernelLogs = true;
        ProtectClock = true;
        ProtectHostname = true;
        ProtectProc = "invisible";
        ProcSubset = "pid";
        RestrictAddressFamilies = ["AF_UNIX"];
        RestrictNamespaces = true;
        RestrictRealtime = true;
        RestrictSUIDSGID = true;
        LockPersonality = true;
        MemoryDenyWriteExecute = true;
        SystemCallArchitectures = "native";
        SystemCallFilter = ["@system-service"];
      };
    };
  };
}
