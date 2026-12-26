# Keytone for Mac

[Русский](../README.md) · [Download Keytone.zip](https://github.com/M1sch1ef037/Keytone/releases/latest/download/Keytone.zip) · [Releases](https://github.com/M1sch1ef037/Keytone/releases)

Keytone plays keyboard, mouse and trackpad sounds from the macOS menu bar. Choose from eight keyboard packs and set separate levels for typing, clicks and scrolling. It runs offline on Apple Silicon Macs with macOS 14.2 or later. The interface is in Russian.

<p align="center"><img src="sounds.png" width="45%" alt="Switch selection and volume sliders"> <img src="settings.png" width="45%" alt="Trackpad timing and automatic pause settings"></p>

## First launch

1. Unzip **Keytone.zip**, move **Keytone.app** into **Applications** and open it. Look for the keyboard icon in the menu bar.
2. Click a switch name to preview it. No permission is required for previews.
3. To enable sounds in other apps, click **Разрешить** (Allow). Open **System Settings → Privacy & Security → Input Monitoring** and enable Keytone. Restart it if prompted.
4. Close the panel and type in Notes. Right-click the menu bar icon to mute or unmute.

This build is ad hoc signed and has not been notarized by Apple. Check the SHA-256 digest on the release page and open the app only if you trust the source. See [Apple’s guide](https://support.apple.com/en-us/102445) or build it locally.

## Controls

| Russian label | Function |
| --- | --- |
| Клавиатура / Клики / Прокрутка | Keyboard, clicks and scrolling. Each has a preview, slider and switch. |
| Настройки | Settings. Toggle stereo positioning, key release sounds and launch at login. |
| Выровнять звук тапа | Spreads out the press and release sounds of an isolated quick tap to 90 ms. Input itself stays immediate. |
| Автопауза | Pause while the mic is in use, another app has an active audio output stream, a window is full screen or a display is mirrored. Only the mic rule is enabled by default. |
| Выйти | Quit Keytone. |

If previews work but typing is silent after an update, quit Keytone, remove its old entry from Input Monitoring with **−**, add the installed copy with **+**, enable it and reopen the app. Test clicks outside the panel. If needed, quit and launch again. Check the pause status below the app name.

Keytone uses a listen-only event tap. It does not store typed text, log keystrokes or transmit events. It checks audio activity without recording the microphone. Preferences stay on the Mac.

## Build and test

Install Xcode with command line tools. From a checkout run `./build.sh` and then `open Keytone.app`. Run `./Keytone.app/Contents/MacOS/Keytone --test` in a graphical session for timing, offline audio and panel rendering checks. This writes two PNG files in the current directory. Use `--audio-test` for a short audible playback test.

Code is available under the [MIT license](../LICENSE). Keyboard sounds from Mechvibes (https://mechvibes.com). See [Credits.txt](../Credits.txt) for third-party audio sources and license notices.
