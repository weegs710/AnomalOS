{
  config,
  lib,
  pkgs,
  ...
}: let
  dmemcg-booster = pkgs.rustPlatform.buildRustPackage {
    pname = "dmemcg-booster";
    version = "0.1.3";
    src = pkgs.fetchFromGitLab {
      domain = "gitlab.steamos.cloud";
      owner = "holo";
      repo = "dmemcg-booster";
      rev = "4305d7438ca81a5854fc1f62ead89eedd9fc0f0f";
      hash = "sha256-JDT+JKxgaETinIHiP0Pqb7fPNrvcI6AQu90nmoA/YuI=";
    };
    cargoLock.lockFile = ./dmemcg-booster-Cargo.lock;
    buildInputs = with pkgs; [
      dbus
      # runtime dep per upstream PKGBUILD, not linked by cargo
      libdrm
    ];
    nativeBuildInputs = [pkgs.pkg-config];
  };

  materialTheme = pkgs.fetchFromGitHub {
    owner = "kuska1";
    repo = "Material-Theme";
    rev = "32b6c127aab294c6f7c79ba7d3a12c717cc67227";
    hash = "sha256-3IQAZNsKXMpBu1ecMdJzoU1EvIW19fS1yOR2MbNUlZw=";
  };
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

    users.users.${config.mySystem.user.name}.packages = with pkgs; [
      (openraPackages.engines.bleed.overrideAttrs {
        postPatch = "";
      })
      weegsware.steam
    ];

    preservation.preserveAt."/persist".users.${config.mySystem.user.name} = {
      directories = [
        ".config/millennium"
        ".config/openra"
        ".local/share/Steam"
        ".local/share/millennium"
        ".local/share/umu"
      ];
      files = [
        ".steam/registry.vdf"
        ".steam/exportedsettings.json"
      ];
    };

    systemd.user.tmpfiles.users.${config.mySystem.user.name}.rules = [
      # an L rule cannot replace a directory, so these links must exist before anything creates .steam/steam
      "d %h/.steam 0755 - - -"
      "L %h/.steam/steam - - - - %h/.local/share/Steam"
      "L %h/.steam/root - - - - %h/.local/share/Steam"
      # C copies only when the target is missing, so a theme already on disk is never overwritten
      "d %h/.local/share/Steam/millennium 0755 - - -"
      "d %h/.local/share/Steam/millennium/themes 0755 - - -"
      "C %h/.local/share/Steam/millennium/themes/Material-Theme - - - - ${materialTheme}"
    ];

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

    hjem.users.${config.mySystem.user.name}.systemd.services.dmemcg-booster-user = {
      description = "dmemcg-booster user service";
      # umbriel does activate graphical-session-pre.target; default.target here predates the migration
      wantedBy = ["default.target"];
      serviceConfig.ExecStart = "${dmemcg-booster}/bin/dmemcg-booster";
    };
  };
}
