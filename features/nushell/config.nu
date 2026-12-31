def cachix-pin-system [] {
    let store_path = (^nix path-info /run/current-system | str trim)
    print $"Pinning ($store_path) as 'current-system' --keep-revisions 3..."
    # Fixed name so --keep-revisions rotates over revisions of the same pin, not unique pins that never evict.
    ^cachix pin anomalos "current-system" $store_path --keep-revisions 3
    print "Done."
}

# nix eval collects on a small initial heap; 4G up front removes the GC work entirely
def --wrapped nhg [...args: string] {
    with-env { GC_INITIAL_HEAP_SIZE: "4294967296" } { ^nh ...$args }
}

def nrs [] {
    nhg os switch
    if $env.LAST_EXIT_CODE == 0 {
        ^nix-store -qR /run/current-system | ^cachix push anomalos
        if $env.LAST_EXIT_CODE == 0 {
            cachix-pin-system
        }
    }
}

def nrt [] {
    nhg os test
}

def nrbt [] {
    nhg os boot
}

def nrbld [] {
    nhg os build
}

def --wrapped tu [...inputs: string] {
    cd ~/repo/public/anomalos/
    if ($inputs | is-empty) {
        ^tack update
    } else {
        ^tack update ...$inputs
    }
}

def --wrapped tl [...inputs: string] {
    cd ~/repo/public/anomalos/
    if ($inputs | is-empty) {
        ^tack look
    } else {
        ^tack look ...$inputs
    }
}

def closure [] {
    nix path-info -Sh /run/current-system
}

def --wrapped gb [...args: string] {
    nu ~/repo/private/weegs.dev/sites/me.weegs.dev/moderate.nu ...$args
}

def --wrapped draw [...args: string] {
    nu ~/repo/public/anomalos/lib/scripts/draw.nu ...$args
}

def evaltime [] {
    hyperfine $"nix eval --impure --raw --substituters ' ' --option eval-cache false --read-only --expr '\(import ($env.NH_FILE) {}\).nixosConfigurations.HX99G.config.system.build.toplevel.drvPath'"
}

def recycle [] {
    sudo nix-env --delete-generations +10 --profile /nix/var/nix/profiles/system
    sudo nix-collect-garbage
}

# one unlock per command: a private agent holds the keys only while the work runs
def with-ssh-keys [work: closure] {
    let agent = (
        ^ssh-agent -s
        | parse --regex '(?<name>SSH_\w+)=(?<value>[^;]+);'
        | transpose --header-row --as-record
    )
    # finally never runs when the terminal is closed, so a watcher ends the agent with the shell
    let watch = 'while [ -e "/proc/$0/exe" ] && kill -0 "$1"; do sleep 1; done; kill "$1"'
    ^setsid --fork sh -c $watch $nu.pid $agent.SSH_AGENT_PID o+e> /dev/null
    with-env $agent {
        try {
            ^ssh-add -q -t 5m ~/.ssh/id_mldsa44_ed25519 ~/.ssh/id_ecdsa_github
            do $work
        } finally {
            ^ssh-agent -k | ignore
        }
    }
}

def jj-fetch [] {
    with-ssh-keys { jj git fetch --all-remotes }
}

def jj-pull [] {
    jj-fetch
    jj bookmark move main --to main@codeberg
}

# one remote per forge: a single remote with N pushurls silently skips drifted forges
def jj-push [] {
    let remotes = jj git remote list | lines | each { split row " " | first }
    if ($remotes | is-empty) {
        error make {msg: "jj-push: this repo has no git remotes"}
    }

    let failed = with-ssh-keys {
        mut failed = []
        for r in $remotes {
            print $"(ansi cyan_bold)-> ($r)(ansi reset)"
            # do -i zeroes LAST_EXIT_CODE
            let res = jj git push --remote $r | complete
            print ($res.stderr | str trim --right)
            if $res.exit_code != 0 {
                $failed = ($failed | append $r)
            }
        }

        jj git fetch --all-remotes
        $failed
    }

    # jj git push exits 0 on both conflicted and untracked bookmarks
    let state = (
        jj bookmark list --all-remotes -T $"self.name\(\) ++ '|' ++ self.remote\(\) ++ '|' ++ if\(self.conflict\(\), 'CONFLICT', self.normal_target\(\).commit_id\(\).short\(12\)\) ++ \"\\n\""
        | lines
        | where ($it | str contains "|")
        | each {|l| let p = ($l | split row "|"); {name: $p.0, remote: $p.1, target: $p.2} }
        | where remote != "git"
    )

    mut drift = []
    for b in ($state | where remote == "") {
        if $b.target == "CONFLICT" {
            $drift = (
                $drift
                | append $"($b.name): conflicted locally -- a remote moved under you"
            )
            continue
        }
        for r in $remotes {
            let hit = $state | where name == $b.name and remote == $r
            if ($hit | is-empty) {
                $drift = ($drift | append $"($b.name): not on ($r)")
            } else if ($hit | first | get target) != $b.target {
                $drift = (
                    $drift
                    | append $"($b.name): ($r) at ($hit | first | get target), local at ($b.target)"
                )
            }
        }
    }

    if ($failed | is-not-empty) or ($drift | is-not-empty) {
        if ($failed | is-not-empty) {
            print $"(ansi red_bold)push FAILED on: ($failed | str join ', ')(ansi reset)"
        }
        for d in $drift { print $"(ansi red_bold)OUT OF SYNC -- ($d)(ansi reset)" }
        error make {msg: "jj-push: remotes are not in sync"}
    }

    print $"(ansi green_bold)jj-push: in sync on ($remotes | length) remotes -- ($remotes | str join ', ')(ansi reset)"
}

