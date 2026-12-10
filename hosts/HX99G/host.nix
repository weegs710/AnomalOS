{pkgs, ...}: {
  mySystem = {
    users.weegs.enable = true;

    presets = {
      desktop.enable = true;
      dev.enable = true;
      gaming.enable = true;
      lab.enable = true;
      server.enable = true;
    };

    display = {
      width = 2560;
      height = 1440;
      refresh = 144;
    };

    paths.games = "/mnt/games";

    audio.monitorSource = "alsa_output.usb-Jieli_Technology_Tylubio_ST200-00.analog-stereo.monitor";

    btopPackage = pkgs.btop-rocm;

    phoneCam.enable = true;

    k8sLab = {
      manualPrep = true;
      manualPkgs = true;
    };

    win11Vm = {
      isoPath = "/var/lib/libvirt/images/Win11.iso";
      resolution = {
        x = 2560;
        y = 1440;
      };
      kiosk.enable = true;
    };
  };

  system.stateVersion = "24.11";
}
