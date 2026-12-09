{inputs, ...}: {
  imports = [inputs.hjem.nixosModules.default];
  hjem.clobberByDefault = true;
}
