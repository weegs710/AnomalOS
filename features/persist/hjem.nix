{pkgs, ...}: let
  showTmpfs = pkgs.writeShellScriptBin "show-tmpfs" ''
    echo "=== tmpfs usage ==="
    df -h /
    echo ""
    echo "=== Largest files on tmpfs ==="
    find / -maxdepth 4 \
      ! -path "/nix" ! -path "/nix/*" \
      ! -path "/persist" ! -path "/persist/*" \
      ! -path "/cache" ! -path "/cache/*" \
      ! -path "/tmp" ! -path "/tmp/*" \
      ! -path "/boot" ! -path "/boot/*" \
      ! -path "/mnt" ! -path "/mnt/*" \
      ! -path "/run" ! -path "/run/*" \
      ! -path "/sys" ! -path "/sys/*" \
      ! -path "/proc" ! -path "/proc/*" \
      ! -path "/dev" ! -path "/dev/*" \
      -type f -printf '%s %p\n' 2>/dev/null \
      | sort -rn | head -40 \
      | awk '{
          size = $1;
          if (size >= 1048576) printf "%7.1fM  %s\n", size/1048576, $2;
          else if (size >= 1024) printf "%7.1fK  %s\n", size/1024, $2;
          else printf "%8dB  %s\n", size, $2;
        }'
  '';
in {
  packages = [showTmpfs];
  persist."/cache".directories = [".cache"];
}
