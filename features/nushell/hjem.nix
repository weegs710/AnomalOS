{
  lib,
  osConfig,
  pkgs,
  ...
}: let
  nushellPlugins = with pkgs.nushellPlugins; [
    formats
    gstat
    query
    skim
  ];

  # Pre-generate plugin registry so plugins are available without manual `plugin add`
  pluginRegistry = pkgs.runCommand "nu-plugin-registry" {} ''
    mkdir -p "$out"
    ${lib.getExe pkgs.nushell} \
      --plugin-config "$out/plugin.msgpackz" \
      --commands '${nushellPlugins |> map (p: "plugin add ${lib.getExe p}") |> lib.concatStringsSep "; "}'
  '';

  # atuin init tries to create ~/.config/atuin/ -- give it a writable HOME inside the sandbox
  atuin-init = pkgs.runCommand "atuin-init" {HOME = "/tmp";} ''
    mkdir -p "$out"
    ${lib.getExe pkgs.atuin} init nu > "$out/init.nu"
    # atuin names both of its keybindings "atuin", which nushell warns on as a duplicate
    sed -i '0,/name: atuin/s//name: atuin_search/' "$out/init.nu"
    sed -i 's/name: atuin$/name: atuin_up/' "$out/init.nu"
  '';

  # Triglavian fallback palette: what the prompt wears when noctalia hasn't published a scheme
  colors = {
    blaze = "ff2a22"; # prow glow: emblem, path plate, hottest timer
    ember = "c5141e";
    blood = "a01018";
    wound = "7a1f26"; # first, dimmest chevron
    clot = "5a1218"; # cold timer plate
    hull = "422328"; # plate body, 1a0e10 lightened 12 like noctaliaRoles.hull
    void = "060404"; # text on lit plates
    silver = "c6ccd5"; # root and failure plates
    text = "e8ecf1";
    muted = "aeb3bd";
    pale = "ff6b7a"; # unstaged changes
  };

  # the same roles as noctalia template expressions; noctalia renders them to a json the prompt reads on every prompt
  # Triglavian.json maps onto the fallback above role for role, so that scheme looks the same with or without noctalia
  noctaliaRoles = {
    blaze = "{{colors.primary.default.hex}}";
    ember = "{{colors.primary.default.hex | darken 14 | desaturate 18}}";
    blood = "{{colors.primary.default.hex | darken 22 | desaturate 18}}";
    wound = "{{colors.outline_variant.default.hex}}";
    clot = "{{colors.primary.default.hex | darken 36 | desaturate 35}}";
    # lightened so the plate stands off a pure-black terminal
    hull = "{{colors.surface_container.default.hex | lighten 12}}";
    void = "{{colors.on_primary.default.hex}}";
    silver = "{{colors.secondary.default.hex}}";
    text = "{{colors.on_surface.default.hex}}";
    muted = "{{colors.on_surface_variant.default.hex}}";
    pale = "{{colors.error.default.hex}}";
  };

  # env.nu loads noctalia's render into OMP_TRIG_<ROLE> before each prompt; unset falls back to the hex above
  palette = assert lib.assertMsg (lib.attrNames colors == lib.attrNames noctaliaRoles) "nushell prompt: colors and noctaliaRoles must name the same roles";
    lib.mapAttrs (role: hex: let
      var = ".Env.OMP_TRIG_${lib.toUpper role}";
    in "{{ if ${var} }}{{ ${var} }}{{ else }}#${hex}{{ end }}")
    colors;

  # glyphs, named so the theme below reads
  g = {
    emblem = "󰫥"; # three arms around an empty centre
    threat = "󰔶";
    triangleOutline = "󰔷";
    chevron = "";
    spineRight = "";
    spineLeft = "";
    flameRight = "";
    flameLeft = "";
    branch = "";
    ahead = "";
    behind = "";
    hourglass = "";
  };

  # three chevrons, dimmest first: the trail every prompt leaves
  trail = "<p:wound>${g.chevron}</><p:ember>${g.chevron}</><p:blaze>${g.chevron}</>";
  here = "{{ if eq .PWD \"~\" }}~{{ else }}{{ .Folder }}{{ end }}";

  # the disintegrator spools up: the longer the last command held, the hotter its plate
  heat = "{{ if ge .Ms 180000 }}p:blaze{{ else if ge .Ms 30000 }}p:ember{{ else if ge .Ms 3000 }}p:blood{{ end }}";

  # kept as a nix attrset, not an extracted json: the palette interpolates from the shared `colors` set above instead of being hardcoded hex
  ompConfig = builtins.toJSON {
    "$schema" = "https://raw.githubusercontent.com/JanDeDobbeleer/oh-my-posh/main/themes/schema.json";
    "version" = 4;
    "final_space" = true;
    "console_title_template" = "{{ if .Root }}root @ {{ end }}{{ .Shell }} in {{ .Folder }}";
    inherit palette;
    "blocks" = [
      # line 1, left: emblem, path, vcs, on spined plates
      {
        "type" = "prompt";
        "alignment" = "left";
        "segments" = [
          {
            "type" = "text";
            "style" = "diamond";
            "leading_diamond" = g.flameLeft;
            "background" = "p:hull";
            "foreground" = "p:blaze";
            "background_templates" = ["{{ if .Root }}p:silver{{ end }}"];
            "foreground_templates" = ["{{ if .Root }}p:blood{{ end }}"];
            "template" = " ${g.emblem} {{ if .Root }}<b>ROOT</b>{{ else }}{{ .HostName }}{{ end }} ";
          }

          # each folder is its own plate, brightest where you are, stepping down through ember and blood behind it;
          # every join is a spined edge: the left plate's colour grows into the right one
          {
            "type" = "path";
            "style" = "plain";
            "options" = {
              "style" = "agnoster_short";
              "max_depth" = 3;
              "home_icon" = "~";
              "folder_separator_icon" = "/";
            };
            "template" = lib.concatStrings [
              "{{ $parts := splitList \"/\" .Path | compact }}{{ if not $parts }}{{ $parts = list \"/\" }}{{ end }}"
              "{{ $n := len $parts }}{{ $shades := list \"p:blaze\" \"p:ember\" \"p:blood\" }}"
              "{{ $prev := ternary \"p:silver\" \"p:hull\" .Root }}"
              "{{ range $i, $p := $parts }}{{ $s := index $shades (mod (sub (sub $n 1) $i) 3) }}"
              "<{{ $prev }},{{ $s }}>${g.spineRight}</><p:void,{{ $s }}> <b>{{ $p }}</b> </>{{ $prev = $s }}{{ end }}"
              # a vcs plate takes the last join; with none, the last plate spines out into the terminal
              "{{ if or (.Segments.Contains \"Git\") (.Segments.Contains \"Jujutsu\") }}<{{ $prev }},p:hull>${g.spineRight}</>"
              "{{ else }}<{{ $prev }},transparent>${g.spineRight}</>{{ end }}"
            ];
          }

          {
            "type" = "git";
            "style" = "plain";
            "background" = "p:hull";
            "foreground" = "p:blaze";
            "options" = {
              "branch_icon" = "${g.branch} ";
              "disable_with_jj" = true;
            };
            "template" = lib.concatStrings [
              " {{ .HEAD }}"
              "{{ if gt .Ahead 0 }} ${g.ahead}{{ .Ahead }}{{ end }}"
              "{{ if gt .Behind 0 }} ${g.behind}{{ .Behind }}{{ end }}"
              "{{ if .Working.Changed }}<p:pale> {{ .Working.String }}</>{{ end }}"
              "{{ if .Staging.Changed }}<p:silver> ${g.triangleOutline} {{ .Staging.String }}</>{{ end }}"
              " <p:hull,transparent>${g.spineRight}</>"
            ];
          }

          {
            "type" = "jujutsu";
            "style" = "plain";
            "background" = "p:hull";
            "foreground" = "p:blaze";
            "options" = {
              "ignore_working_copy" = false;
            };
            "template" = " jj {{ if .ClosestBookmarks }}{{ .ClosestBookmarks }}{{ else }}{{ .ChangeID }}{{ end }}{{ if .Working.Changed }}<p:pale> {{ .Working.String }}</>{{ end }} <p:hull,transparent>${g.spineRight}</>";
          }
        ];
      }

      # line 1, right: how long the last command held, and the clock
      {
        "type" = "prompt";
        "alignment" = "right";
        # in a narrow window drop these rather than wrap them onto their own line
        "overflow" = "hide";
        "segments" = [
          {
            "type" = "executiontime";
            "style" = "diamond";
            "leading_diamond" = g.spineLeft;
            "trailing_diamond" = g.flameRight;
            "background" = "p:clot";
            "foreground" = "p:silver";
            "background_templates" = [heat];
            "foreground_templates" = ["{{ if ge .Ms 180000 }}p:void{{ end }}"];
            "options" = {
              "style" = "austin";
              "threshold" = 500;
            };
            "template" = " ${g.hourglass} {{ .FormattedMs }} ";
          }

          {
            "type" = "time";
            "style" = "diamond";
            "leading_diamond" = g.spineLeft;
            "trailing_diamond" = g.flameRight;
            "background" = "p:hull";
            "foreground" = "p:silver";
            "template" = " {{ .CurrentDate | date \"15:04\" }} ";
          }
        ];
      }

      # line 2: the trail, or a threat plate with the exit code
      {
        "type" = "prompt";
        "alignment" = "left";
        "newline" = true;
        "segments" = [
          {
            "type" = "status";
            "style" = "plain";
            "foreground" = "p:blaze";
            "options" = {
              "always_enabled" = true;
            };
            "template" = "{{ if gt .Code 0 }}<p:blood,p:silver> <b>${g.threat} {{ .Code }}</b> </><p:silver,transparent>${g.spineRight}</>{{ else }}${trail}{{ end }}";
          }
        ];
      }
    ];

    # scrollback keeps the trail and the folder
    "transient_prompt" = {
      "background" = "transparent";
      "foreground" = "p:muted";
      "template" = "${trail} ${here} ";
    };
    "secondary_prompt" = {
      "background" = "transparent";
      "foreground" = "p:ember";
      "template" = "  ${g.chevron} ";
    };
  };
