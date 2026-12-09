{
  config,
  lib,
  pkgs,
  ...
}: let
  username = config.mySystem.user.name;

  # livekit-libwebrtc lists dev first, so zed's RPATH names the dev output and drags its 198 MiB of headers into the closure
  zedEditor =
    pkgs.runCommand pkgs.zed-editor.name
    {
      nativeBuildInputs = [
        pkgs.patchelf
        pkgs.makeBinaryWrapper
      ];
      disallowedReferences = [
        pkgs.livekit-libwebrtc.dev
        pkgs.zed-editor
      ];
      inherit (pkgs.zed-editor) meta;
    }
    ''
      cp -r ${pkgs.zed-editor} $out
      chmod -R u+w $out
      bin=$out/libexec/.zed-editor-wrapped
      patchelf --set-rpath "$(patchelf --print-rpath $bin | sed 's|${pkgs.livekit-libwebrtc.dev}/lib|${pkgs.livekit-libwebrtc.out}/lib|')" $bin
      rm $out/libexec/zed-editor
      makeWrapper $bin $out/libexec/zed-editor --inherit-argv0 --suffix PATH : ${
        lib.makeBinPath [
          pkgs.nodejs
          pkgs.bubblewrap
        ]
      }
    '';
in {
  options.mySystem.zed.enable = lib.mkEnableOption "zed";
  config = lib.mkIf config.mySystem.zed.enable {
    users.users.${username}.packages = [
      zedEditor
      # zed resolves servers/formatters from PATH (which() lookup); nu LSP is nushell itself, marksman self-downloads via its extension
      pkgs.nixd
      pkgs.alejandra
      pkgs.nufmt
      pkgs.prettier
      pkgs.typescript-language-server
      pkgs.vscode-langservers-extracted
    ];

    # copy-type so zed can rewrite it at runtime; gui edits get pulled back with `zed-s`
    hjem.users.${username}.xdg.config.files."zed/settings.json" = {
      source = ./settings.json;
      type = "copy";
      clobber = false;
    };

    # grammar/adapter wasm + the marksman binary are fetched once into .local/share/zed; persist so the tmpfs reboot doesn't re-download every boot
    preservation.preserveAt."/persist".users.${username}.directories = [
      ".config/zed"
      ".local/share/zed"
    ];
  };
}
