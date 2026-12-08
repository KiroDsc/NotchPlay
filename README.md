
# NotchPlay

> Turn your MacBook notch into something useful.

https://github.com/user-attachments/assets/afb08b2a-9d22-4fcf-a6ab-ca84d34f7cbe

A free, open-source alternative to [Notchy](https://lo.cafe/notchnook) / NotchNook / boring.notch for macOS. Turns your MacBook's notch into an interactive hub: music player, timer with Horloge sync, Pomodoro, notes, clipboard history, system monitoring, devtools and more.

![macOS](https://img.shields.io/badge/macOS-13%2B-black?logo=apple)
![Swift](https://img.shields.io/badge/Swift-5.9-orange?logo=swift)
![License](https://img.shields.io/badge/license-MIT-blue)

## Features

### Music player
- Full now-playing display: cover art, title, artist, album
- Real-time progress bar with **click-to-scrub**
- Play / Pause / Previous / Next controls
- **System volume** slider (not just app volume)
- **Like button** for Spotify (sends `⌘S` via System Events)
- **Synced lyrics** via [LRCLIB](https://lrclib.net/) — scrolls with the track
- **Spotify share** — one click copies the track URL to clipboard
- Works with Spotify and Apple Music (via AppleScript fallback)

### Always-on pill
- Tiny pill that lives on the notch — invisible when idle
- Shows album cover ring + 3 audio bars (bass/mid/treble) when music plays
- Shows countdown timer ring with remaining time when a timer is active
- Extends only when content needs to be shown, respects the physical notch

### Timer / Pomodoro
- Quick presets (1/5/10/25 min) + custom input
- Progress ring with live remaining time
- **System notification** when it ends
- Optional **Clock.app sync** via a user Shortcut (one-time setup)
- **Pomodoro mode** — 25 min focus / 5 min break auto-cycling, saved daily count

### 9 pinned sections
Click the notch to open the full panel (820×320) with:
- **Home** — launcher of favorite apps you add yourself
- **Music** — full player + lyrics side-by-side
- **Clock** — timer + Pomodoro
- **Notes** — TODO list with priorities (red/yellow/gray), filters, persistent
- **Clipboard** — history of last 12 text copies, click to re-copy
- **System** — live CPU/RAM gauges + Bluetooth device battery levels (AirPods, mouse, keyboard)
- **Devtools** — kill a TCP port by number, flush DNS, toggle Finder hidden files
- **Settings** — caffeine toggle, info
- **Apps** — grid of currently running apps

### Top status bar
- Weather with temperature (IP geolocation, Open-Meteo API, no key)
- Bluetooth battery levels (up to 2 devices shown inline)
- Network throughput (shows when there's traffic)
- Mac battery with health % and estimated time in tooltip
- Volume + mic icons, caffeine toggle, screenshot button
- Next calendar event banner when a meeting is within 60 minutes

### Productivity shortcuts
- **Global hotkey `⌃⌥N`** — toggle the pinned panel from anywhere
- **Scroll on the pill** — adjusts system volume
- **Click outside** the pinned panel to close
- **Drag-and-drop file** support on pill
- Automatic language — French / English / Spanish / German based on system locale

## Installation

### Requirements
- macOS 13 Ventura or newer
- MacBook with a notch (M1 Pro/Max 14"/16" or M2/M3 Air and newer)
- Xcode Command Line Tools: `xcode-select --install`

### Build from source
```bash
git clone https://github.com/KiroDsc/NotchPlay.git
cd NotchPlay
chmod +x build.sh
./build.sh
open NotchPlay.app
```

First launch: Gatekeeper may complain. **Right-click → Open → Open anyway**. Second launch is normal.

### Permissions it will ask for
- **Automation** (for System Events + Spotify): required for volume, like, timer sync
- **Notifications**: for timer alerts
- **Calendar**: optional, only if you want the next-event banner

## Optional Clock.app timer sync

Apple's Clock.app has no public API to create timers programmatically. Workaround via a user Shortcut:

1. Open **Shortcuts.app** → **+** → new shortcut
2. Add action **"Start Timer"** (Clock category)
3. Set duration to variable: **Shortcut Input**
4. Name the shortcut exactly: `NotchPlay Timer`
5. Save

Optionally create a second shortcut `NotchPlay Timer Stop` with action **"Stop Timer"** to also stop the Clock.app timer when you stop one in NotchPlay (if that action exists in your macOS version — not all have it).

## Keyboard shortcuts

| Key | Action |
|-----|--------|
| `⌃⌥N` | Toggle the pinned panel |
| `Esc` | Close the pinned panel |
| Scroll on pill | Adjust volume |

## Honest caveats

- Uses the private Apple `MediaRemote` framework for now-playing (falls back to AppleScript for Spotify / Music when it's locked, which is the case on macOS 26 Tahoe).
- Audio bars are not real FFT — they're pseudo-reactive to playback. Real FFT would require ScreenCaptureKit audio capture (lots of code + Screen Recording permission).
- Clock.app one-way sync only (NotchPlay → Clock via Shortcut). Reading Clock.app timers is not possible — Apple exposes nothing.
- Spotify like uses `⌘S` via System Events (Accessibility permission needed on first use).
- No Mac App Store distribution because of private API usage.

## Not implemented (contributions welcome)

- Real FFT visualizer via ScreenCaptureKit audio
- Notification mirroring in the notch (Dynamic-Island style)
- AirPlay / audio output device picker (private CoreAudio API)
- Native window management (snap zones)

## Credits

Built with love. Inspired by [Notchy](https://lo.cafe/notchnook), [boring.notch](https://github.com/TheBoredTeam/boring.notch), and the Dynamic Island on iPhone.

Lyrics powered by [LRCLIB](https://lrclib.net/) (free, no key).
Weather powered by [Open-Meteo](https://open-meteo.com/) (free, no key).

## License

[MIT](LICENSE) — do whatever you want with it.
