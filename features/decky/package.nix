{
  pkgs,
  inputs,
  ...
}:
pkgs.callPackage "${inputs.jovian}/pkgs/decky-loader/stable.nix" {}
