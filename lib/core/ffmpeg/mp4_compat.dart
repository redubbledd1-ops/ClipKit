/// Audio codecs ffmpeg can remux (`-c:a copy`) straight into an MP4
/// container without re-encoding.
const mp4CopyableAudioCodecs = {'aac', 'mp3', 'ac3', 'alac'};

/// Video codecs ffmpeg can remux (`-c:v copy`) straight into an MP4
/// container without re-encoding. Anything else (e.g. vp8, vp9, theora)
/// needs a re-encode.
const mp4CopyableVideoCodecs = {'h264', 'hevc', 'mpeg4', 'av1'};
