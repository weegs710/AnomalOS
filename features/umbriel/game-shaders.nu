# these draw their own windows on GAMES but are desktop apps
const launchers = [steam heroic es-de]

def in-steam-game [pid: int]: nothing -> bool {
  # steam gives each game its own scope, and the client itself runs outside of them
  try { open --raw $"/proc/($pid)/cgroup" | str contains "/app-steam-app" } catch { false }
}

def is-game [window: record, workspace: string]: nothing -> bool {
  if (in-steam-game $window.pid) { return true }
  if $window.app_id in $launchers { return false }
  $window.fullscreen or $window.windowed_fullscreen or $workspace == "GAMES"
}

def current-window [windows: list<any>, workspaces: list<any>]: nothing -> any {
  let active = $windows | where active
  if ($active | is-not-empty) { return ($active | first) }
  # an open menu or panel deactivates every window, so the workspace's own focus tells it apart from an empty desktop
  let here = $workspaces | where focused | get id
  $windows | where { $in.focused and $in.workspace in $here } | get --optional 0
}

def main [] {
  mut state: any = {windows: null, workspaces: null}
  mut seen: any = null
  mut was_game: any = null

  for line in (^@UMBRIEL@ subscribe workspaces,windows | lines) {
    let event = $line | from json
    $state = $state | upsert $event.event $event.data
    if $state.windows == null or $state.workspaces == null { continue }

    let window = current-window $state.windows $state.workspaces
    # the stream also reports geometry and titles, and none of that changes the answer
    let key = $window | default {} | select --optional id app_id pid fullscreen windowed_fullscreen workspace
    if $key == $seen { continue }
    $seen = $key

    let workspace = $state.workspaces | where id == $window.workspace? | get --optional 0.name | default ""
    let game = $window != null and (is-game $window $workspace)

    # acting only on a change leaves a manual toggle alone until the next switch
    if $game != $was_game {
      if $game { ^@UMBRIEL@ msg effect-cursor-set off } else { ^@UMBRIEL@ msg effect-cursor-reset }
      $was_game = $game
    }
    if $window != null and $game != $window.border_effect.suppressed {
      if $game { ^@UMBRIEL@ msg effect-border-set off --window $window.id } else { ^@UMBRIEL@ msg effect-border-reset $window.id }
    }
  }
}
