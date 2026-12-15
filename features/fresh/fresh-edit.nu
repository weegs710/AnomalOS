# open-file blocks only with --wait after the file names, and without the orchestrator it would start one and return at once with nothing saved
def main [...files: string] {
    let up = (@FRESH@ --cmd daemon list | lines | any {|l| ($l | str trim) == "orchestrator"})
    if not $up {
        print -e "fresh-edit: the orchestrator is not running, start fresh first"
        exit 1
    }
    exec @FRESH@ --cmd daemon open-file orchestrator ...$files --wait
}
