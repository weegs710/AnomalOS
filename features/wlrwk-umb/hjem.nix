{
  config,
  lib,
  osConfig,
  pkgs,
  ...
}: let
  yamlFormat = pkgs.formats.yaml {};

  # one-line entry builders so the tree reads as a table
  run = key: desc: cmd: {inherit key desc cmd;};
  hold = key: desc: cmd: {
    inherit key desc cmd;
    keep_open = true;
  };
  sub = key: desc: submenu: {inherit key desc submenu;};

  # Placement is declarative here, so every command is bare and the matching rule lives in umbriel's config.toml.
  runPause = "${./run-pause.nu}";
  svcAuth = "${./svc-auth.nu}";
  svcUser = "${./svc-user.nu}";

  noct = cmd: "noctalia msg ${cmd}";

  # these apps are not in the closure, and -a names the package so a menu launch, which has no tty, never has to pick one
  shopped = attr: cmd: "shop -a ${attr}.out ${cmd}";

  terminalCmd = "kitty --title=kitty";
  discordCmd = shopped "vesktop" "vesktop";
  gajimCmd = "/etc/profiles/per-user/${config.user}/bin/gajim";
  btopCmd = "kitty --title=btop btop";
  # own class so umbriel can place it (fresh retitles the window per file); 12pt ~ zed's 16px buffer font, ligatures off like buffer_font_features, ctrl+=/-/0 zoom like zed
  freshCmd = "kitty --class=fresh -o font_size=12 -o disable_ligatures=always -o 'map ctrl+equal change_font_size current +1' -o 'map ctrl+minus change_font_size current -1' -o 'map ctrl+0 change_font_size current 0' fresh";
  fileManagerCmd = "rummage";
  tremcCmd = "kitty --title=tremc tremc";
  peepersCmd = "peepers";

  journalCmd = "kitty --title=journal journalctl -f";
  zpoolCmd = "kitty --title=zpool nu ${runPause} zpool status";
  tailscaleCmd = "kitty --title=tailscale nu ${runPause} tailscale status";

  # system units restart in a float so the polkit FIDO prompt is the guard; user units just notify
  svcRestart = unit: "kitty --title=svc-auth nu ${svcAuth} ${unit}";
  svcUserRestart = units: "nu ${svcUser} ${units}";
  svcStatus = unit: "kitty --title=svc-status nu ${runPause} systemctl --no-pager status ${unit}";
  svcUserStatus = units: "kitty --title=svc-status nu ${runPause} systemctl --user --no-pager status ${units}";

  systemUnits = [
    {
      key = "j";
      unit = "jellyfin";
    }
    {
      key = "n";
      unit = "navidrome";
    }
    {
      key = "t";
      unit = "transmission";
    }
    {
      key = "s";
      unit = "sonarr";
    }
    {
      key = "r";
      unit = "radarr";
    }
    {
      key = "p";
      unit = "prowlarr";
    }
    {
      key = "b";
      unit = "bazarr";
    }
    {
      key = "f";
      unit = "flaresolverr";
    }
    {
      key = "a";
      unit = "tailscaled";
    }
  ];
  userUnits = [
    {
      key = "m";
      unit = "mpd";
    }
    {
      key = "w";
      unit = "weegs-dev";
    }
    {
      key = "x";
      unit = "xdg-desktop-portal xdg-desktop-portal-gtk";
      desc = "xdg portals";
    }
    {
      key = "i";
      unit = "wireplumber";
    }
  ];
  restartEntries =
    map (u: run u.key (u.desc or u.unit) (svcRestart u.unit)) systemUnits
    ++ map (u: run u.key (u.desc or u.unit) (svcUserRestart u.unit)) userUnits;
  statusEntries =
    map (u: run u.key (u.desc or u.unit) (svcStatus u.unit)) systemUnits
    ++ map (u: run u.key (u.desc or u.unit) (svcUserStatus u.unit)) userUnits;

  # hardcoded to match noctalia's alliance-tournament-xxi-48-vib palette -- update these hex if the colorscheme changes
  commonSettings = {
    font = "SpaceGrotesk Nerd Font Propo 12";
    background = "#000000e6";
    color = "#e8ecf1";
    border = "#955cef";
    separator = " ➜ ";
    border_width = 2;
    corner_r = 8;
    padding = 15;
    anchor = "center";
    # Umbriel does not implement keyboard-shortcuts-inhibit, and wlr-which-key hard-exits when the bind fails.
    inhibit_compositor_keyboard_shortcuts = false;
  };

  menus = {
    config =
      commonSettings
      // {
        rows_per_column = 9;
        menu = lib.flatten [
          # hot path
          (run "Return" "kitty" terminalCmd)
          (run "space" "launcher" (noct "panel-toggle launcher"))
          (run "h" "helium" "helium")
          (run "e" "zed" "zeditor")
          (lib.optional osConfig.mySystem.fresh.enable (run "f" "fresh" freshCmd))
          (run "r" "euphonica" "euphonica")
          (run "x" "Median XL" "d2launcher")
          # categories
          (sub "c" "comms" [
            (run "g" "gajim" gajimCmd)
            (run "d" "discord" discordCmd)
          ])
          (sub "g" "games" (lib.flatten [
            (run "s" "steam" "steam")
            (run "h" "heroic" (shopped "heroic" "heroic"))
            (run "c" "Dungeon Crawl Stone Soup" (shopped "crawlTiles" "crawl-tiles"))
            (run "e" "ES-DE" "es-de")
            (lib.optional osConfig.mySystem.am2r.enable (run "M" "AM2R" "am2r"))
            (lib.optional osConfig.mySystem.dusklight.enable (run "z" "Dusklight" "dusklight"))
            (lib.optional osConfig.mySystem."2s2h".enable (run "m" "2Ship2Harkinian" "2s2h"))
            (lib.optional osConfig.mySystem.zelda3.enable (run "l" "zelda3" "zelda3"))
            (lib.optional osConfig.mySystem.dino-recomp.enable (run "d" "Dinosaur Planet" "dino-recomp"))
            (run "x" "renegade x" "steam steam://rungameid/14947236508015263744")
            (sub "o" "openra" [
              (run "d" "Dune 2000" "openra-d2k")
              (run "r" "Red Alert" "openra-ra")
              (run "c" "Tiberian Dawn" "openra-cnc")
            ])
          ]))
          (sub "m" "media" [
            (run "i" "inkscape" "inkscape")
            (run "g" "gimp" "gimp")
            (run "z" "zathura" "zathura")
          ])
          (sub "t" "tools" [
            (run "b" "btop" btopCmd)
            (run "f" "rummage" fileManagerCmd)
            (run "m" "peepers" peepersCmd)
            (run "p" "gparted" "gparted")
            (run "t" "protontricks" (shopped "protontricks" "protontricks --no-term --gui"))
            (run "u" "protonup-qt" (shopped "protonup-qt" "protonup-qt"))
            (run "x" "transmission" tremcCmd)
            (run "z" "zennotes" (shopped "zennotes-desktop" "zennotes-desktop"))
          ])
          (sub "a" "audio" [
            (hold "Left" "vol down" (noct "volume-down"))
            (hold "Right" "vol up" (noct "volume-up"))
            (hold "Up" "vol 100%" (noct "volume-set 100"))
            (hold "Down" "mute" (noct "volume-mute"))
            (hold "Prior" "prev track" (noct "media previous"))
            (hold "Next" "next track" (noct "media next"))
            (hold "space" "play/pause" (noct "media toggle"))
            (hold "x" "stop" (noct "media stop"))
            (sub "m" "mic" [
              (hold "Left" "mic down" (noct "mic-volume-down"))
              (hold "Right" "mic up" (noct "mic-volume-up"))
              (hold "Up" "mic 100%" (noct "mic-volume-set 100"))
              (hold "Down" "mic mute" (noct "mic-mute"))
            ])
          ])
          (sub "n" "notify" [
            (hold "d" "dnd toggle" (noct "notification-dnd-toggle"))
            (run "c" "clear active" (noct "notification-clear-active"))
            (run "C" "clear history" (noct "notification-clear-history"))
            (run "x" "clipboard clear" (noct "clipboard-clear"))
          ])
          (sub "w" "wireless" [
            (hold "w" "wifi toggle" (noct "wifi-toggle"))
            (hold "b" "bluetooth toggle" (noct "bluetooth-toggle"))
          ])
          (sub "v" "services" [
            (sub "r" "restart" restartEntries)
            (sub "s" "status" statusEntries)
            (sub "m" "monitor" [
              (run "j" "journal follow" journalCmd)
              (run "z" "zpool status" zpoolCmd)
              (run "t" "tailscale status" tailscaleCmd)
            ])
          ])
          (sub "q" "session" [
            (run "l" "lock" (noct "session lock; umbriel msg dpms-off"))
            (run "o" "logout" (noct "session logout"))
            (run "r" "reboot" (noct "session reboot"))
            (run "s" "shutdown" (noct "session shutdown"))
          ])
        ];
      };
  };
in {
  config = lib.mkIf osConfig.mySystem.wlrwk-umb.enable {
    packages = [
      pkgs.wlr-which-key
    ];

    xdg.config.files =
      menus
      |> lib.mapAttrs' (
        name: cfg:
          lib.nameValuePair "wlr-which-key/${name}.yaml" {
            source = yamlFormat.generate "${name}.yaml" cfg;
          }
      );
  };
}
