{
  config,
  pkgs,
  inputs,
  ...
}: {
  imports = [inputs.nix-index-database.nixosModules.default];

  nix = {
    # the jobserver patch is written against 2.35; 2.36 removed derivation-builder.cc
    package =
      (pkgs.nixVersions.nixComponents_2_35.appendPatches [./nix-jobserver-patch]).nix-everything;

    settings = {
      jobserver = true;
      warn-dirty = false;
      trusted-users = [config.mySystem.user.name];
      experimental-features = [
        "nix-command"
        "flakes"
        "pipe-operators"
      ];

      substituters = [
        "https://anomalos.cachix.org"
      ];
      trusted-public-keys = [
        "anomalos.cachix.org-1:Rw01Lh1cj/LULRaPi6S145g1qrRzMr0hxvMTvQE0+Ms="
      ];

      min-free = 5368709120; # 5GB (bytes) -- trigger GC before builds fail
      max-free = 16106127360; # 15GB (bytes) -- stop GC once there's real breathing room
      cores = 12; # allows heavy non-opted-in builds up to 12/16 slots without locking all 16 upfront
    };

    daemonCPUSchedPolicy = "batch";

    gc = {
      automatic = true;
      dates = "daily";
      options = "--delete-older-than 90d";
    };

    optimise = {
      automatic = true;
      dates = ["00:00"];
    };

    # the token must stay out of the world-readable nix.conf, which carries only the include
    extraOptions = ''
      !include ${config.age.secrets.github-token.path}
    '';
  };

  # Soft throttle at 42G (leaving ~16G ZFS ARC + ~4G OS/compositor headroom), hard OOM backstop at 50G
  systemd.services.nix-daemon.serviceConfig = {
    MemoryHigh = "42G";
    MemoryMax = "50G";
    ManagedOOMMemoryPressure = "kill";
    CPUWeight = 50;
  };

  nixpkgs.config.allowUnfree = true;

  programs.tack = {
    enable = true;
    # the pin runs ahead of nixpkgs' v2.0.0 tag, and this binary writes the resolver into .tack/
    package = pkgs.callPackage "${inputs.tack}/nix/package.nix" {};
    nixConfTokens = true;
  };

  environment.systemPackages = [pkgs.git];

  users.users.${config.mySystem.user.name}.packages = with pkgs; [
    nh
    wget
  ];

  preservation.preserveAt."/persist".users.${config.mySystem.user.name}.directories = [
    ".local/state/nix-output-monitor"
  ];
}
