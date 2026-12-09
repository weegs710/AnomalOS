def write-log [log_file: string]: string -> nothing {
    if ($log_file | is-empty) { return }
    let plain = $in | ansi strip | str trim
    if ($plain | is-not-empty) {
        $"($plain)\n" | save --append $log_file
    }
}

def run-ytdlp-stream [args: list<string>, verbose: bool, log_file: string]: nothing -> int {
    if $verbose {
        ^yt-dlp ...$args o+e>| lines | each { print $in } | ignore
    } else {
        let state = ^yt-dlp --newline ...$args o+e>| lines | reduce --fold {first: true, needs_nl: false} { |raw_line, acc|
            let line = $raw_line | str replace --all "\r" ""
            if ($line | is-empty) {
                $acc
            } else {
                $line | write-log $log_file
                match $line {
                    _ if ($line | str contains "[download]") and ($line | str contains "%") => {
                        print --no-newline $"\r  ($line)(ansi erase_line)"
                        {first: false, needs_nl: true}
                    }
                    _ if ($line | str contains "[download] Downloading item") => {
                        if not $acc.first {
                            print --no-newline $"\r(ansi erase_line)(ansi cursor_up)\r(ansi erase_line)"
                        }
                        print $"  ($line)"
                        {first: false, needs_nl: false}
                    }
                    _ if ($line | str contains "[Merger]") => {
                        print --no-newline $"\r  (ansi blue)Merging streams...(ansi reset)(ansi erase_line)"
                        {first: false, needs_nl: true}
                    }
                    _ if ($line | str contains "ERROR:") => {
                        if $acc.needs_nl { print "" }
                        print $"  (ansi red)($line)(ansi reset)"
                        {first: true, needs_nl: false}
                    }
                    _ => { $acc }
                }
            }
        }
        if $state.needs_nl { print "" }
    }
    $env.LAST_EXIT_CODE
}

def ask-bool [prompt: string]: nothing -> bool {
    input $"  (ansi attr_bold)[?](ansi reset) ($prompt) [y/N]: " | str trim | str lowercase | str starts-with "y"
}

def shell-quote []: string -> string {
    let s = $in | str replace --all "'" "'\\''"
    $"'($s)'"
}

def load-config [config_file: string, key: string, default_path: string]: nothing -> string {
    if ($config_file | path exists) {
        open $config_file | get -o $key
    } | default $default_path
}

def setup-log-file [log_dir: string, name: string]: nothing -> string {
    mkdir $log_dir
    let safe_name = $name | str replace --regex --all '[<>:"/\\|?*]' ""
    let log_path = [$log_dir, $"(date now | format date '%m-%d-%y - %H%M') - ($safe_name).log"] | path join
    "" | save $log_path
    $log_path
}
