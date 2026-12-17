# ClipKit

**[⬇ Download the latest installer (ClipKitSetup.exe)](https://github.com/redubbledd1-ops/ClipKit/releases/latest/download/ClipKitSetup.exe)**

A simple, all-in-one Windows desktop app for everyday video/audio jobs
(convert, compress, crop/resize, trim, merge) — a thin GUI around
ffmpeg/ffprobe.

## Tools

- **Convert**: batch convert video to mp4, or extract audio to mp3/aac/
  wav/flac. "Lossless when possible" remuxes (`-c copy`) when the source
  codec can go straight into mp4, and falls back to an H.264/AAC
  re-encode (with an explanation shown per file) when it can't.
- **Compress**: a quality preset (CRF-based) or a target-size-in-MB mode,
  with an optional downscale.
- **Crop/Resize**: aspect-ratio crop presets (centered, computed from the
  source resolution) or custom x/y/width/height, plus an optional resize.
- **Trim**: cut a clip down to a start/end point with a stream copy (fast,
  no re-encode). Real video/audio playback to find the exact moment, a
  zoomable timeline for millisecond precision, and start/end handles that
  snap to the current playhead.
- **Merge**: reorder clips, then merge. Same codec/resolution across all
  clips -> lossless concat demuxer; otherwise scales/pads to a common
  resolution and re-encodes.

Never overwrites a source file: output goes to a chosen folder, or next
to the source with a suffix if that would collide.

## Development

```powershell
flutter pub get
flutter run -d windows
```

### ffmpeg/ffprobe during development

The app needs `ffmpeg.exe` and `ffprobe.exe`. During `flutter run`, the
exe lives deep in `build\windows\...\Debug\`, so `FfmpegPaths` falls back
to scanning the project root for an extracted `ffmpeg-*/bin/` folder
(e.g. download a build from https://www.gyan.dev/ffmpeg/builds/ and
unzip it next to the project — the folder is gitignored, it's local
dev-only). No copying needed after rebuilds.

## Release build

```powershell
.\tool\bundle_release.ps1
```

Builds `flutter build windows --release` and copies `ffmpeg.exe` /
`ffprobe.exe` next to `clipkit.exe` in `build\windows\x64\runner\Release\`,
so that folder is a self-contained, shippable app. It auto-detects the
same `ffmpeg-*/bin/` folder as dev mode; pass `-FfmpegDir` to point
somewhere else.

**Before shipping this publicly**: ffmpeg built with libx264 is GPL, so
distributing it requires either providing source or switching to an
LGPL build — see `TODO.md`.

## Building the installer

```powershell
.\tool\bundle_release.ps1
& "C:\Users\<you>\AppData\Local\Programs\Inno Setup 6\ISCC.exe" tool\installer.iss
```

Produces `dist\ClipKitSetup.exe`. Attach that file (as `ClipKitSetup.exe`)
to a GitHub Release to publish it — the download link above always
points at the newest release's asset of that name.

See `TODO.md` for what's left.
