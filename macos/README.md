# Movies Server for macOS

A standalone menu bar app for streaming local videos over HTTP. It uses Swift, AppKit,
SwiftUI, Network.framework and IOKit. It runs only when you open it and installs no
login item or background service.

## Build and launch

On macOS 13 or later with Swift 6.1 and the Xcode Command Line Tools, run these
commands from the repository root.

```sh
cd macos
./build.sh
open "build/Movies Server.app"
```

The build is locally signed for the current Mac. You can copy the app to Applications.
Quit the previous copy before rebuilding. The build generates the menu bar mark and
app icon from the same vector drawing.

## Sharing

1. Stop any Docker container or other server using the same address and port.
2. Review the folders, LAN address and port on first launch. Choose **This Mac only**
   for local testing. Select **Save & Start** to share. Allow incoming connections
   if macOS prompts you and you trust the network.
3. Click the clapperboard in the menu bar. Click the address to copy it. In Kodi,
   add it under Videos → Files → Add videos → Browse → Add network location → HTTP.
   Keep an existing source if its address and port match.

A single folder is served directly at `/`. With multiple folders, the top level
lists each folder by name. Use unique folder names. Switching between these layouts
changes the paths of individual videos. Changing folders or the listening address
restarts the server and ends current transfers. Sleep settings apply without restarting.

The app remembers settings and starts serving when reopened. **Stop Server** keeps
the menu available. **Quit Movies Server** exits the app. If your Mac changes IP,
choose its new address in Settings and update your player.

Use only on a trusted home network. There is no password or encryption. Anyone who
can reach the selected address and port can read shared files. Never forward this port
to the internet. The server supports GET, HEAD, directory browsing and single byte
ranges for seeking. It skips dotfiles and symbolic links and does no transcoding.

## Sleep behavior

**Prevent sleep while playing** is on by default. A client receiving at least 512 KiB
of the same video, with gaps shorter than 30 seconds, starts a macOS idle-sleep
assertion. Browsing, HEAD requests and subtitles do not count. A video download
counts just like playback. A recent client is a distinct IP that reached the
threshold and received video data within the past 30 seconds.

The **Grace period** defaults to 10 minutes and accepts 1–120 minutes. It starts
at the most recent qualifying video write across all clients. Players may buffer
ahead or continue reading after pause. Set a longer period for long pauses.
When the period ends, the Mac returns to its usual sleep policy. The display
can turn off throughout. Disabling the switch, stopping the server or quitting
releases the assertion immediately. This does not wake a sleeping Mac or override
lid closure or manual sleep.

## Tests

From this directory, run `./test.sh` with Python 3 available, or `./test.sh --wait`
to include a real one-minute assertion expiry. The tests use temporary media,
isolated preferences and a loopback listener. They check menu state, transfer
behavior, preference changes and macOS power assertions.
