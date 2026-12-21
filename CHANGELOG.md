# Changelog

Notable changes to the config and the custom scripts. Anything older than the
first entry here is in the commit log.

## 2026-12-21 — v2.6

### Changed

- **mpv 0.42 and FFmpeg, both from their current development versions**, plus
  newer versions of the bundled libraries (libplacebo 7.387, x265 4.4,
  dav1d 1.5.5, ...). LSFG 4 and LSFG 3.1 were carried over, and their generated
  frames still match Lossless Scaling's own output.

### Fixed

- **Gray picture with 10-bit H.264 (Hi10P)**, common for anime. FFmpeg's Vulkan
  decoder produced plain gray for these files, and `hwdec=auto-copy` picked it
  before NVIDIA's decoder. The new FFmpeg decodes them correctly, and the new
  mpv tries NVIDIA's decoder first.

### Added

- The library versions and the FFmpeg build script, in `native-lsfg-licenses/`.

## 2026-12-20 — v2.5.1

### Fixed

- **LSFG froze the video when V-Sync was forced off** in the graphics driver.
  mpv's `display-resample` timing relies on the driver waiting for the display;
  with V-Sync off it doesn't, and playback nearly stood still. The player now
  notices and keeps the pace itself (Direct3D 11, the default renderer). With
  V-Sync on, nothing changes.

### Documentation

- README: the driver settings LSFG needs — V-Sync on, no frame rate limit.

## 2026-12-19 — v2.5

### Added

- **LSFG 4** — the new frame generation of Lossless Scaling 3.3, next to
  LSFG 3.1. Pick one under Frame Interpolation > LSFG version; it switches
  while the video plays and is remembered
  (`script-opts/jub_lsfg.conf`, mpv option `--lsfg-version`). With an older
  Lossless Scaling that has no LSFG 4, 3.1 is used automatically.
- The modified mpv source as a patch, in `native-lsfg-licenses/`.

### Fixed

- **LSFG did not start with Lossless Scaling 3.3** ("missing resource 353").
  That update removed the Vulkan copies of the shaders. HyperMPV now uses the
  Direct3D originals: directly on the default Direct3D 11 renderer, translated
  on Vulkan.
- **LSFG 3.1 picture quality**: the coarsest motion level read the wrong
  texture, and the first stages weren't told they were first. Generated frames
  now match Lossless Scaling's own output on Direct3D 11.
- **Uneven LSFG pacing in MKV files** whose frame rate divides the refresh rate
  (30 or 60 fps at 120 Hz, 24 fps at 144 Hz). MKV rounds its timestamps to
  whole milliseconds, and the x2 / x3 / x4 modes followed that rounding.
- **Frame Interpolation > Heavy x3 (RIFE 4.26 x3)** pointed at a folder that
  doesn't exist and never started.

## 2026-12-01

### Fixed

- **Magnet links ignored the TorBox provider.**
  `scripts/Custom_Torrent_Magnet_Streaming.lua` only knew Real-Debrid, so a
  pasted magnet went to Real-Debrid even with TorBox selected. Magnets now
  follow the same provider switch as `.torrent` files: with TorBox selected
  they're handed to `scripts/Custom_Torrent_TorBox_Streaming.lua`, which adds
  them through TorBox's API, shows caching progress, builds the playlist, and
  remembers them by infohash so pasting the same magnet again plays instantly.

## 2026-11-29 — HyperMPV

The project is now called **HyperMPV** (previously MPVonCrack).

### Added

- **LSFG frame generation** — x2 / x3 / x4 "smooth", "video FPS" and
  "every refresh" modes in the Frame Interpolation menu, running inside mpv's
  GPU renderer after any upscaler (`scripts/Custom_LSFG_3_1.lua`,
  `vs/FrameInterpolation/LSFG/`). Uses the shaders from your own Lossless
  Scaling installation; nothing from it is bundled.
