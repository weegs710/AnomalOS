# <thing>/{nixos,hjem,package}[-<variant>].nix and <thing>/config/ become attrsets keyed by thing; names starting with _ stay private
{lib}: root: let
  kinds = [
    "nixos"
    "hjem"
    "package"
  ];
  pattern = "(${lib.concatStringsSep "|" kinds})(-[a-z0-9-]+)?\\.nix";

  things =
    builtins.readDir root
    |> lib.filterAttrs (name: type: type == "directory" && !lib.hasPrefix "_" name);

  entries =
    things
    |> lib.mapAttrsToList (
      thing: _:
        builtins.readDir (root + "/${thing}")
        |> lib.filterAttrs (file: type: type == "regular" && builtins.match pattern file != null)
        |> lib.mapAttrsToList (
          file: _: let
            match = builtins.match pattern file;
            variant = builtins.elemAt match 1;
          in {
            kind = builtins.head match;
            name = thing + lib.optionalString (variant != null) variant;
            path = root + "/${thing}/${file}";
          }
        )
    )
    |> lib.concatLists;

  collect = kind:
    entries
    |> lib.filter (entry: entry.kind == kind)
    |> map (entry: lib.nameValuePair entry.name entry.path)
    |> lib.listToAttrs;
in {
  nixosModules = collect "nixos";
  hjemModules = collect "hjem";
  packages = collect "package";
  configPaths =
    things
    |> lib.filterAttrs (thing: _: builtins.pathExists (root + "/${thing}/config"))
    |> lib.mapAttrs (thing: _: root + "/${thing}/config");
}
