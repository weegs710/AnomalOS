{
  config,
  inputs,
  lib,
  ...
}: let
  theme = ./config.toml |> builtins.readFile |> builtins.fromTOML |> (t: t.theme);
  terminal = (lib.importJSON ./palettes/${theme.custom_palette}.json).dark.terminal;
  ansi = [
    "black"
    "red"
    "green"
    "yellow"
    "blue"
    "magenta"
    "cyan"
    "white"
  ];
  hex = lib.removePrefix "#";
in {
  options.mySystem.noctalia.enable = lib.mkEnableOption "noctalia";
  config = lib.mkIf config.mySystem.noctalia.enable {
    hjem.extraModules = [inputs.noctalia.hjemModules.default];

    # the VT background is slot 0, so it takes kitty's background (pure black under pure_black_dark) to match the terminal
    console.colors =
      [
        (
          if theme.pure_black_dark
          then "000000"
          else hex terminal.background
        )
      ]
      ++ map (c: hex terminal.normal.${c}) (lib.tail ansi)
      ++ map (c: hex terminal.bright.${c}) ansi;

    environment.sessionVariables = {
      QT_QPA_PLATFORMTHEME = "qt6ct";
    };
  };
}
