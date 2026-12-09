{
  config,
  lib,
  ...
}: let
  on = lib.mkDefault true;
in {
  options.mySystem.presets.lab.enable = lib.mkEnableOption "the lab preset";

  config = lib.mkIf config.mySystem.presets.lab.enable {
    mySystem.k8sLab.enable = on;
    mySystem.win11Vm.enable = on;
  };
}
