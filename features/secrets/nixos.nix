{inputs, ...}: {
  imports = [inputs.agenix.nixosModules.default];

  # Bind mount is removed during activation on tmpfs root; read key from persist directly.
  age.identityPaths = ["/persist/etc/age/host.key"];

  age.secrets.tailscale-authkey = {
    file = ../../secrets/tailscale-authkey.age;
  };

  age.secrets.disroot-xmpp-password = {
    file = ../../secrets/disroot-xmpp-password.age;
  };

  age.secrets.github-token = {
    file = ../../secrets/github-token.age;
  };
}
