{
  config,
  lib,
  pkgs,
  ...
}: let
  homes = lib.filterAttrs (_: home: home.enable) config.hjem.users;

  gajimBootstrap = pkgs.writers.writeNuBin "gajim-bootstrap" (builtins.readFile ./bootstrap.nu);
in {
  options.mySystem.gajim.enable = lib.mkEnableOption "gajim";
  config = lib.mkIf config.mySystem.gajim.enable {
    # kept as a nix attrset, not an extracted json: the attrset is the source, json would just be its generated output
    environment.etc."gajim/app-overrides.json".text = builtins.toJSON {
      use_keyring = false;
    };

    # activation runs as root, so each home gets its own data dir, ownership and account bootstrap here
    system.activationScripts.gajim-setup = lib.stringAfter ["agenix"] (
      lib.concatStrings (
        lib.mapAttrsToList (name: home: ''
          data_dir="/persist${home.directory}/.local/share/gajim"
          mkdir -p "$data_dir"
          chown ${name}: "$data_dir"
          chmod 700 "$data_dir"
          ${lib.getExe gajimBootstrap} "$data_dir" ${config.age.secrets.disroot-xmpp-password.path}
          chown ${name}: "$data_dir/settings.db" 2>/dev/null || true
        '')
        homes
      )
    );
  };
}
