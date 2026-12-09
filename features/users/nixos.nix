{
  config,
  lib,
  ...
}: let
  inherit (lib) filter hasInfix mkOption;
in {
  options = {
    warnings = mkOption {
      apply = filter (w: !(hasInfix "If multiple of these password options are set at the same time" w));
    };
  };

  config = {
    users = {
      mutableUsers = false;
      # Keep bash as login shell (POSIX-compliant, proper env setup)
      # Auto-exec into nushell for interactive sessions (see programs.bash below)

      users = {
        root = {
          initialPassword = "password";
          hashedPasswordFile = "/persist/etc/shadow/root";
        };
      };
    };
  };
}
