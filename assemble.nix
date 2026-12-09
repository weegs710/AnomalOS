{sprinkles ? import ./lib/sprinkles.nix, ...} @ overrides:
sprinkles.new {
  inherit overrides;
  sources.tack = import ./.tack;
  inputs = {tack}: {inherit tack;};
  outputs = {tack}: let
    inputs = tack;
    inherit (inputs.nixpkgs) lib;

    systems = ["x86_64-linux"];
    forSys = lib.genAttrs systems;

    loadThings = import ./lib/loadThings.nix {inherit lib;};
    features = loadThings ./features;
    presets = loadThings ./presets;
    users = loadThings ./users;

    weegswareOverlay = final: _: {
      weegsware = lib.makeScope (extra: final.newScope ({inherit inputs;} // extra)) (
        self:
          {sources = self.callPackage ./_sources/generated.nix {};}
          // lib.mapAttrs (_: f: self.callPackage f {}) features.packages
      );
    };

    mkPkgs = system:
      import inputs.nixpkgs {
        inherit system;
        config.allowUnfree = true;
        overlays = [weegswareOverlay];
      };

    # one instance per system, shared by every host, packages, devShells and apps
    pkgsBySystem = forSys mkPkgs;

    weegswareBySystem = forSys (system: lib.mapAttrs (name: _: pkgsBySystem.${system}.weegsware.${name}) features.packages);

    hostsRoot = ./hosts;

    readHost = name: let
      dir = hostsRoot + "/${name}";
      metaFile = dir + "/metadata.nix";
      meta =
        if builtins.pathExists metaFile
        then import metaFile
        else throw "host ${name}: no metadata.nix in hosts/${name}/ -- every host directory needs one declaring { system; hostId; }";
      validHostId =
        builtins.isString (meta.hostId or null)
        && builtins.match "[0-9a-f]{8}" meta.hostId != null;
      modules =
        builtins.readDir dir
        |> lib.filterAttrs (n: t: t == "regular" && lib.hasSuffix ".nix" n && n != "metadata.nix" && !(lib.hasPrefix "_" n))
        |> lib.attrNames
        |> map (f: dir + "/${f}");
    in
      if !(meta ? system)
      then throw "host ${name}: metadata.nix must set `system` (e.g. \"x86_64-linux\")"
      else if !validHostId
      then throw "host ${name}: metadata.nix must set `hostId` to 8 lowercase hex characters, unique per machine -- generate one with: head -c4 /dev/urandom | od -A none -t x4"
      else if modules == []
      then throw "host ${name}: no modules beside metadata.nix -- a host needs at least its hardware config"
      else {
        inherit (meta) system hostId;
        inherit modules;
      };

    hostNames =
      builtins.readDir hostsRoot
      |> lib.filterAttrs (n: t: t == "directory" && !(lib.hasPrefix "_" n))
      |> lib.attrNames;

    hosts = lib.genAttrs hostNames readHost;

    # derived so a host on a new architecture is checked without anyone remembering to widen `systems`
    hostSystems = hosts |> lib.mapAttrsToList (_: h: h.system) |> lib.unique;

    mkHost = name: {
      system,
      hostId,
      modules,
    }: let
      # derived from the host's directory name so identity has one source of truth and a new host cannot silently inherit the default
      identity = {
        mySystem.hostName = name;
        networking.hostId = hostId;
        environment.variables.NH_ATTRP = "nixosConfigurations.${name}";
      };
      # hosts on the same system share one instance; a system outside `systems` gets its own
      pkgs = pkgsBySystem.${system} or (mkPkgs system);
    in
      lib.nixosSystem {
        specialArgs = {inherit inputs;};
        modules =
          [inputs.nixpkgs.nixosModules.readOnlyPkgs]
          ++ lib.attrValues features.nixosModules
          ++ lib.attrValues presets.nixosModules
          ++ lib.attrValues users.nixosModules
          ++ modules
          ++ [
            identity
            {
              nixpkgs.pkgs = pkgs;
              _module.args.sources = pkgs.weegsware.sources;
              hjem.extraModules = lib.attrValues features.hjemModules;
            }
          ];
      };

    nixosConfigurations = lib.mapAttrs mkHost hosts;

    mkApp = name: pkg:
      lib.optionalAttrs (pkg.meta.mainProgram or null != null) {
        ${name} = {
          type = "app";
          program = lib.getExe pkg;
          meta.description = pkg.meta.description or name;
        };
      };
  in {
    inherit nixosConfigurations;

    legacyPackages = pkgsBySystem;

    packages = weegswareBySystem;

    devShells = forSys (system: {
      default = import ./devshell.nix {pkgs = pkgsBySystem.${system};};
    });

    checks = lib.genAttrs hostSystems (
      system: let
        # only enforced here -- doing it in `hosts` would let one malformed host dir block every other host's build
        collisions =
          lib.attrNames hosts
          |> lib.groupBy (n: hosts.${n}.hostId)
          |> lib.filterAttrs (_: ns: builtins.length ns > 1);
        report =
          collisions
          |> lib.mapAttrsToList (id: ns: "${id} shared by ${lib.concatStringsSep ", " ns}")
          |> lib.concatStringsSep "; ";
      in
        if collisions != {}
        then throw "duplicate hostId(s): ${report} -- every machine needs its own, ZFS uses it to refuse importing a pool owned by another host"
        else
          nixosConfigurations
          |> lib.filterAttrs (n: _: hosts.${n}.system == system)
          |> lib.mapAttrs (_: cfg: cfg.config.system.build.toplevel)
    );

    apps = lib.mapAttrs (_: lib.concatMapAttrs mkApp) weegswareBySystem;
  };
}
