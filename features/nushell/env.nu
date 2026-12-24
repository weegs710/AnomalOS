$env.SHELL = (^which nu | str trim)
$env.PAGER = "bat"
$env.MANPAGER = "sh -c 'col -bx | bat -l man -p'"

# Run directly without save/source pattern (Nushell-specific behavior)
oh-my-posh init nu --config ~/.config/oh-my-posh/config.json
source ~/.config/nushell/atuin-init.nu

$env.CARAPACE_BRIDGES = 'fish,bash,zsh'
$env.CARAPACE_CACHE = $'($env.HOME)/.cache/carapace'
$env.CARAPACE_MATCH = '^(?!docker$)' # Disable docker completions due to carapace bug with 'docker build -f <TAB>' See: https://github.com/nushell/nushell/issues/13201

# the prompt wears noctalia's live scheme: noctalia renders role -> hex here on every scheme change (see hjem.nix noctaliaRoles)
# each role lands in OMP_TRIG_<ROLE>; a missing or unreadable file clears them and the theme falls back to its triglavian reds
def --env _omp_palette_sync [] {
  let file = ($env.XDG_STATE_HOME? | default ($env.HOME | path join .local state) | path join oh-my-posh noctalia.json)
  let stamp = if ($file | path exists) { ls --long $file | get 0.modified } else { null }
  # one stat per prompt; the file is only read again when noctalia rewrites it
  if $stamp == ($env._OMP_PALETTE_STAMP? | default null) and $stamp != null { return }
  $env._OMP_PALETTE_STAMP = $stamp
  let roles = if $stamp == null { {} } else {
    try { open $file | transpose role hex | where hex =~ '^#[0-9a-fA-F]{6}$' | reduce --fold {} {|r, acc| $acc | upsert $"OMP_TRIG_($r.role | str uppercase)" $r.hex } } catch { {} }
  }
  let stale = ($env | columns | where {|k| ($k | str starts-with OMP_TRIG_) and ($k not-in ($roles | columns)) })
  if ($stale | is-not-empty) { hide-env ...$stale }
  load-env $roles
}

# appended, not merged: merge is shallow and would drop the pre_prompt hook atuin-init.nu added above
$env.config.hooks.pre_prompt = ($env.config.hooks.pre_prompt? | default []) ++ [
  { || _omp_palette_sync }
  { ||
    if (which direnv | is-empty) {
      return
    }
    direnv export json | from json | default {} | load-env
  }
]
