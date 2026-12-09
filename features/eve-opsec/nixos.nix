{
  config,
  only,
  ...
}: let
  username = config.mySystem.user.name;
in
  only.gate {tags = ["desktop"];} {
    # the tool is dropped in by hand and kept private; this only keeps it, its mask and its collection across reboots
    preservation.preserveAt."/persist".users.${username}.directories = [".local/share/eve-opsec"];
  }
