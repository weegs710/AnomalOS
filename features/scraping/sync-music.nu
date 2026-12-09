# Sync ~/Music to Android via ADB.
# Dirs/files with exFAT-illegal chars (: ? |) are temporarily renamed before push
# and restored after. Uses --sync to skip files already on device.

def make-safe []: string -> string {
    str replace --all ':' '：'
    | str replace --all '?' '？'
    | str replace --all '|' '｜'
}

def make-unsafe []: string -> string {
    str replace --all '：' ':'
    | str replace --all '？' '?'
    | str replace --all '｜' '|'
}

def find-bad-dirs [music_dir: string]: nothing -> list<string> {
    glob $"($music_dir)/**/*"
    | where { ($in | path type) == "dir" }
    | where {
        let name = $in | path basename
        ($name | str contains ':') or ($name | str contains '?') or ($name | str contains '|')
    }
    | sort
}

def find-thumbnails [music_dir: string]: nothing -> list<string> {
    glob $"($music_dir)/**/thumbnail*cover.jpg"
    | where { ($in | path basename) == "thumbnail:cover.jpg" }
    | sort
}

def rename-dirs [dirs: list<string>]: nothing -> list<record<old: string, new: string>> {
    $dirs | each { |d|
        let new_path = ($d | path dirname) | path join ($d | path basename | make-safe)
        mv $d $new_path
        {old: $d, new: $new_path}
    }
}

def restore-dirs [renamed: list<record<old: string, new: string>>] {
    $renamed | reverse | each { |r|
        if ($r.new | path exists) { mv $r.new $r.old }
    } | ignore
}

# Returns the original thumbnail paths (with fullwidth dir names) for later restoration.
# Must be called after rename-dirs so the paths are valid on disk.
def hide-thumbnails [music_dir: string]: nothing -> list<string> {
    let thumbs = find-thumbnails $music_dir
    $thumbs | each { |t|
        mv $t ($t | path dirname | path join "thumbnail_cover.jpg")
    } | ignore
    $thumbs
}

def restore-thumbnails [original_paths: list<string>] {
    $original_paths | each { |orig|
        let hidden = $orig | path dirname | path join "thumbnail_cover.jpg"
        if ($hidden | path exists) { mv $hidden $orig }
    } | ignore
}

# Sync ~/Music to Android via ADB, skipping files already on device
def main [--dry-run (-n)] {
    let music_dir = $env.HOME | path join "Music"
    let bad_dirs = find-bad-dirs $music_dir

    if $dry_run {
        let thumbs = find-thumbnails $music_dir
        print "=== DRY RUN ==="
        print $"\nDirectories to rename \(($bad_dirs | length) total\):"
        $bad_dirs | each { |d|
            print $"  ($d | path basename)"
            print $"  → ($d | path basename | make-safe)"
        } | ignore
        print $"\nThumbnails to hide \(($thumbs | length) total\)"
        print "\nNo changes made."
        return
    }

    print $"Renaming ($bad_dirs | length) dirs..."
    let renamed = rename-dirs $bad_dirs

    print "Hiding thumbnails..."
    let thumb_originals = hide-thumbnails $music_dir

    print "Syncing to device (skipping existing files)..."
    ^@ADB@ push --sync $"($music_dir)/." /sdcard/Music/
    let push_exit = $env.LAST_EXIT_CODE

    print "Restoring thumbnails..."
    restore-thumbnails $thumb_originals
    print "Restoring dirs..."
    restore-dirs $renamed

    if $push_exit == 0 {
        print "Sync complete."
    } else {
        print $"Sync failed \(exit code: ($push_exit)\) — local changes restored."
        exit $push_exit
    }
}
