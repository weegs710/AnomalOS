{
  inputs,
  config,
  ...
}: {
  imports = [inputs.nix-shop.nixosModules.default];

  programs.shop = {
    clone = "/home/${config.mySystem.user.name}/repo/nixpkgs.git";
  };
}
