{
  config,
  lib,
  pkgs,
  ...
}: let
  swapZvol = "zroot/swap";
in {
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
    # nixpkgs defaults to 6.18 and removed the EOL 7.2, so the newest mainline is pinned explicitly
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
  # ES-DE scrape cache is regenerable, so it sits off zroot in a dataset sanoid never snapshots
  fileSystems."/mnt/games/es-de" = {
    device = "zgames/games/es-de";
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
        for ds in zgames/games/roms zgames/games/steam zgames/games/heroic zgames/games/es-de zgames/media; do
          if zfs list -H "$ds" >/dev/null 2>&1; then
            zfs set compression=lz4 "$ds"
          fi
        done
      '';
    };
  };

  # an explicit priority keeps the partition ahead of the zvol, which the kernel ranks negative
  swapDevices = [
    {
      device = "/dev/disk/by-label/SWAP";
      priority = 10;
    }
  ];

  # install.sh rejects any swapDevices entry but the SWAP partition, so the zvol is enabled by a unit
  systemd.services.zfs-swap = {
    description = "Create and enable the overflow swap zvol";
    after = ["local-fs.target"];
    wantedBy = ["multi-user.target"];
    path = [config.boot.zfs.package pkgs.util-linux];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = pkgs.writeShellScript "zfs-swap-start" ''
        set -eu
        dev=/dev/zvol/${swapZvol}
        if ! zfs list -H ${swapZvol} >/dev/null 2>&1; then
          zfs create -V 48G -b 4096 -o compression=zle -o logbias=throughput -o sync=always \
            -o primarycache=metadata -o secondarycache=none -o com.sun:auto-snapshot=false ${swapZvol}
        fi
        for _ in $(seq 50); do
          [ -e "$dev" ] && break
          sleep 0.2
        done
        [ "$(blkid -o value -s TYPE "$dev" || true)" = swap ] || mkswap -L ZVSWAP "$dev"
        swapon "$dev"
      '';
      ExecStop = "${pkgs.util-linux}/bin/swapoff /dev/zvol/${swapZvol}";
    };
  };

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
