{
  config,
  inputs,
  lib,
  pkgs,
  only,
  ...
}: let
  username = config.mySystem.user.name;
  umbrielBin = "${config.programs.umbriel.package}/bin/umbriel";
  zedIcons = pkgs.writers.writeNuBin "zed-icons" (builtins.readFile ./zed-icons.nu);

  theme = (builtins.fromTOML (builtins.readFile ./config.toml)).theme;
  terminal = (lib.importJSON ./palettes/${theme.custom_palette}.json).dark.terminal;
  ansi = [
    "black"
    "red"
    "green"
    "yellow"
    "blue"
    "magenta"
    "cyan"
    "white"
  ];
  hex = lib.removePrefix "#";
in
  only.gate {tags = ["desktop"];} {
    hjem.extraModules = [inputs.noctalia.hjemModules.default];

    nix.settings = {
      substituters = ["https://noctalia.cachix.org"];
      trusted-public-keys = ["noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="];
    };

    # the VT background is slot 0, so it takes kitty's background (pure black under pure_black_dark) to match the terminal
    console.colors =
      [
        (
          if theme.pure_black_dark
          then "000000"
          else hex terminal.background
        )
      ]
      ++ map (c: hex terminal.normal.${c}) (lib.tail ansi)
      ++ map (c: hex terminal.bright.${c}) ansi;

    environment.sessionVariables = {
      QT_QPA_PLATFORMTHEME = "qt6ct";
    };

    # noctalia writes runtime state + git-cloned plugin/palette caches here; persist it so the tmpfs root reboot doesn't re-clone every boot
    preservation.preserveAt."/persist".users.${username}.directories = [
      ".config/qt6ct"
      ".local/share/wallpapers"
      ".local/state/noctalia"
    ];

    hjem.users.${username} = {
      programs.noctalia = {
        enable = true;
        systemd.enable = true;
        package = inputs.noctalia.packages.${pkgs.stdenv.hostPlatform.system}.default;
      };

      # umbriel publishes the session environment after graphical-session.target activates, so the unit inherits none of it
      systemd.services.noctalia.environment.UMBRIEL_SOCKET = "%t/umbriel-wayland-0.sock";

      # settings left empty so config.toml stays a standalone first-class file (copied, not nix-generated); v5 hot-reloads it via inotify
      xdg.config.files."noctalia/config.toml" = {
        source = ./config.toml;
        type = "copy";
        clobber = false;
      };

      # the umbriel-shaders plugin rewrites its selection, noct-s pulls it back
      xdg.state.files."noctalia/plugins/data/barrulus/umbriel-shaders/selection.json" = {
        source = ./umbriel-shaders-selection.json;
        type = "copy";
        clobber = false;
        permissions = "0644";
      };

      # hooks are read from any *.toml here, so they stay out of the config.toml noctalia writes back to
      xdg.config.files."noctalia/hooks.toml".text = lib.replaceStrings ["@UMBRIEL@"] [umbrielBin] (
        builtins.readFile ./hooks.toml
      );

      # user templates load from any *.toml here, same as hooks; the hook needs the script's store path
      xdg.config.files."noctalia/zed-icons.toml".text =
        lib.replaceStrings
        ["@ZED_ICONS@"]
        [
          "${zedIcons}/bin/zed-icons"
        ]
        (builtins.readFile ./zed-icons.toml);
      xdg.config.files."noctalia/templates/zed-icon-colors.json".source =
        ./templates/zed-icon-colors.json;
      xdg.config.files."noctalia/claude-code.toml".source = ./claude-code.toml;
      xdg.config.files."noctalia/templates/claude-code.json".source = ./templates/claude-code.json;
      xdg.config.files."noctalia/discord.toml".source = ./discord.toml;
      xdg.config.files."noctalia/templates/discord-material.css".source =
        ./templates/discord-material.css;

      # qt6ct ships no config; without an icon theme Qt resolves named icons to the missing-icon checker
      xdg.config.files."qt6ct/qt6ct.conf".source = ./qt6ct.conf;

      xdg.config.files."noctalia/palettes/Twilight.json".source = ./palettes/Twilight.json;
      xdg.config.files."noctalia/palettes/Plasm.json".source = ./palettes/Plasm.json;
      xdg.config.files."noctalia/palettes/Great-Below.json".source = ./palettes/Great-Below.json;
      xdg.config.files."noctalia/palettes/Cold-Wind.json".source = ./palettes/Cold-Wind.json;
      xdg.config.files."noctalia/palettes/Cymagentan.json".source = ./palettes/Cymagentan.json;
      xdg.config.files."noctalia/palettes/alliance-tournament-xxi-48-vib.json".source =
        ./palettes/alliance-tournament-xxi-48-vib.json;
      xdg.config.files."noctalia/palettes/Triglavian.json".source = ./palettes/Triglavian.json;
    };
  }
