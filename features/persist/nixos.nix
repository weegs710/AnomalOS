{
  config,
  lib,
  pkgs,
  inputs,
  ...
}: let
in {
  imports = [inputs.preservation.nixosModules.default];

  fileSystems."/" = lib.mkForce {
    device = "tmpfs";
    fsType = "tmpfs";
    options = [
      "defaults"
      "size=256M"
      "mode=755"
    ];
  };

  preservation.enable = true;

  preservation.preserveAt = {
    "/persist" = {
      commonMountOptions = ["x-gvfs-hide"];
      directories = [
        "/var/log"
        # uid/gid maps must exist before initrd activation creates users, or ids get reallocated alphabetically
        {
          directory = "/var/lib/nixos";
          inInitrd = true;
        }
        "/var/db/sudo"
      ];
      files = [
        # symlink + "uninitialized" seed bypasses O_NOFOLLOW failure introduced in systemd v258
        # See: https://github.com/nix-community/preservation/issues/22
        {
          file = "/etc/machine-id";
          how = "symlink";
          inInitrd = true;
        }
      ];
    };

    "/cache" = {
      commonMountOptions = ["x-gvfs-hide"];
    };
  };

  # Seeds persistent machine-id as "uninitialized" so systemd takes the rewrite path on firstboot
  # See: https://github.com/nix-community/preservation/issues/22
  boot.initrd.systemd.tmpfiles.settings."machine-id-init" = {
    "/sysroot/persist/etc/machine-id".f.argument = "uninitialized";
  };

  # Prevents machine-id-commit from replacing the preserved symlink with a plain file
  boot.initrd.systemd.suppressedUnits = ["systemd-machine-id-commit.service"];
  systemd.services.systemd-machine-id-commit.unitConfig.ConditionFirstBoot = true;
}
