{
  lib,
  osConfig,
  pkgs,
  ...
}: {
  config = lib.mkIf osConfig.mySystem.godot.enable {
    packages = [
      pkgs.godot_4
    ];

    # symlink the whole dir so godot finds templates by version-subdir and re-points itself on every godot bump, no hardcoded version
    # See: https://wiki.nixos.org/wiki/Godot
    xdg.data.files."godot/export_templates".source = "${pkgs.godot_4.export-templates-bin}/share/godot/export_templates";

    tmpfiles = [
      "d %h/.local/share/godot/projects 0755 - - -"
    ];

    persist."/persist".directories = [
      ".config/godot"
      ".local/share/godot"
    ];
  };
}
