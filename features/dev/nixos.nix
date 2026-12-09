{
  config,
  lib,
  pkgs,
  ...
}: let
  # installed at build time: an eval-time readFile of the src is an IFD, and evaltime (no substituters) cannot fetch it after a bump
  ns = pkgs.runCommand "ns" {nativeBuildInputs = [pkgs.makeWrapper];} ''
    install -Dm755 ${pkgs.nix-search-tv.src}/nixpkgs.sh $out/bin/ns
    patchShebangs $out/bin/ns
    wrapProgram $out/bin/ns --prefix PATH : ${lib.makeBinPath [pkgs.nix-search-tv]}
  '';
  dprintConfig = pkgs.writeText "dprint.json" (
    builtins.toJSON {
      "markdown" = {};
      "plugins" = ["file://${pkgs.dprint-plugins.dprint-plugin-markdown}/plugin.wasm"];
      "includes" = ["**/*.md"];
    }
  );
  dprintmd = pkgs.writeShellApplication {
    name = "dprintmd";
    runtimeInputs = [pkgs.dprint];
    # config baked into store -- no per-project dprint.json needed
    text = ''exec dprint fmt --config "${dprintConfig}" --allow-no-files "$@"'';
  };
  claudeLauncher = pkgs.writeScriptBin "claude-launcher" ''
    #!/usr/bin/env nu

    def main [project_name?: string] {
      let projects_dir = $"($env.HOME)/claude-projects/projects"

      if ($project_name | is-empty) {
        print "Usage: ccl <project-name>"
        print ""
        print "Available projects:"
        try {
          ls $projects_dir | get name | each { |it| print ($it | path basename) }
        } catch {
          print "No projects found"
        }
        exit 1
      }

      let project_dir = $"($projects_dir)/($project_name)"

      if not ($project_dir | path exists) {
        print $"Error: Project '($project_name)' not found in ($projects_dir)"
        exit 1
      }

      cd $project_dir
      ^claude
    }
  '';
in
  # gated so a host without the dev tag skips this bundle instead of carrying the toolchain
  {
    options.mySystem.dev.enable = lib.mkEnableOption "dev";
    config = lib.mkIf config.mySystem.dev.enable {
      programs = {
        tmux.enable = true;
        wireshark = {
          enable = true;
          package = pkgs.wireshark;
        };
        direnv = {
          enable = true;
          silent = true;
          direnvrcExtra = ''
            warn_timeout=0
            hide_env_diff=true
          '';
        };
      };

      users.users.${config.mySystem.user.name}.packages = with pkgs; [
        cargo
        clippy
        gh
        hyperfine
        jq
        nodejs
        python3
        ripgrep
        rust-analyzer
        rustc
        rustfmt
        dprintmd
        typescript
        claude-code
        claudeLauncher
        ns
      ];

      environment.shellAliases = {
        ccl = "claude-launcher";
      };

      preservation.preserveAt."/persist".users.${config.mySystem.user.name} = {
        directories = [
          ".claude"
          ".config/gh"
          ".local/share/direnv"
        ];
        files = [".claude.json"];
      };

      preservation.preserveAt."/cache".users.${config.mySystem.user.name}.directories = [".cargo"];
    };
  }
