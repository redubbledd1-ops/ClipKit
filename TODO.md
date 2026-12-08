# ClipKit TODO

## v1 scope — remaining
- [x] Merge tool: list-based reorder, concat demuxer (same codec, lossless)
      vs concat filter + scale/pad (different codecs)
- [ ] ffmpeg/ffprobe distribution: bundle next to clipkit.exe for release
      builds (dev auto-detects `ffmpeg-*/bin/` next to the project, see
      `FfmpegPaths`)
- [ ] Drag & drop of folders, not just individual files (desktop_drop
      currently only hands us file paths)
- [ ] Real end-to-end test with the C:\Heavy VP8 files: confirm the
      remux-fails -> re-encode fallback actually triggers and works

## Known issues / polish
- [ ] Queue UI: clear finished/cancelled jobs from the list, reorder
      queued jobs
- [ ] Better error surfacing: probe failures currently only show a
      snackbar while adding files; worth a persistent error list per the
      original spec

## Bigger design question (not started)
- [ ] One shared file list across Convert/Compress/Crop, so a batch can
      mix actions per file instead of each tool having its own isolated
      queue. Bigger refactor — decide before starting.

## v2 (explicitly out of scope for now)
- [ ] Trim with preview
- [ ] Screen + audio recording (gdigrab)
- [ ] Full timeline editor
- [ ] Visual crop overlay (crop is numeric/preset-only for now)

## Before any public release
- [ ] GPL/LGPL note for the bundled ffmpeg build (see project notes)
- [ ] App icon, Windows installer/packaging
