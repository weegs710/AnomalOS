# noctalia builds its palette from the last path it was handed and cannot decode video, so ballpaper's isVideo list (src/model.cpp) is skipped
const video = [mp4 mkv webm mov m4v gif apng]

def main [output: string, path: string] {
  if ($path | path parse | get extension | str lowercase) in $video { return }
  ^@NOCTALIA@ msg wallpaper-set $output $path
}
