{pkgs, ...}: {
  packages = [
    pkgs.jujutsu
  ];

  persist."/persist".directories = [".config/jj"];

  xdg.config.files."git/config".source = ./git-config;
  xdg.config.files."jj/config.toml".source = ./jj-config.toml;
}