def jj-commit [] {
    let status_output = jj status | complete | get stdout

    if ($status_output | str contains "The working copy has no changes") {
        print "Error: No changes to commit. Working copy is clean."
        return 1
    }

    jj spi
    jj bookmark move --from 'closest_bookmark(@-)' --to @-
}

def noct-r [] {
    systemctl --user restart noctalia
}

# promote noctalia gui changes (state overlay, umbriel-shaders plugin) into the declared repo config so they survive rebuilds + get vcs history
def noct-s [] {
    noctalia config export merged | complete | get stdout | save --force ~/repo/public/anomalos/features/noctalia/config.toml
    open --raw ~/.config/umbriel/noctalia-shaders.toml | save --force ~/repo/public/anomalos/features/umbriel/noctalia-shaders.toml
    open --raw ~/.local/state/noctalia/plugins/data/barrulus/umbriel-shaders/selection.json | save --force ~/repo/public/anomalos/features/noctalia/umbriel-shaders-selection.json
}

# pull gui-edited fresh settings back into the repo (reverse of the copy-type rebuild): its settings ui and keybinding editor write back to the copy-type config.json
def fresh-s [] {
    open --raw ~/.config/fresh/config.json | save --force ~/repo/public/anomalos/features/fresh/config.json
}

# pull gui-edited vesktop + vencord settings back into the repo (reverse of the copy-type rebuild)
def vesk-s [] {
    open --raw ~/.config/vesktop/settings.json | save --force ~/repo/public/anomalos/features/vesktop/settings.json
    open --raw ~/.config/vesktop/settings/settings.json | save --force ~/repo/public/anomalos/features/vesktop/vencord-settings.json
}

# pull gui-edited peepers settings back into the repo (reverse of the copy-type rebuild)
def peep-s [] {
    open --raw ~/.config/peepers/settings.toml | save --force ~/repo/public/anomalos/features/peepers/settings.toml
}

# pull ui-edited adguard blocklists back into the repo (reverse of the declarative rebuild)
def block-s [] {
    let pw = (input -s "adguard password: ")
    http get -u weegs -p $pw http://100.81.141.83:3000/control/filtering/status
    | get filters
    | select id name url enabled
    | save --force ~/repo/public/anomalos/features/adguard/filters.json
}

# pull edited rummage config back into the repo (reverse of the copy-type rebuild)
def rum-s [] {
    open --raw ~/.config/rummage/config.toml | save --force ~/repo/public/anomalos/features/rummage/config.toml
}

def space [] {
    df -h | detect columns --guess
}

def room [] {
    df -h . | detect columns --guess
}

def dinky-run [] {
    ^systemctl start dinky-arr.service
}

def dinky-stop [] {
    ^systemctl stop dinky-arr.service dinky-arr-window.service
}

def dinky-status [] {
    ^systemctl list-timers dinky-arr-window.timer --no-pager
    ^journalctl -u dinky-arr.service -u dinky-arr-window.service -n 40 --no-pager -o cat
}

alias repl = nix repl --expr 'import ~/repo/public/anomalos/repl.nix {}'
alias l = ls -alh
alias ll = ls -l
alias p6a = ssh -p 8022 u0_a267@100.121.71.20
alias p11 = ssh -p 8022 u0_a388@100.107.18.16

def nu_greeting [] {
    let states = [
        "Analyzing system mutations..."
        "Optimizing evaluation times..."
        "Dreaming of derivations..."
        "Refactoring reality..."
        "Compiling consciousness..."
        "Binging vimjoyer content..."
        "Studying iynaix's code..."
    ]
    let state = $states | shuffle | first

    print -n $"(ansi cyan)   (ansi reset)"
    print $"Status: ($state)"
}

# Zoxide integration (migrated from Fish 'z' plugin)
def --env --wrapped __zoxide_z [...rest: string] {
    let path = match $rest {
        [] => { '~' }
        ['-'] => { '-' }
        [$arg] if ($arg | path expand | path type) == 'dir' => { $arg }
        _ => {
            ^zoxide query --exclude $env.PWD -- ...$rest | str trim -r -c "\n"
        }
    }
    cd $path
}

def --env --wrapped __zoxide_zi [...rest: string] {
    cd $'(^zoxide query --interactive -- ...$rest | str trim -r -c "\n")'
}

alias z = __zoxide_z
alias zi = __zoxide_zi

let carapace_completer = {|spans: list<string>|
    carapace $spans.0 nushell ...$spans
    | from json
    | if ($in | default [] | where value =~ '^-.*ERR$' | is-empty) { $in } else { null }
}

let fish_completer = {|spans: list<string>|
    fish --command $"complete '--do-complete=($spans | str join ' ')'"
    | from tsv --flexible --noheaders --no-infer
    | rename value description
}

let combined_completer = {|spans: list<string>|
    let result = do $carapace_completer $spans | default []
    if ($result | is-empty) {
        do $fish_completer $spans
    } else {
        $result
    }
}

$env.config = {
    show_banner: false
    hooks: {
        env_change: {
            PWD: [
                {
                    condition: {|before, after| $before == null }
                    code: {|| nu_greeting }
                }
                {
                    code: {|_, dir| ^zoxide add -- $dir }
                }
            ]
        }
    }
    completions: {
        case_sensitive: false
        quick: true
        partial: true
        algorithm: "prefix"
        external: {enable: true, max_results: 100, completer: $combined_completer}
    }
    history: {max_size: 100000, sync_on_enter: true, file_format: "sqlite"}

    # Emacs mode for Fish muscle memory compatibility
    edit_mode: emacs
    table: {
        mode: rounded
        index_mode: always
        show_empty: true
        padding: {left: 1, right: 1}
    }
    error_style: "fancy"
    use_ansi_coloring: true
    cursor_shape: {vi_insert: line, vi_normal: block, emacs: line}
}
