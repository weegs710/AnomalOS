{
  pkgs,
  inputs,
  ...
}: {
  packages = [
    # the flake's packages output evaluates its own nixpkgs instance
    (pkgs.callPackage "${inputs.agenix}/pkgs/agenix.nix" {})
    # age finds plugins on PATH; this one holds the yubikey-bound identity for editing secrets
    pkgs.age-plugin-fido2-hmac
    pkgs.age
  ];
}
