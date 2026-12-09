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

    # these sat in tag-gated directories and keep that gate until each declares its own option
    dirTags =
      {
        gaming = ["d2launcher" "dcss" "es-de" "eve" "godot" "heroic" "mangohud"];
        server = ["jellyfin" "media-stack" "navidrome" "transmission"];
      }
      |> lib.concatMapAttrs (tag: names: lib.genAttrs names (_: tag));

    featureImports = only:
      features.nixosModules
      |> lib.mapAttrsToList (
        name: path:
          if dirTags ? ${name}
          then only.imports {tags = [dirTags.${name}];} (only.files [path])
          else only.files [path]
      )
      |> lib.concatLists;

    # closed vocabulary so a typo in a host's tags or an `only` spec fails eval instead of silently skipping
    validTags = [
      "desktop"
      "dev"
      "gaming"
      "lab"
      "server"
    ];

    hostsRoot = ./hosts;

    mkOnly = import ./lib/only.nix lib validTags hostNames;

    readHost = name: let
      dir = hostsRoot + "/${name}";
      metaFile = dir + "/metadata.nix";
      meta =
        if builtins.pathExists metaFile
        then import metaFile
        else throw "host ${name}: no metadata.nix in hosts/${name}/ -- every host directory needs one declaring { system; hostId; tags; }";
      badTags = builtins.filter (t: !(builtins.elem t validTags)) (meta.tags or []);
      validHostId =
        builtins.isString (meta.hostId or null)
        && builtins.match "[0-9a-f]{8}" meta.hostId != null;
      modules = map (f: dir + "/${f}") (
        lib.attrNames (
          lib.filterAttrs (
            n: t: t == "regular" && lib.hasSuffix ".nix" n && n != "metadata.nix" && !(lib.hasPrefix "_" n)
          ) (builtins.readDir dir)
        )
      );
      variants = meta.variants or {};
      variantNames = lib.attrNames variants;
      badVariant =
        lib.findFirst (
          v: let
            x = variants.${v};
          in
            !(builtins.isAttrs x) || builtins.attrNames x != ["tags"] || !(builtins.isList x.tags)
        )
        null
        variantNames;
      badVariantTags = lib.subtractLists validTags (lib.concatMap (v: variants.${v}.tags) variantNames);
      variantClashes = lib.intersectLists (map (v: "${name}-${v}") variantNames) hostNames;
    in
      if !(meta ? system)
      then throw "host ${name}: metadata.nix must set `system` (e.g. \"x86_64-linux\")"
      else if !(meta ? tags)
      then throw "host ${name}: metadata.nix must set `tags` (use [ ] for none)"
      else if !(builtins.isList meta.tags)
      then throw "host ${name}: `tags` must be a list"
      else if badTags != []
      then throw "host ${name}: unknown tag(s) ${builtins.concatStringsSep ", " badTags}; valid tags are ${builtins.concatStringsSep ", " validTags}"
      else if !validHostId
      then throw "host ${name}: metadata.nix must set `hostId` to 8 lowercase hex characters, unique per machine -- generate one with: head -c4 /dev/urandom | od -A none -t x4"
      else if modules == []
      then throw "host ${name}: no modules beside metadata.nix -- a host needs at least its hardware config"
      else if !(builtins.isAttrs variants)
      then throw "host ${name}: `variants` must be an attrset like { vm = { tags = [ ... ]; }; }"
      else if badVariant != null
      then throw "host ${name}: variant ${badVariant} must be exactly { tags = [ ... ]; }"
      else if badVariantTags != []
      then throw "host ${name}: unknown tag(s) ${builtins.concatStringsSep ", " badVariantTags} in variants; valid tags are ${builtins.concatStringsSep ", " validTags}"
      else if variantClashes != []
      then throw "host ${name}: variant ${builtins.concatStringsSep ", " variantClashes} has the same name as a host directory"
      else {
        inherit (meta) system tags hostId;
        inherit modules variants;
      };

    hostNames = lib.attrNames (
      lib.filterAttrs (n: t: t == "directory" && !(lib.hasPrefix "_" n)) (builtins.readDir hostsRoot)
    );

    hosts = lib.genAttrs hostNames readHost;

    # derived so a host on a new architecture is checked without anyone remembering to widen `systems`
    hostSystems = lib.unique (lib.mapAttrsToList (_: h: h.system) hosts);

    # a variant is its parent plus extra tags under its own attr; it keeps the parent's name so hostName, hostId and `hosts` specs still match
    builds =
      lib.concatMapAttrs (
        name: h:
          {${name} = h // {inherit name;};}
          // lib.mapAttrs' (
            v: extra:
              lib.nameValuePair "${name}-${v}" (
                h
                // {
                  inherit name;
                  tags = lib.unique (h.tags ++ extra.tags);
                }
              )
          )
          h.variants
      )
      hosts;

    mkHost = attr: {
      name,
      system,
      hostId,
      tags,
      modules,
      ...
    }: let
      host = {inherit name tags system;};
      only = mkOnly host;
      # derived from the host's directory name so identity has one source of truth and a new host cannot silently inherit the default
      identity = {
        mySystem.hostName = name;
        networking.hostId = hostId;
        environment.variables.NH_ATTRP = "nixosConfigurations.${attr}";
      };
      # hosts on the same system share one instance; a system outside `systems` gets its own
      pkgs = pkgsBySystem.${system} or (mkPkgs system);
    in
      lib.nixosSystem {
        specialArgs = {inherit inputs host only;};
        modules =
          [inputs.nixpkgs.nixosModules.readOnlyPkgs]
          ++ featureImports only
          ++ lib.attrValues users.nixosModules
          ++ modules
          ++ [
            identity
            {
              nixpkgs.pkgs = pkgs;
              _module.args.sources = pkgs.weegsware.sources;
            }
          ];
      };

    nixosConfigurations = lib.mapAttrs mkHost builds;

    mkApp = name: pkg:
      lib.optionalAttrs (pkg.meta.mainProgram or null != null) {
        ${name} = {
          type = "app";
          program = lib.getExe pkg;
          meta.description = pkg.meta.description or name;
        };
      };
  in {
    inherit nixosConfigurations validTags;

    legacyPackages = pkgsBySystem;

    packages = weegswareBySystem;

    devShells = forSys (system: {
      default = import ./devshell.nix {pkgs = pkgsBySystem.${system};};
    });

    checks = lib.genAttrs hostSystems (
      system: let
        # only enforced here -- doing it in `hosts` would let one malformed host dir block every other host's build
        collisions = lib.filterAttrs (_: ns: builtins.length ns > 1) (
          lib.groupBy (n: hosts.${n}.hostId) (lib.attrNames hosts)
        );
        report = lib.concatStringsSep "; " (
          lib.mapAttrsToList (id: ns: "${id} shared by ${lib.concatStringsSep ", " ns}") collisions
        );
      in
        if collisions != {}
        then throw "duplicate hostId(s): ${report} -- every machine needs its own, ZFS uses it to refuse importing a pool owned by another host"
        else
          lib.mapAttrs (_: cfg: cfg.config.system.build.toplevel) (
            lib.filterAttrs (n: _: builds.${n}.system == system) nixosConfigurations
          )
    );

    apps = lib.mapAttrs (_: lib.concatMapAttrs mkApp) weegswareBySystem;
  };
}
