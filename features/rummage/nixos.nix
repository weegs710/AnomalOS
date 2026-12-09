{
  config,
  lib,
  inputs,
  pkgs,
  ...
}: {
  imports = [inputs.rummage.nixosModules.default];

  config = lib.mkIf config.programs.rummage.enable {
    programs.rummage = {
      package = pkgs.callPackage "${inputs.rummage}/nix/package.nix" {};
      filePicker.enable = true;
    };
  };
}
