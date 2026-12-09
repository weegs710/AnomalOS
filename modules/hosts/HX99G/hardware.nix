{
  config,
  lib,
  pkgs,
  ...
}: {
  boot = {
    initrd.availableKernelModules = [
      "nvme"
      "xhci_pci"
      "ahci"
      "usbhid"
      "usb_storage"
      "sd_mod"
    ];
    kernelModules = [
      "kvm-amd"
      "ntsync"
    ];
    zfs.devNodes = "/dev/disk/by-partuuid";
    # linux_7_2 is EOL and zfs_2_4 only builds on 7_3 with .tack/patches/nixpkgs; drop both once nixpkgs ships zfs 2.4.5.
    kernelPackages = pkgs.linuxKernel.packages.linux_7_3;
    # a fixed -j makes gnu make ignore the nix jobserver
    zfs.package = pkgs.zfs.overrideAttrs {
      enableParallelBuilding = false;
      enableJobserver = true;
    };
    zfs.modulePackage = config.boot.kernelPackages.zfs_2_4.overrideAttrs {
      enableParallelBuilding = false;
      enableJobserver = true;
    };
    kernelParams = [
      "hid_apple.fnmode=2"
      # Cap ZFS ARC between 4 GiB and 16 GiB so heavy Nix builds keep ~46 GiB of anonymous RAM headroom
      "zfs.zfs_arc_min=4294967296"
      "zfs.zfs_arc_max=17179869184"
    ];
  };

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
  hardware.enableRedistributableFirmware = lib.mkDefault true;
  hardware.cpu.amd.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
  hardware.amdgpu.opencl.enable = true;
  hardware.amdgpu.overdrive.enable = true;

  # card numbers follow probe order, PCI ids do not
  services.udev.extraRules = ''
    SUBSYSTEM=="drm", KERNEL=="card[0-9]*", ENV{DEVTYPE}=="drm_minor", ATTR{device/vendor}=="0x1002", ATTR{device/device}=="0x1681", SYMLINK+="dri/igpu"
    SUBSYSTEM=="drm", KERNEL=="card[0-9]*", ENV{DEVTYPE}=="drm_minor", ATTR{device/vendor}=="0x1002", ATTR{device/device}=="0x73ff", SYMLINK+="dri/dgpu"
  '';

  # amd-pstate-epp pins EPP to performance under the performance governor, so this sets both.
  powerManagement.cpuFreqGovernor = "performance";

  fileSystems."/" = {
    device = "zroot/root";
    fsType = "zfs";
    neededForBoot = true;
  };
  fileSystems."/boot" = {
    device = "/dev/disk/by-label/NIXBOOT";
    fsType = "vfat";
    # vfat has no modes of its own; the default 0022 masks make the ESP and its random seed world-readable.
    options = [
      "fmask=0077"
      "dmask=0077"
    ];
  };
  fileSystems."/nix" = {
    device = "zroot/nix";
    fsType = "zfs";
    neededForBoot = true;
  };
  fileSystems."/persist" = {
    device = "zroot/persist";
    fsType = "zfs";
    neededForBoot = true;
  };
  fileSystems."/cache" = {
    device = "zroot/cache";
    fsType = "zfs";
    neededForBoot = true;
  };
  fileSystems."/tmp" = {
    device = "zroot/cache/tmp";
    fsType = "zfs";
    neededForBoot = true;
  };
  fileSystems."/mnt/games/1g1r" = {
    device = "zgames/games/roms";
    fsType = "zfs";
  };
  fileSystems."/mnt/games/SteamLibrary" = {
    device = "zgames/games/steam";
    fsType = "zfs";
  };
  fileSystems."/mnt/games/heroic" = {
    device = "zgames/games/heroic";
    fsType = "zfs";
  };
  fileSystems."/mnt/media" = {
    device = "zgames/media";
    fsType = "zfs";
  };

  systemd.tmpfiles.rules = [
    "d /tmp 1777 root root -"
  ];

  # Apply ZFS compression properties declaratively on activation/boot.
  systemd.services.zfs-compression = {
    description = "Set ZFS compression properties on datasets";
    after = ["local-fs.target"];
    wantedBy = ["multi-user.target"];
    path = [config.boot.zfs.package];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = pkgs.writeShellScript "set-zfs-compression" ''
        set -eu
        zfs set compression=lz4 zroot/cache zroot/cache/tmp
        zfs set compression=zstd-6 zroot/root zroot/nix zroot/persist
        for ds in zgames/games/roms zgames/games/steam zgames/games/heroic zgames/media; do
          if zfs list -H "$ds" >/dev/null 2>&1; then
            zfs set compression=lz4 "$ds"
          fi
        done
      '';
    };
  };

  swapDevices = [{device = "/dev/disk/by-label/SWAP";}];

  boot.zswap = {
    enable = true;
    maxPoolPercent = 25;
  };

  environment.sessionVariables = {
    SDL_VIDEODRIVER = "wayland";
    PROTON_USE_NTSYNC = "1";
    RADV_PERFTEST = "gpl";
    DXVK_ASYNC = "1";
    # the first entry is the GPU the compositor renders on
    WLR_DRM_DEVICES = "/dev/dri/dgpu:/dev/dri/igpu";
  };
}
