{
  lib,
  osConfig,
  pkgs,
  sources,
  ...
}: let
  # .NET FailFasts at startup when no ICU is present in the FHS rootfs
  evelens = pkgs.appimageTools.wrapType2 {
    inherit (sources.evelens) pname version src;
    extraPkgs = p: [p.icu];
  };

  # python-jose is unmaintained and carries an open auth-bypass CVE; pyfa only uses it to verify the RS256 SSO token
  # See: https://github.com/mpdavis/python-jose/issues/398
  pyfa = pkgs.pyfa.overridePythonAttrs (old: {
    dependencies =
      old.dependencies
      |> builtins.filter (p: (p.pname or "") != "python-jose")
      |> (ds: ds ++ [pkgs.python3Packages.pyjwt]);
    postPatch =
      (old.postPatch or "")
      + ''
        substituteInPlace service/esiAccess.py \
          --replace-fail "from jose import jwt" "import jwt" \
          --replace-fail "from jose.exceptions import ExpiredSignatureError, JWTError, JWTClaimsError" \
            "from jwt.exceptions import ExpiredSignatureError, InvalidTokenError as JWTError, InvalidIssuerError as JWTClaimsError" \
          --replace-fail "                jwk_set," "                jwt.PyJWK(jwk_set)," \
          --replace-fail 'algorithms=jwk_set["alg"],' 'algorithms=[jwk_set["alg"]],'
      '';
  });
in {
  config = lib.mkIf osConfig.mySystem.eve.enable {
    packages = [
      evelens
      pyfa
    ];

    # config.nu resolves the bare filename relative to itself, so this has to land beside it
    xdg.config.files."nushell/eve.nu".source = ./eve.nu;

    # ESI tokens and the cached SDE are runtime-written, so no module can own them declaratively
    persist."/persist".directories = [
      ".config/EveLens"
      ".pyfa"
    ];
  };
}
