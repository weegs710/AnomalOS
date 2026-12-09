{
  osConfig,
  pkgs,
  ...
}: {
  packages =
    [
      osConfig.mySystem.btopPackage
    ]
    ++ (with pkgs; [
      pulsemixer
      libqalculate
    ]);

  persist."/persist".directories = [
    ".config/btop"
    ".config/qalculate"
    ".local/share/qalculate"
    ".local/state/qalculate"
  ];
}
