{
  config,
  only,
  pkgs,
  ...
}: let
  username = config.mySystem.user.name;
  secret = config.age.secrets.obs-websocket-password.path;

  # obs rewrites this file itself, so only the server keys are set and everything else is left to it;
  # --rawfile keeps the password out of the jq command line
  seedWebsocket = pkgs.writeShellApplication {
    name = "obs-websocket-seed";
    runtimeInputs = [pkgs.jq];
    text = ''
      cfg="$HOME/.config/obs-studio/plugin_config/obs-websocket/config.json"
      mkdir -p "$(dirname "$cfg")"
      [ -s "$cfg" ] || echo '{}' > "$cfg"
      tmp=$(mktemp "$cfg.XXXXXX")
      jq --rawfile pw ${secret} '. + {
        first_load: false,
        server_enabled: true,
        server_port: 4455,
        alerts_enabled: false,
        auth_required: true,
        server_password: ($pw | rtrimstr("\n"))
      }' "$cfg" > "$tmp"
      chmod 600 "$tmp"
      mv "$tmp" "$cfg"
    '';
  };
in
  only.gate {tags = ["desktop"];} {
    programs.obs-studio = {
      enable = true;
      plugins = [
        pkgs.obs-studio-plugins.obs-composite-blur
        # per-application audio, so game sound is captured and local music is not
        pkgs.obs-studio-plugins.obs-pipewire-audio-capture
      ];
    };

    age.secrets.obs-websocket-password = {
      file = ../../../secrets/obs-websocket-password.age;
      mode = "0400";
      owner = username;
    };

    # scene collections, profiles and the websocket config; the root is a tmpfs
    preservation.preserveAt."/persist".users.${username}.directories = [".config/obs-studio"];

    hjem.users.${username}.systemd.services.obs-websocket-seed = {
      description = "point obs-websocket at the agenix password";
      wantedBy = ["graphical-session.target"];
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${seedWebsocket}/bin/obs-websocket-seed";
      };
    };
  }
