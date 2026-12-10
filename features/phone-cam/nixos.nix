{
  config,
  lib,
  ...
}: {
  options.mySystem.phoneCam.enable = lib.mkEnableOption "phone as a webcam";

  config = lib.mkIf config.mySystem.phoneCam.enable {
    boot = {
      extraModulePackages = [config.boot.kernelPackages.v4l2loopback];
      kernelModules = ["v4l2loopback"];
      # exclusive_caps is what makes browsers list a loopback device as a camera
      extraModprobeConfig = ''
        options v4l2loopback video_nr=9 card_label=Phone exclusive_caps=1
      '';
    };
  };
}
