# Better repl with preloaded config and libs.
# https://bmcgee.ie/posts/2023/01/nix-and-its-slow-feedback-loop/#how-you-should-use-the-repl
# Usage: nix repl --expr 'import ./repl.nix {}'
#   or:  nix repl --expr 'import ./repl.nix { host = "HX99G"; }'
{host ? "HX99G", ...}: let
  inputs = import ./.tack;
  inherit (inputs.nixpkgs) lib;
  hosts = (import ./assemble.nix {}).nixosConfigurations;
  c = hosts.${host}.config;

  # Build attrs for each host: <name> = config, <name>Opts = mySystem
  hostAttrs =
    hosts
    |> lib.concatMapAttrs (name: h: {
      ${name} = h.config;
      "${name}Opts" = h.config.mySystem;
    });
in
  hostAttrs
  // {
    inherit
      lib
      inputs
      host
      hosts
      c
      ;
    user = "weegs";

    # default host shortcuts
    inherit (hosts.${host}) pkgs;
    config = c;
    opts = c.mySystem;
  }
