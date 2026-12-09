const CONFIG_FILE = ("~/.config/yoink/config.json" | path expand)
const LOG_DIR = ("~/.config/yoink/logs" | path expand)
const DEFAULT_VIDEO_DIR = ("~/Videos/yt-dlp" | path expand)

def save-config [video_dir: string]: nothing -> nothing {
    mkdir ($CONFIG_FILE | path dirname)
    {video_dir: $video_dir} | save --force $CONFIG_FILE
    print $"(ansi green)Configuration saved.(ansi reset)"
}

def extract-info [url: string]: nothing -> record {
    let result = ^yt-dlp --flat-playlist --print '%(title)s' --no-warnings $url | complete
    if $result.exit_code != 0 or ($result.stdout | str trim | is-empty) {
        error make {msg: $"Could not reach or parse URL: ($url)"}
    }
    let titles = $result.stdout | str trim | lines | where { $in | is-not-empty }
    let count = $titles | length
    # separate call needed -- flat-playlist doesn't expose playlist_title per-item
    let playlist_title = if $count > 1 {
        let pt = ^yt-dlp --flat-playlist --playlist-items 1 --print '%(playlist_title)s' --no-warnings $url | complete
        if $pt.exit_code == 0 { $pt.stdout | str trim } else { "" }
    } else { "" }
    {
        title: ($titles | first | default "download")
        count: $count
        playlist_title: $playlist_title
    }
}

def build-args [url: string, is_playlist: bool, staging_dir: string]: nothing -> list<string> {
    let ext = '%(ext)s'
    let item = if $is_playlist { '%(playlist_index)s - %(title)s' } else { '%(title)s' }
    let template = $"($staging_dir)/($item).($ext)"

    [
        "-f" 'bestvideo[height<=1080]+bestaudio/best[height<=1080]/best'
        "--merge-output-format" "mkv"
        "--ignore-errors"
        "--force-overwrites"
        "--no-write-playlist-metafiles"
        "--write-subs"
        "--write-auto-subs"
        "--sub-langs" "en"
        "--convert-subs" "srt"
        "--embed-subs"
        "--embed-metadata"
        "--embed-chapters"
        "--no-embed-info-json"
        "--write-thumbnail"
        "--convert-thumbnails" "jpg"
        "-o" $template
        $url
    ]
}

# Thumbnail is re-attached rather than copied -- a copied cover stream loses its matroska attachment flag.
def encode-file [src: string, dest: string, log_file: string]: nothing -> bool {
    cd /tmp
    let stem = ($src | path parse | get stem)
    let thumb = ($src | path dirname | path join $"($stem).jpg")
    let attach = if ($thumb | path exists) {
        ["-attach" $thumb "-metadata:s:t:0" "mimetype=image/jpeg" "-metadata:s:t:0" "filename=cover.jpg"]
    } else { [] }

    let args = (
        [
            "-hide_banner" "-loglevel" "error" "-i" $src
            "-map" "0:v:0" "-map" "0:a" "-map" "0:s?"
            "-c" "copy"
            "-c:v:0" "libsvtav1" "-preset" "6" "-crf" "28" "-pix_fmt" "yuv420p10le" "-filter:v:0" "scale=-2:720"
            "-c:a" "libopus" "-b:a" "192k" "-ac" "2"
            "-map_metadata" "0" "-map_chapters" "0"
        ]
        | append $attach
        | append ["-y" $dest]
    )

    let r = (^@FFMPEG@ ...$args | complete)
    if $r.exit_code != 0 {
        let tail = ($r.stderr | lines | last 8 | str join "\n")
        $"ENCODE FAILED ($src):\n($tail)" | write-log $log_file
        print $"  (ansi red)encode failed:(ansi reset) ($stem)"
        print $"  ($tail)"
        false
    } else {
        print $"  (ansi green)done(ansi reset) ($dest | path basename)"
        true
    }
}

def print-intro [video_dir: string]: nothing -> nothing {
    let line = "" | fill -c '=' -w 8
    print $"\n  (ansi blue)($line)(ansi reset)"
    print $"(ansi blue_bold)  Yoink!(ansi reset)"
    print $"  (ansi blue)($line)(ansi reset)"
    print "\n  YouTube Video Downloader"
    print $"  Format: (ansi cyan)720p AV1 + stereo Opus, MKV (embedded subs/thumb/metadata/chapters)(ansi reset)"
    print $"  Output: (ansi cyan)($video_dir)(ansi reset)"
    print $"  For detailed usage: (ansi green)yoink --help(ansi reset)"
}

