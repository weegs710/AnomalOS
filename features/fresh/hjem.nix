{
  lib,
  osConfig,
  pkgs,
  ...
}: let
  # the scroll margin is capped at H/2 in two passes and (H-1)/2 in a third, so scroll_offset 999 never settles on an even-height window
  fresh = pkgs.fresh-editor.overrideAttrs (old: {
    # 0.5.4 daemon clients never get the kitty keyboard push, so Ctrl+` and Ctrl+Shift chords arrive plain; upstream fixed it in 0.5.7 (#3618, #3640)
    patches =
      (old.patches or [])
      ++ [
        # a fixed store name keeps the gitignored *.patch suffix out of the repo without changing the derivation
        (builtins.path {
          path = ./daemon-keyboard-patch;
          name = "daemon-keyboard.patch";
        })
        # 0.5.4 has no copy-on-select setting, so a terminal pane's drag-selection is copied when the pointer is released
        (builtins.path {
          path = ./copy-on-select-patch;
          name = "copy-on-select.patch";
        })
        # 0.5.4 drops a buffer-based --wait entry whenever any popup hides, so open-file --wait never returns after typing
        (builtins.path {
          path = ./wait-tracking-patch;
          name = "wait-tracking.patch";
        })
      ];
    postPatch =
      (old.postPatch or "")
      + ''
        substituteInPlace crates/fresh-editor/src/view/viewport.rs \
          --replace-fail "self.scroll_offset.min(viewport_height / 2)" "self.scroll_offset.min(viewport_height.saturating_sub(1) / 2)" \
          --replace-fail "self.scroll_offset.min(viewport_lines / 2)" "self.scroll_offset.min(viewport_lines.saturating_sub(1) / 2)"
        # the status slot is flush against the scrollbar column, so a blank cell after it keeps the git markers off the bar
        substituteInPlace crates/fresh-editor/src/view/shell/file_explorer.rs \
          --replace-fail "if let Some((t, theme)) = &r.error {" "if r.trailing.is_some() { children.push(text(\" \")); } if let Some((t, theme)) = &r.error {" \
          --replace-fail "(17, 1, 1));" "(16, 1, 1));" \
          --replace-fail "(18, 1, 1));" "(17, 1, 1));" \
          --replace-fail "│  a-file         M│" "│  a-file        M │"
      '';
    # a flag on the command line makes a launch non-bare, so auto_attach and open_last_workspace never fire; check_for_updates is off in config.json
    postInstall = let
      flag = "  --add-flags \"--no-upgrade-check\" \\\n";
    in
      assert lib.hasInfix flag old.postInstall;
        lib.replaceStrings [flag] [""] old.postInstall
        # nixpkgs installs none of the hicolor icons upstream's debian package ships, so the bar has no icon to show
        + ''
          mkdir -p $out/share/icons
          cp -r $src/docs/icons/linux/hicolor $out/share/icons/
        '';
  });
  # EDITOR and VISUAL name it, so jj and git wait on a buffer in the orchestrator
  freshEdit =
    builtins.readFile ./fresh-edit.nu
    |> lib.replaceStrings ["@FRESH@"] [(lib.getExe fresh)]
    |> pkgs.writers.writeNuBin "fresh-edit";
in {
  config = lib.mkIf osConfig.mySystem.fresh.enable (lib.mkMerge [
    {
      packages = [
        # update pings and telemetry stay off through check_for_updates in config.json, not the nixpkgs wrapper flag
        fresh
        freshEdit
        # fresh resolves language servers and formatters from PATH, and marksman has no self-download here
        pkgs.nixd
        pkgs.alejandra
        pkgs.nufmt
        pkgs.prettier
        pkgs.typescript-language-server
        pkgs.vscode-langservers-extracted
        pkgs.marksman
      ];

      # the package ships no desktop entry, so mimeapps has nothing to name for text files
      xdg.data.files."applications/fresh.desktop".source = ./fresh.desktop;

      # copy-type so the settings UI can write back to it; pull edits into the repo with `fresh-s`
      xdg.config.files."fresh/config.json" = {
        source = ./config.json;
        type = "copy";
        clobber = false;
      };

      # sessions, recovery and terminal scrollback live in .local/share/fresh; persist so last_session restore survives the tmpfs reboot
      persist."/persist".directories = [
        ".config/fresh"
        ".local/share/fresh"
      ];
    }

    # config.json points at themes/noctalia.json, which noctalia renders from the current palette
    (lib.mkIf osConfig.mySystem.noctalia.enable {
      xdg.config.files."noctalia/fresh.toml".source = ./noctalia.toml;
      xdg.config.files."noctalia/templates/fresh.json".source = ./fresh-theme.json;
    })
  ]);
}
