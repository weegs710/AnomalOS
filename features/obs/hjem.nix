{
  lib,
  osConfig,
  pkgs,
  ...
}: let
  secret = osConfig.age.secrets.obs-websocket-password.path;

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
  lib.mkIf osConfig.programs.obs-studio.enable {
    # scene collections, profiles and the websocket config; the root is a tmpfs
    persist."/persist".directories = [".config/obs-studio"];

    systemd.services.obs-websocket-seed = {
      description = "point obs-websocket at the agenix password";
      wantedBy = ["graphical-session.target"];
      serviceConfig = {
        Type = "oneshot";
        ExecStart = "${seedWebsocket}/bin/obs-websocket-seed";
      };
    };
  }
