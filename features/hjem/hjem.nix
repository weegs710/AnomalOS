{lib, ...}: let
  inherit (lib) mkOption types;
in {
  options = {
    # preservation and user tmpfiles are system options keyed by user name, so a home declares them here and features/hjem collects them
    persist = mkOption {
      type = types.attrsOf (types.submodule {
        options = {
          directories = mkOption {
            type = types.listOf types.anything;
            default = [];
          };
          files = mkOption {
            type = types.listOf types.anything;
            default = [];
          };
        };
      });
      default = {};
    };

    tmpfiles = mkOption {
      type = types.listOf types.str;
      default = [];
    };
  };
}
