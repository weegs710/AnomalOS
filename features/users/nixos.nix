{
  users = {
    mutableUsers = false;
    # Keep bash as login shell (POSIX-compliant, proper env setup)
    # Auto-exec into nushell for interactive sessions (see programs.bash below)

    users.root.hashedPasswordFile = "/persist/etc/shadow/root";
  };
}
