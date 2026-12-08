# ClipKit TODO

## v1 scope — remaining
- [x] Merge tool: list-based reorder, concat demuxer (same codec, lossless)
      vs concat filter + scale/pad (different codecs)
- [x] ffmpeg/ffprobe distribution: `tool\bundle_release.ps1` builds
      release mode and copies ffmpeg.exe/ffprobe.exe next to clipkit.exe;
      verified the release exe finds them (no dev fallback needed)
- [x] Drag & drop of folders: expandDroppedPaths() scans a dropped
      folder recursively for known media extensions; verified against
      C:\Heavy (68 files across subfolders)
- [x] Real end-to-end test with a C:\Heavy file (dvvideo .avi): confirmed
      remux-fails -> re-encode fallback triggers, ffmpeg runs, output is
      valid h264/aac mp4. (C:\Heavy had no .webm/vp8 files to test that
      exact codec, but the same code path handles any unsupported codec.)

## Known issues / polish
- [x] Queue UI: clear finished/cancelled/error jobs from the list
- [x] Queue UI: reorder queued jobs via drag handle (JobQueue.reorder)
- [x] Better error surfacing: SkippedFilesList keeps probe/build failures
      visible per screen until cleared, instead of a vanishing snackbar

## Bigger design question
- [x] One shared file list across Convert/Compress/Crop, so a batch can
      mix actions per file instead of each tool having its own isolated
      queue. Added MediaLibrary + MediaLibraryPanel, owned by HomeShell,
      passed into all three screens; each screen adds its selected files
      to the shared queue with its own settings. Merge intentionally
      kept on its own separate list.

## v2 (explicitly out of scope for now)
- [ ] Trim with preview
- [ ] Screen + audio recording (gdigrab)
- [ ] Full timeline editor
- [ ] Visual crop overlay (crop is numeric/preset-only for now)

## Before any public release
- [ ] GPL/LGPL note for the bundled ffmpeg build (see project notes)
- [ ] App icon, Windows installer/packaging