in {
  packages = [
    pkgs.atuin
    pkgs.fzf
    pkgs.oh-my-posh
    pkgs.tldr
    pkgs.zoxide
    pkgs.weegsware.nushell
  ];

  xdg.config.files =
    {
      "oh-my-posh/config.json".text = ompConfig;

      "nushell/plugin.msgpackz".source = "${pluginRegistry}/plugin.msgpackz";
      "nushell/atuin-init.nu".source = "${atuin-init}/init.nu";

      "nushell/env.nu".source = ./env.nu;

      "nushell/config.nu".text = builtins.readFile ./config.nu + osConfig.mySystem.nushell.extraConfig;

      # Empty by design - all initialization in env.nu for consistency
      "nushell/login.nu".text = "";
    }
    // lib.optionalAttrs osConfig.mySystem.noctalia.enable {
      # noctalia renders the prompt's palette on every scheme change; env.nu picks it up on the next prompt
      "noctalia/oh-my-posh.toml".text = ''
        [theme.templates.user.oh_my_posh]
        input_path  = "$XDG_CONFIG_HOME/noctalia/templates/oh-my-posh.json"
        output_path = "$XDG_STATE_HOME/oh-my-posh/noctalia.json"
      '';
      "noctalia/templates/oh-my-posh.json".text = builtins.toJSON noctaliaRoles;
    };

  persist."/persist".directories = [
    ".config/nushell"
    ".config/atuin"
    ".config/carapace"
    ".local/share/atuin"
    ".local/share/nushell"
    ".local/share/zoxide"
    # noctalia only rewrites the palette when the scheme changes, so the last render has to survive a reboot
    ".local/state/oh-my-posh"
  ];
}
