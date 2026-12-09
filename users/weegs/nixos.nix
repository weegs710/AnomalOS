{
  config,
  lib,
  ...
}: {
  options.mySystem.users.weegs.enable = lib.mkEnableOption "the weegs user and his hjem home";

  config = lib.mkIf config.mySystem.users.weegs.enable {
    users.users.weegs = {
      isNormalUser = true;
      initialPassword = "password";
      hashedPasswordFile = "/persist/etc/shadow/weegs";
      description = "weegs";
      extraGroups =
        [
          "networkmanager"
          "wheel"
          "wireshark"
        ]
        ++ lib.optional config.mySystem.media-stack.enable "media";
    };

    hjem.users.weegs.imports = [./hjem.nix];

    services.openssh.settings.AllowUsers = ["weegs"];
    nix.settings.trusted-users = ["weegs"];
    programs.shop.clone = "${config.users.users.weegs.home}/repo/nixpkgs.git";

    age.secrets = {
      disroot-xmpp-password.owner = "weegs";
      github-token.owner = "weegs";
    };

    mySystem = {
      paths.music = "/persist/home/weegs/Music";
      win11Vm.kiosk.user = "weegs";
    };

    # Pure-tack: nh reads NH_FILE instead of NH_FLAKE; NH_ATTRP is derived from the host directory name
    environment.variables.NH_FILE = "${config.users.users.weegs.home}/repo/public/anomalos/assemble.nix";
  };
}
