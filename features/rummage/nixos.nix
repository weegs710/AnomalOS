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
      package = pkgs.callPackage "${inputs.rummage}/nix/package.nix" {
        # pdfium 8218 returns nullptr on a refused read upstream, so rummage's patch for 8110 no longer applies
        rummage-pdfium = (pkgs.callPackage "${inputs.rummage}/nix/pdfium.nix" {}).overrideAttrs (old: {
          patches = builtins.filter (p: !lib.hasSuffix "pdfium-read-error.patch" (toString p)) old.patches;
        });
      };
      filePicker.enable = true;
    };
  };
}
