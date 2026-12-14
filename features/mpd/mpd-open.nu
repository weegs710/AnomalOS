# mpd takes an absolute path only from a client on its local socket, which mpc is here
def main [...paths: string] {
    $env.MPD_HOST = ($env.HOME | path join ".config/mpd/socket")
    for p in $paths {
        let p = ($p | path expand)
        if (($p | path parse | get extension | str lowercase) in [m3u m3u8]) {
            ^@MPC@ -q load $p
        } else {
            ^@MPC@ -q add $p
        }
    }
    ^@MPC@ -q play
}
