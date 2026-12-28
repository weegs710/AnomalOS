{
  pkgs,
  inputs,
  ...
}: {
  # nixpkgs ships its own services.bootvine at 0.1.3; the pin is 0.1.4 and declares the same options
  disabledModules = ["services/system/bootvine.nix"];
  imports = [inputs.bootvine.nixosModules.default];

  # boot and shutdown show pending units and failures with their journal tail instead of scrolling lines
  services.bootvine = {
    enable = true;
    # palette slots, purple palette: 13 light-magenta is its purple accent, 9 light-red is its mError (#fd4663) for failures, 7 gray is done; no cyan, yellow or green
    settings.colors = {
      header.total-time = 13;
      stages = {
        finished-time = 7;
        failed-count = 9;
      };
      tree = {
        target = 13;
        current-stage = 13;
        reached-stage = 7;
        running-marker = 13;
        finished-marker = 7;
        failed-unit = 9;
      };
      timeline = {
        milestone = 13;
        finished = 7;
        failed = 9;
        running = 13;
      };
      failures = {
        title = 9;
        unit = 9;
      };
      footer = {
        done = 7;
        running = 13;
        failed = 9;
      };
      password = {
        frame = 13;
      };
    };
  };

  console.font = "${pkgs.terminus_font}/share/consolefonts/ter-v18n.psf.gz";

  system.nixos.label = "";

  services.zfs.autoScrub.enable = true;

  # crashes still get a journal entry and backtrace, but no core is kept on disk
  systemd.coredump.settings.Coredump.Storage = "none";

  boot = {
    kernelParams = ["quiet"];
    # kernel errors from before bootvine takes the console still reach the screen
    consoleLogLevel = 3;
    supportedFilesystems.ntfs = true;
    supportedFilesystems.exfat = true;
    zfs.forceImportRoot = false;
    loader = {
      systemd-boot = {
        enable = true;
        configurationLimit = 10;
        consoleMode = "max";
      };
      efi.canTouchEfiVariables = true;
    };
    kernelModules = ["tcp_bbr"];
    kernel.sysctl = {
      "net.core.default_qdisc" = "fq";
      "net.ipv4.tcp_congestion_control" = "bbr";
      "net.ipv4.conf.all.rp_filter" = 1;
      "net.ipv4.conf.default.rp_filter" = 1;
      "net.ipv4.conf.all.accept_redirects" = false;
      "net.ipv4.conf.default.accept_redirects" = false;
      "net.ipv4.conf.all.secure_redirects" = false;
      "net.ipv4.conf.default.secure_redirects" = false;
      "net.ipv6.conf.all.accept_redirects" = false;
      "net.ipv6.conf.default.accept_redirects" = false;
      "net.ipv4.conf.all.send_redirects" = false;
      "net.ipv4.tcp_syncookies" = true;
      "net.ipv4.tcp_rfc1337" = 1;
      "kernel.core_uses_pid" = true;
      "fs.suid_dumpable" = 0;
      "kernel.dmesg_restrict" = true;
      "kernel.kptr_restrict" = 2;
      "kernel.yama.ptrace_scope" = 1;
      "kernel.randomize_va_space" = 2;
    };
  };
}
