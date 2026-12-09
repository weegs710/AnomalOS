{
  config,
  lib,
  pkgs,
  ...
}:
# gated so a host without the dev tag skips this bundle instead of carrying the toolchain
{
  options.mySystem.dev.enable = lib.mkEnableOption "dev";
  config = lib.mkIf config.mySystem.dev.enable {
    programs = {
      tmux.enable = true;
      wireshark = {
        enable = true;
        package = pkgs.wireshark;
      };
      direnv = {
        enable = true;
        silent = true;
        direnvrcExtra = ''
          warn_timeout=0
          hide_env_diff=true
        '';
      };
    };

    environment.shellAliases = {
      ccl = "claude-launcher";
    };

    mySystem.nushell.extraConfig = ''

      alias ccl = claude-launcher
      alias hex = claude-launcher hex
    '';
  };
}