def run-download [url: string, verbose: bool, do_log: bool, video_dir: string]: nothing -> nothing {
    let info = extract-info $url
    let is_playlist = ($info.count > 1)

    if $is_playlist {
        print $"\n  (ansi yellow)Playlist detected: ($info.count) videos(ansi reset)"
        if not (ask-bool $"Download all ($info.count) videos?") {
            print $"  (ansi yellow)Cancelled.(ansi reset)"
            return
        }
    }

    mkdir $video_dir

    let playlist_dir = if ($info.playlist_title | is-not-empty) { $info.playlist_title } else { "Playlist" }

    let log_file = if $do_log { setup-log-file $LOG_DIR $info.title } else { "" }

    let sep = "" | fill -c '=' -w 48
    print $"\n  (ansi blue)($sep)(ansi reset)"
    if $is_playlist {
        print $"  (ansi blue_underline)(ansi attr_bold)Playlist(ansi reset)(ansi blue) : (ansi cyan)($info.playlist_title)(ansi reset)"
        print $"  (ansi blue_underline)(ansi attr_bold)Videos(ansi reset)(ansi blue)   : (ansi cyan)($info.count)(ansi reset)"
    } else {
        print $"  (ansi blue_underline)(ansi attr_bold)Title(ansi reset)(ansi blue)    : (ansi cyan)($info.title)(ansi reset)"
    }
    print $"  (ansi blue_underline)(ansi attr_bold)Format(ansi reset)(ansi blue)   : (ansi cyan)720p AV1 + stereo Opus, MKV(ansi reset)"
    print $"  (ansi blue_underline)(ansi attr_bold)Output(ansi reset)(ansi blue)   : (ansi cyan)($video_dir)(ansi reset)"
    print $"  (ansi blue)($sep)(ansi reset)"

    let staging_dir = [$video_dir, ".yoink-staging"] | path join
    rm --recursive --force $staging_dir
    mkdir $staging_dir

    let args = build-args $url $is_playlist $staging_dir
    $"CMD: yt-dlp ($args | str join ' ')" | write-log $log_file

    let exit_code = run-ytdlp-stream $args $verbose $log_file

    if $exit_code != 0 {
        print $"\n  (ansi red)yt-dlp exited with code ($exit_code)(ansi reset)"
        if ($log_file | is-not-empty) { print $"  (ansi yellow)Check log: ($log_file)(ansi reset)" }
        rm --recursive --force $staging_dir
        exit $exit_code
    }

    let staged = (ls $staging_dir | where type == file | where name =~ '\.mkv$' | get name | sort)
    if ($staged | is-empty) {
        print $"\n  (ansi red)No video files were downloaded.(ansi reset)"
        rm --recursive --force $staging_dir
        return
    }

    let dest_dir = if $is_playlist {
        [$video_dir, "playlists", $playlist_dir] | path join
    } else {
        [$video_dir, "singles"] | path join
    }
    mkdir $dest_dir

    print $"\n  (ansi blue)Encoding ($staged | length) file\(s\) to 720p AV1...(ansi reset)"
    let results = ($staged | each {|src|
        let stem = ($src | path parse | get stem)
        let dest = [$dest_dir, $"($stem).mkv"] | path join
        encode-file $src $dest $log_file
    })

    rm --recursive --force $staging_dir

    let n_ok = ($results | where {|b| $b } | length)
    let n_fail = ($staged | length) - $n_ok
    if $n_fail > 0 {
        print $"\n  (ansi red)($n_fail) of ($staged | length) file\(s\) failed to encode.(ansi reset)"
    }
    print $"\n  (ansi green)Done!(ansi reset)"
    print $"  Saved to:  ($dest_dir)"
    if ($log_file | is-not-empty) { print $"  Log: ($log_file)" }
}

# Yoink! - YouTube Video Downloader
def main [
    url?: string       # YouTube URL (video or playlist)
    --verbose (-v)     # Enable verbose yt-dlp output
    --no-log           # Disable logging to ~/.config/yoink/logs/
    --set-dir: string  # Set a new persistent default output directory
] {
    let video_dir = load-config $CONFIG_FILE "video_dir" $DEFAULT_VIDEO_DIR

    if $set_dir != null {
        let new_path = $set_dir | path expand
        mkdir $new_path
        save-config $new_path
        print $"(ansi green)Default output updated to: ($new_path)(ansi reset)"
        return
    }

    match $url {
        null => {
            print-intro $video_dir

            mut entered_url = ""
            loop {
                let u = input "\n  [?] Enter Video/Playlist URL: " | str trim
                if ($u | is-not-empty) { $entered_url = $u; break }
                print $"      (ansi red)URL cannot be empty.(ansi reset)"
            }

            let be_verbose = ask-bool "Enable verbose output?"
            run-download $entered_url $be_verbose true $video_dir
        }
        _ => { run-download $url $verbose (not $no_log) $video_dir }
    }
}
