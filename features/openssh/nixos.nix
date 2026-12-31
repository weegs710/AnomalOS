{
  config,
  lib,
  pkgs,
  ...
}: let
  # age is pinned so nothing earlier on PATH can stand in for it and catch the passphrase
  askpass = pkgs.writeShellApplication {
    name = "ssh-askpass-yubikey";
    runtimeInputs = [pkgs.age pkgs.age-plugin-fido2-hmac];
    text = builtins.readFile ./askpass.sh;
  };
in {
  programs.ssh = {
    enableAskPassword = true;
    askPassword = lib.getExe askpass;
  };
  # without this ssh only calls the askpass program when there is no terminal
  environment.variables.SSH_ASKPASS_REQUIRE = "force";

  services = {
    # silently drops any dbus package not also present in system.path
    dbus.packages = lib.mkForce [
      config.services.dbus.dbusPackage
      config.system.path
    ];

    openssh = {
      enable = true;
      ports = [2222];
      # only persisted keys are listed, anything else would regenerate every boot; mldsa44 is the post-quantum hybrid
      hostKeys = [
        {
          path = "/etc/ssh/ssh_host_ed25519_key";
          type = "ed25519";
        }
        {
          path = "/etc/ssh/ssh_host_mldsa44_ed25519_key";
          type = "mldsa44-ed25519";
        }
      ];
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitRootLogin = "no";
        PubkeyAuthentication = true;
        MaxAuthTries = 3;
        ClientAliveInterval = 300;
        ClientAliveCountMax = 2;
        X11Forwarding = false;
        PrintMotd = false;
        PermitEmptyPasswords = false;
        KexAlgorithms = [
          "mlkem768x25519-sha256"
          "sntrup761x25519-sha512@openssh.com"
          "curve25519-sha256@libssh.org"
          "curve25519-sha256"
        ];
        Ciphers = [
          "chacha20-poly1305@openssh.com"
          "aes256-gcm@openssh.com"
          "aes128-gcm@openssh.com"
          "aes256-ctr"
          "aes128-ctr"
        ];
        Macs = [
          "hmac-sha2-512-etm@openssh.com"
          "hmac-sha2-256-etm@openssh.com"
        ];
      };
    };
  };

  preservation.preserveAt."/persist".files = [
    # ssh-keygen does not use O_NOFOLLOW so symlinks are safe for host keys
    {
      file = "/etc/ssh/ssh_host_ed25519_key";
      how = "symlink";
    }
    {
      file = "/etc/ssh/ssh_host_ed25519_key.pub";
      how = "symlink";
    }
    {
      file = "/etc/ssh/ssh_host_mldsa44_ed25519_key";
      how = "symlink";
    }
    {
      file = "/etc/ssh/ssh_host_mldsa44_ed25519_key.pub";
      how = "symlink";
    }
  ];
}
