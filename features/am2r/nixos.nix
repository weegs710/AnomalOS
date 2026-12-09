{
  config,
  lib,
  pkgs,
  ...
}: let
  gameDir = import ./_game-dir.nix config.mySystem.paths.games;
in {
  options.mySystem.am2r.enable = lib.mkEnableOption "am2r";

  config = lib.mkIf config.mySystem.am2r.enable {
    # game binary lives outside the store (copyrighted, on the games drive); patch it in place idempotently
    system.activationScripts.am2rPatch = lib.stringAfter ["users"] ''
      if [ -f ${gameDir}/.runner-unwrapped ]; then
        ${pkgs.python3}/bin/python3 ${./patch-am2r-controller.py} ${gameDir}/.runner-unwrapped ${gameDir}/.runner-unwrapped
      fi
    '';
  };
}
