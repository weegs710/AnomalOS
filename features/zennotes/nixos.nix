{
  lib,
  config,
  ...
}: let
  username = config.mySystem.user.name;
in {
  options.mySystem.zennotes.enable = lib.mkEnableOption "zennotes";
  config = lib.mkIf config.mySystem.zennotes.enable {
    # two dirs that differ only by case: .config/ZenNotes is the Electron profile and the remembered vault, .config/zennotes holds the toml settings
    preservation.preserveAt."/persist".users.${username}.directories = [
      ".config/ZenNotes"
      ".config/zennotes"
    ];
  };
}
