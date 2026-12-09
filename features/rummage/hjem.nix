{
  lib,
  osConfig,
  pkgs,
  ...
}: {
  config = lib.mkIf osConfig.programs.rummage.enable {
    # rummage finds extractors on PATH; plain _7zz lacks the rar codec, and file-roller refuses encrypted 7z and rar
    packages = [pkgs._7zz-rar];

    xdg.config.files = {
      # read from the package so the template moves with every bump; ~ because output_path does not expand $HOME
      "noctalia/rummage.toml" = {
        type = "copy";
        source = pkgs.writeText "noctalia-rummage.toml" ''
          [theme.templates.user.rummage]
          input_path  = "${osConfig.programs.rummage.package}/share/rummage/noctalia/rummage"
          output_path = "~/.config/rummage/colors.toml"
        '';
      };

      "rummage/config.toml" = {
        type = "copy";
        source = ./config.toml;
      };
    };

    # noctalia writes colors.toml beside the linked config
    persist."/persist".directories = [
      ".config/rummage"
      ".local/state/rummage"
    ];
  };
}
