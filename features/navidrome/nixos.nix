{
  lib,
  config,
  pkgs,
  ...
}: let
  username = config.mySystem.user.name;
in
  lib.mkIf config.services.navidrome.enable {
    services.navidrome = {
      settings = {
        # 0.0.0.0 needed -- tailscale0 is trusted but 127.0.0.1 won't route tailscale traffic
        Address = "0.0.0.0";
        # ProtectHome blocks /home -- use persist path directly to bypass the sandbox restriction
        MusicFolder = "/persist/home/${username}/Music";
        # nix store is bind-mounted into the sandbox; give navidrome the store path directly
        FFmpegPath = "${pkgs.ffmpeg}/bin/ffmpeg";
        # the module's readOnly Plugins.Folder is a share/plugins the plugin-less wrapper never creates, and navidrome dies mkdir-ing it
        Plugins.Enabled = false;
      };
    };

    # ids pinned so allocation order can never reassign the owner of persisted state
    users.users.navidrome.uid = 995;
    users.groups.navidrome.gid = 995;

    preservation.preserveAt."/persist".directories = ["/var/lib/navidrome"];
  }
