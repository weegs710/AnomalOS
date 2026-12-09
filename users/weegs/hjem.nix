{
  persist."/persist".directories = [
    # top-level home dirs
    ".ssh"
    "cloud"
    "Documents"
    "Downloads"
    "Music"
    "Pictures"
    "Videos"
    "Desktop"
    "repo"
    "homebrew"
    "claude-projects"
    # XDG / desktop cross-cutting (no single owning module)
    ".config/glib-2.0"
    ".config/Electron"
    ".config/environment.d"
    ".config/systemd"
    ".config/QtProject"
    ".config/age"
    # .local/share -- general (no specific module)
    ".local/share/applications"
    ".local/share/desktop-directories"
    ".local/share/icons"
    ".local/share/mime"
    ".local/share/pki"
    ".local/share/vulkan"
    ".local/share/systemd"
    ".local/share/nix"
    ".local/share/Trash"
    ".local/share/Larian Studios"
    ".local/share/Paradox Interactive"
    # .local/state -- general
    ".local/state/nix"
    ".local/state/Larian Studios"
  ];
}
