const CONFIG_FILE = ("~/.config/snag/config.json" | path expand)
const LOG_DIR = ("~/.config/snag/logs" | path expand)
const DEFAULT_MUSIC_DIR = ("~/Music" | path expand)

def title-case []: string -> string {
    split row " "
    | each { if ($in | is-empty) { $in } else { str capitalize } }
    | str join " "
}

def save-config [music_dir: string]: nothing -> nothing {
    mkdir ($CONFIG_FILE | path dirname)
    {music_dir: $music_dir} | save --force $CONFIG_FILE
    print $"(ansi green)Configuration saved.(ansi reset)"
}

def verify-url [url: string]: nothing -> nothing {
    let result = ^yt-dlp --flat-playlist --print "%(playlist_title)s" $url | complete
    if $result.exit_code != 0 or ($result.stdout | str trim | is-empty) {
        error make {msg: $"Could not reach or parse URL: ($url)"}
    }
}

def extract-metadata [url: string]: nothing -> record {
    let result = ^yt-dlp --playlist-items 1 --dump-json --no-warnings $url | complete
    if $result.exit_code != 0 or ($result.stdout | str trim | is-empty) {
        return {}
    }
    try {
        let data = $result.stdout | str trim | lines | first | from json
        let artist_raw = ($data.artist? | default $data.uploader? | default $data.channel? | default "Unknown Artist") | into string
        let artist = $artist_raw | str replace --regex " - Topic$" "" | title-case
        {
            title: (($data.title? | default "Unknown Title") | into string)
            artist: $artist
            artist_folder: ($artist | split row "," | first | str trim)
            album: (($data.album? | default $data.playlist_title? | default "Unknown Album") | into string)
            track_number: (try { ($data.track_number? | default $data.playlist_index?) | into int } catch { null })
        }
    } catch {
        {}
    }
}

def ask-metadata-fallback [url: string, metadata: record]: nothing -> record {
    print $"  (ansi yellow)Could not extract complete metadata.(ansi reset)"
    print $"  (ansi blue)Please visit: ($url)(ansi reset)"

    let artist = input "  [?] Enter artist name: " | str trim
    let album = input "  [?] Enter album name: " | str trim
    {
        title: ($metadata.title? | default "Unknown Title" | into string)
        artist: $artist
        artist_folder: ($artist | split row "," | first | str trim)
        album: $album
        track_number: null
    }
}

def ask-collision-action [album_dir: string]: nothing -> string {
    print $"\n  (ansi yellow)Album directory already exists: ($album_dir)(ansi reset)"
    print "  [S]kip | [O]verwrite | [M]erge (add missing tracks)"

    mut result = ""
    loop {
        let choice = input $"  (ansi attr_bold)Your choice:(ansi reset) " | str trim | str lowercase
        match $choice {
            "s" => { $result = "skip";      break }
            "o" => { $result = "overwrite"; break }
            "m" => { $result = "merge";     break }
            _   => { print $"  (ansi red)Invalid choice. Please enter S, O, or M.(ansi reset)" }
        }
    }
    $result
}

def finish-cover [album_dir: string, log_file: string]: nothing -> nothing {
    # yt-dlp skips --convert-thumbnails for playlist thumbnails and names them by URL, so a PNG can arrive as cover.jpg
    let src = (ls $album_dir | where ($it.name | path parse | get stem) == "cover" | get name | get -o 0)
    if $src == null { return }
    let cover = [$album_dir, "cover.jpg"] | path join
    let tmp = [$album_dir, "cover.tmp.jpg"] | path join
    let r = (^@FFMPEG@ -hide_banner -loglevel error -f image2pipe -i $src -frames:v 1 -q:v 2 -y $tmp | complete)
    if $r.exit_code != 0 {
        rm --force $tmp
        $"COVER CONVERT FAILED ($src): ($r.stderr)" | write-log $log_file
        return
    }
    if $src != $cover { rm --force $src }
    mv --force $tmp $cover
    ls $album_dir | where name ends-with ".mp3" | get name | each {|track|
        let out = $"($track).cover.mp3"
        let e = (^@FFMPEG@ -hide_banner -loglevel error -i $track -i $cover -map 0:a -map 1:v -c copy -map_metadata 0 -id3v2_version 3 -metadata:s:v "comment=Cover (front)" -disposition:v attached_pic -y $out | complete)
        if $e.exit_code == 0 { mv --force $out $track } else {
            rm --force $out
            $"EMBED FAILED ($track): ($e.stderr)" | write-log $log_file
        }
    } | ignore
}

