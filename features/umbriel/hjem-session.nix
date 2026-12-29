{
  lib,
  osConfig,
  pkgs,
  ...
}: let
  effects = "${osConfig.programs.umbriel.package}/share/umbriel/effects";
  umbriel = lib.getExe osConfig.programs.umbriel.package;
  gameShaders =
    builtins.readFile ./game-shaders.nu
    |> lib.replaceStrings ["@UMBRIEL@"] [umbriel]
    |> pkgs.writers.writeNuBin "umbriel-game-shaders";
in
  lib.mkIf osConfig.programs.umbriel.enable {
    # Copied rather than symlinked because noctalia's umbriel template rewrites this file in place to add its [include].
    xdg.config.files."umbriel/config.toml" = {
      source = ./config.toml;
      type = "copy";
      # type=copy lands 444 from the store, and noctalia's template rewrites this file in place
      permissions = "0644";
    };

    # the effect presets ship inside the umbriel package, so their path is only known at build time
    xdg.config.files."umbriel/shaders.toml".source = pkgs.replaceVars ./shaders.toml {EFFECTS = effects;};

    # the umbriel-shaders plugin rewrites this, noct-s pulls it back
    xdg.config.files."umbriel/noctalia-shaders.toml" = {
      source = ./noctalia-shaders.toml;
      type = "copy";
      clobber = false;
      permissions = "0644";
    };

    # Not in the umbriel package, so shaders.toml reaches them relative to its own directory.
    xdg.config.files."umbriel/shaders/animation/slide-down/effect.toml".source =
      ./shaders/animation/slide-down/effect.toml;
    xdg.config.files."umbriel/shaders/animation/slide-down/shader.glsl".source =
      ./shaders/animation/slide-down/shader.glsl;

    # umbriel has no per-window rule for the cursor effect
    # See: https://github.com/noctalia-dev/umbriel/issues/671
    systemd.services.umbriel-game-shaders = {
      description = "Turn umbriel's cursor and border shaders off while a game is active";
      partOf = ["graphical-session.target"];
      after = ["graphical-session.target"];
      wantedBy = ["graphical-session.target"];
      # umbriel publishes the session environment after the target activates, so the unit does not inherit it
      environment.UMBRIEL_SOCKET = "%t/umbriel-wayland-0.sock";
      serviceConfig = {
        ExecStart = lib.getExe gameShaders;
        # a stop mid-game would otherwise leave the cursor shader off
        ExecStopPost = "-${umbriel} msg effect-cursor-reset";
        Restart = "always";
        RestartSec = 2;
      };
    };

    # umbriel resolves its includes at startup, and the umbriel-shaders plugin replaces its file by rename, which a file bind refuses
    persist."/persist".directories = [
      ".config/umbriel"
    ];
  }