- **Continue on tablet** — `scripts/Custom_Upscale_Bridge_Handoff.lua` lets
  [Upscale Bridge](https://github.com/Kristijan1001/Upscale-Bridge) continue
  the current video and playlist on an Android tablet and hand it back.
- `bridge-engine/` — a GPU-enabled mpv build used by Upscale Bridge's PC engine.

### Changed

- Updated `mpv.exe` (newer FFmpeg) and `yt-dlp.exe`.
- TorBox streaming fixes.

## 2026-08-19

### Added

- **`scripts/Custom_Twitch_AdBlock.lua`** — blocks Twitch ads.

  Twitch uses server-side ad insertion: ad segments are stitched into the same
  HLS stream, off the same CDN, with the same URL shape as the real content.
  There is nothing to pattern-match, which is why uBlock-style filter lists do
  nothing here. The only thing that works is fetching a *different* master
  playlist — one requested without your auth token — from a public proxy.

  On load it rewrites `twitch.tv/<channel>` to that playlist. Only the master
  playlist goes through the proxy; every variant playlist inside it points
  straight at Twitch's CDN, so all video still comes direct from Twitch. Three
  proxies are tried in order, and if all of them are down it falls back to
  normal yt-dlp resolution rather than failing to play.

  Two things worth knowing:
  - **Live rewind does not work while this is active.** The proxy playlist is
    not seekable. `force-seekable=yes` was tried and rejected — it flips the
    `seekable` property to yes but real seeks still fail, so it only made the
    UI lie.
  - The playlist request must carry `allow_source=true` or the proxies return
    transcodes only. Measured on a live channel: without it the playlist topped
    out at 1280x720; with it, 1920x1080.

- **`scripts/Custom_Kick_Live_Timeline.lua`** — honest seek bar on Kick.

  Kick live streams came through ytdl_hook advertising the full elapsed stream
  time as a seekable duration. Measured on a live channel: mpv reported
  `duration = 16928s` (4h42m) with `seekable=yes`, while only ~6.5s was really
  buffered — so uosc drew a four-and-a-half-hour scrubber over about six
  seconds of real data, and dragging anywhere else did nothing.

  Opening Kick's HLS URL directly instead reports only what mpv actually has:
  `duration = 15.7s`, `seekable=no`, same stream at the same moment.

  Live channels only — `kick.com/video/...` VODs, clips and browse pages are
  left to ytdl_hook, where a full seekable timeline is correct.

  This is **not** an ad blocker. Kick's live playlist carries no stitched ads
  that reach mpv: its only `EXT-X-DATERANGE` tags are `CLASS="timestamp"` and
  `CLASS="live-video-net-stream-source"` (`source="live"`), i.e. plain
  metadata, no SCTE-35. Kick does use SSAI, but on the web-player path, which
  yt-dlp does not go through.

- `script-opts/twitch_adblock.conf` and `script-opts/kick_live_timeline.conf`.

### Fixed

- **TorBox: opening a folder of `.torrent` files could freeze mpv for minutes.**

  `process()` uploads every `.torrent` in the folder before playing the one you
  opened, and each got its own readiness poll of 150 × 2s. A folder of nine
  uncached torrents was a 45-minute worst case. Four changes:

  - Only the torrent you actually opened gets the ~5 minute wait. The rest of
    the folder gets a quick probe and joins the playlist on a later launch once
    TorBox has them.
  - Permanent API rejections ("larger than 200GB", "upgrade your plan") are
    remembered as rejections instead of being re-uploaded on every single
    launch. Eight oversized torrents cost one round trip each, once, instead of
    once per start.
  - The poll loop now gives up after 3 consecutive unusable responses. If
    `mylist` returned unparseable JSON or `success:false`, the old loop treated
    that identically to "still downloading" and ground through all 150
    iterations in silence.
  - Failures show on the OSD. `msg.error` only reaches the log file, which is
    disabled by default, so a refusal was indistinguishable from a hang.

- **`[debrid_resilience]` never applied to TorBox streams.**

  The profile condition matched `^https?://`, but the TorBox script writes
  `torbox://<id>/<id>` into the playlist and only swaps in the real https URL
  later, in its `on_load` hook — so `path` was never https and the profile
  never fired. Real-Debrid was covered, because its playlist entries are real
  `https://real-debrid.com/d/` links.

  The visible symptom was TorBox-only mid-playback freezes of about a minute:
  with no `rw_timeout` override a stalled socket sat on mpv's 60s
  `network-timeout` default, while RD recovered in ~5s. The condition now also
  matches `^torbox://`, with a scoped `network-timeout = 15` inside the profile
  (verified scoped — the global property still reads 60 at idle).

  Worth remembering generally: a `profile-cond` on `p.path` sees the *playlist
  entry*, not whatever a script later puts in `stream-open-filename`.
