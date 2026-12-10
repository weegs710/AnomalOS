{
  lib,
  osConfig,
  pkgs,
  ...
}: let
  # 30 fps spares the phone, and the quarter turn stands the picture upright for a phone on end
  stream = lib.concatStringsSep " " [
    (lib.getExe pkgs.scrcpy)
    "--select-tcpip --video-source=camera --camera-facing=front --capture-orientation=270"
    "--camera-size=1920x1080 --camera-fps=30"
    "--video-bit-rate=20M --no-audio --no-window --v4l2-sink=/dev/video9"
  ];

  # the adb server must start out here, or stopping the unit would take it and the connection down
  # the screen goes off from here, not the unit, so a restart never blacks out a phone in use
  toggle = pkgs.writeShellApplication {
    name = "phone-cam";
    runtimeInputs = [pkgs.android-tools];
    text = ''
      state=$(systemctl --user show -p ActiveState --value phone-cam)
      if [ $# -eq 0 ] && { [ "$state" = active ] || [ "$state" = activating ]; }; then
        systemctl --user stop phone-cam
        echo "phone camera off"
        exit
      fi
      if [ $# -gt 0 ]; then
        adb connect "$1"
      fi
      if ! adb -e get-state >/dev/null 2>&1; then
        echo "no phone: run phone-cam <ip:port> with the address on its wireless debugging screen" >&2
        exit 1
      fi
      systemctl --user reset-failed phone-cam 2>/dev/null || true
      systemctl --user restart phone-cam
      sleep 6
      if ! systemctl --user is-active --quiet phone-cam; then
        journalctl --user -u phone-cam -n 15 --no-pager >&2
        exit 1
      fi
      # scrcpy's own screen-off option crashes in camera mode
      adb -e shell input keyevent KEYCODE_SLEEP
      echo "phone camera on, run phone-cam again to stop"
    '';
  };
in {
  config = lib.mkIf osConfig.mySystem.phoneCam.enable {
    packages = [toggle];

    # no wantedBy: the camera drains the phone, so it only runs when asked
    systemd.services.phone-cam = {
      description = "phone camera as /dev/video9";
      # face unlock and auto-rotate borrow the front camera, which ends the stream
      serviceConfig = {
        ExecStart = stream;
        Restart = "on-failure";
        RestartSec = 2;
      };
      # a phone that has left the network must not be retried forever
      unitConfig = {
        StartLimitIntervalSec = 60;
        StartLimitBurst = 10;
      };
    };
  };
}
