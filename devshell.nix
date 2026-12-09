# Plain devshell (was a flake-parts perSystem). Enter with: nix-shell devshell.nix
# assemble's shared instance, so nix-shell and the flake devShell evaluate the same pkgs
{pkgs ? (import ./assemble.nix {}).legacyPackages.x86_64-linux}:
pkgs.mkShell {
  # wrapped nu so editor terminals loading this devshell keep atuin/zoxide/etc on PATH; bare pkgs.nushell shadows it and breaks the atuin hooks
  shellPackage = pkgs.weegsware.nushell;

  buildInputs = with pkgs; [
    basedpyright
    biome
    clippy
    dprint
    git
    marksman
    nil
    nixd
    alejandra
    nufmt
    nvfetcher
    weegsware.nushell
    pciutils
    ruff
    rust-analyzer
    rustfmt
    # tsserver resolves typescript from PATH at runtime, not bundled
    typescript
    typescript-language-server
    vscode-langservers-extracted
  ];
}
