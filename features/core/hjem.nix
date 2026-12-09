{pkgs, ...}: {
  packages = with pkgs; [
    nh
    wget
  ];

  persist."/persist".directories = [
    ".local/state/nix-output-monitor"
  ];
}
