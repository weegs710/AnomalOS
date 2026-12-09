{
  lib,
  osConfig,
  ...
}: {
  config = lib.mkIf osConfig.mySystem.zennotes.enable {
    # two dirs that differ only by case: .config/ZenNotes is the Electron profile and the remembered vault, .config/zennotes holds the toml settings
    persist."/persist".directories = [
      ".config/ZenNotes"
      ".config/zennotes"
    ];
  };
}