def download-album [url: string, metadata: record, music_dir: string, verbose: bool, log_file: string]: nothing -> nothing {
    let album_dir = [$music_dir, $metadata.artist_folder, $metadata.album] | path join

    if ($album_dir | path exists) {
        match (ask-collision-action $album_dir) {
            "skip" => {
                print $"  (ansi yellow)Skipping download. Album already exists.(ansi reset)"
                return
            }
            "overwrite" => {
                print $"  (ansi yellow)Removing existing directory...(ansi reset)"
                rm --recursive --force $album_dir
            }
            _ => {} # merge: fall through
        }
    }

    mkdir $album_dir
    print $"\n  (ansi blue)Downloading album...(ansi reset)"

    # album_artist is intentionally static -- provides consistent grouping across all tracks
    let ppargs = $"ffmpeg:-metadata album_artist=($metadata.artist | shell-quote) -loglevel error"
    let output_template = [$album_dir, "%(title)s - %(artist)s - %(album)s.%(ext)s"] | path join

    let dl_args = [
        "-x" "--audio-format" "mp3"
        "--add-metadata" "--embed-thumbnail"
        # per-track: use each track's own album field, fall back to playlist title
        "--parse-metadata" "%(album,playlist_title)s:%(meta_album)s"
        # per-track: map playlist index to embedded track number
        "--parse-metadata" "%(playlist_index)s:%(meta_track)s"
        # strip YouTube auto-generated " - Topic" suffix from artist fields
        "--replace-in-metadata" "artist" " - Topic$" ""
        "--ignore-errors"
        "--no-warnings"
        "--js-runtimes" "node:@NODE@"
        "--remote-components" "ejs:github"
        "-o" $output_template
        "--postprocessor-args" $ppargs
        $url
    ]

    $"CMD: yt-dlp ($dl_args | str join ' ')" | write-log $log_file

    let returncode = run-ytdlp-stream $dl_args $verbose $log_file

    if $returncode != 0 {
        print $"\n  (ansi red)Download failed with exit code ($returncode)(ansi reset)"
        if ($log_file | is-not-empty) { print $"  (ansi yellow)Check log: ($log_file)(ansi reset)" }
        exit 1
    }

    # -o is parsed as [TYPES:]TEMPLATE anchored at the start, so the type prefix must lead or the whole path falls through to the default template
    # the playlist thumbnail is the square album art; a track's is a pillarboxed 16:9 frame, and an unset pl_thumbnail lands in the cwd
    ^yt-dlp --skip-download --flat-playlist --write-thumbnail --no-warnings --js-runtimes node:@NODE@ --remote-components ejs:github -o $"pl_thumbnail:($album_dir)/cover" $url | ignore
    finish-cover $album_dir $log_file

    print $"\n  (ansi green)Success!(ansi reset)"
    print $"  Album saved to: ($album_dir)"
}

def print-intro [music_dir: string]: nothing -> nothing {
    let line = "" | fill -c '=' -w 8
    print $"\n  (ansi blue)($line)(ansi reset)"
    print $"(ansi blue_bold)  Snag It?(ansi reset)"
    print $"  (ansi blue)($line)(ansi reset)"
    print "\n  Automated Album Downloader & Organizer"
    print $"  Library Location: (ansi cyan)($music_dir)(ansi reset)"
    print $"  For detailed usage: (ansi green)snag --help(ansi reset)"
}

def run-download [url: string, verbose: bool, do_log: bool, music_dir: string]: nothing -> nothing {
    verify-url $url
    let metadata_raw = extract-metadata $url
    let needs_fallback = ($metadata_raw | is-empty) or ($metadata_raw.artist == "Unknown Artist") or ($metadata_raw.album == "Unknown Album")
    let metadata = if $needs_fallback { ask-metadata-fallback $url $metadata_raw } else { $metadata_raw }

    let log_file = if $do_log { setup-log-file $LOG_DIR $metadata.album } else { "" }

    let sep = "" | fill -c '=' -w 48
    print $"\n  (ansi blue)($sep)(ansi reset)"
    print $"  (ansi blue_underline)(ansi attr_bold)Artist(ansi reset)(ansi blue) : (ansi cyan)($metadata.artist)(ansi reset)"
    print $"  (ansi blue_underline)(ansi attr_bold)Album(ansi reset)(ansi blue)  : (ansi cyan)($metadata.album)(ansi reset)"
    print $"  (ansi blue)($sep)(ansi reset)"

    download-album $url $metadata $music_dir $verbose $log_file
}

# Snag It? - Automated Album Downloader & Organizer
def main [
    url?: string       # YouTube/YouTube Music playlist URL
    --verbose (-v)     # Enable verbose output
    --no-log           # Disable logging to ~/.config/snag/logs/
    --set-dir: string  # Set a new persistent default music library location
] {
    let music_dir = load-config $CONFIG_FILE "music_dir" $DEFAULT_MUSIC_DIR

    if $set_dir != null {
        let new_path = $set_dir | path expand
        mkdir $new_path
        save-config $new_path
        print $"(ansi green)Default library location updated to: ($new_path)(ansi reset)"
        return
    }

    match $url {
        null => {
            print-intro $music_dir

            mut entered_url = ""
            loop {
                let u = input "\n  [?] Enter Album/Playlist URL: " | str trim
                if ($u | is-not-empty) { $entered_url = $u; break }
                print $"      (ansi red)URL cannot be empty.(ansi reset)"
            }

            let be_verbose = ask-bool "Enable verbose console output?"
            run-download $entered_url $be_verbose true $music_dir
        }
        _ => { run-download $url $verbose (not $no_log) $music_dir }
    }
}
