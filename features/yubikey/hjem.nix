{pkgs, ...}: {
  packages = [pkgs.yubikey-manager];

  persist."/persist".directories = [
    ".config/Yubico"
  ];
}
