{
  pkgs,
  lib,
  ...
}:
pkgs.rustPlatform.buildRustPackage {
  pname = "dmemcg-booster";
  version = "0.1.3";
  src = pkgs.fetchFromGitLab {
    domain = "gitlab.steamos.cloud";
    owner = "holo";
    repo = "dmemcg-booster";
    rev = "4305d7438ca81a5854fc1f62ead89eedd9fc0f0f";
    hash = "sha256-JDT+JKxgaETinIHiP0Pqb7fPNrvcI6AQu90nmoA/YuI=";
  };
  cargoLock.lockFile = ./dmemcg-booster-Cargo.lock;
  buildInputs = with pkgs; [
    dbus
    # runtime dep per upstream PKGBUILD, not linked by cargo
    libdrm
  ];
  nativeBuildInputs = [pkgs.pkg-config];
}
