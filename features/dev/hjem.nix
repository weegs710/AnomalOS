{
  lib,
  osConfig,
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
  claudeLauncher = pkgs.writers.writeNuBin "claude-launcher" (builtins.readFile ./claude-launcher.nu);
in {
  config = lib.mkIf osConfig.mySystem.dev.enable {
    packages = with pkgs; [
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

    persist."/persist" = {
      directories = [
        ".claude"
        ".config/gh"
        ".local/share/direnv"
      ];
      files = [".claude.json"];
    };

    persist."/cache".directories = [".cargo"];
  };
}
