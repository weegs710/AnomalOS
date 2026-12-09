{
  config,
  only,
  ...
}: let
  username = config.mySystem.user.name;
in
  only.gate {tags = ["dev"];} {
    hjem.users.${username} = {
      xdg.data.files."pandoc/defaults/defaults.yaml".source = ./pandoc-defaults.yaml;
    };
  }
