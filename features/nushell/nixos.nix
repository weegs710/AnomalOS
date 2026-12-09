{...}: {
  programs.fish.enable = true;

  # fish forces the runtime man cache, which copies every man page into /var/cache/man on the 256M root tmpfs
  preservation.preserveAt."/cache".directories = [
    {
      directory = "/var/cache/man";
      user = "mandb";
      group = "mandb";
      mode = "0755";
    }
  ];
}
