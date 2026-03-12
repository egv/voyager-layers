# voyager-layers

A tiny macOS daemon that keeps your ZSA keyboard layers in sync with your active input source.
Switch to Russian in macOS — your Voyager switches to layer 1. Switch back to English — layer 0.
No more manual sync. No more mismatched states.

```
┌──────────────┐      TIS notification       ┌──────────────────┐      kontroll       ┌──────────────┐
│    macOS     │  ──────────────────────────▶  │  voyager-layers  │  ─────────────────▶  │   Voyager    │
│ input source │                               │     (daemon)     │     set-layer N     │  (keyboard)  │
└──────────────┘                               └──────────────────┘                     └──────────────┘
```

---

## Why

The USB HID protocol is one-directional for input source state — your keyboard has no idea what language
macOS is using. The common workaround (one key sends both a layer toggle and an OS hotkey) drifts out of
sync the moment you switch languages via mouse, menu bar, or another keyboard.

**voyager-layers** flips the direction: macOS tells the keyboard what to do via [Kontroll](https://github.com/zsa/kontroll), ZSA's official CLI for controlling keyboards through the Keymapp API.

---

## Requirements

- macOS 12+
- [Keymapp](https://www.zsa.io/flash) v1.3.2+ with **API enabled** (Keymapp → Settings → Enable API)
- [Kontroll](https://github.com/zsa/kontroll/releases) installed and in your PATH
- Xcode Command Line Tools (`xcode-select --install`)

---

## Install

One command:

```bash
git clone https://github.com/YOUR_USERNAME/voyager-layers.git
cd voyager-layers && ./scripts/install.sh
```

This will build the binary, create a default config, install a LaunchAgent, and start the daemon.

### Manual build

```bash
make build                # build only
sudo make install         # build + install to /usr/local/bin
```

---

## Configure

### 1. Find your input source IDs

```bash
voyager-layers --list
```

Output:

```
  Installed keyboard input sources:

  ABC
    ↳ com.apple.keylayout.ABC

  Russian
    ↳ com.apple.keylayout.Russian

  Russian - PC
    ↳ com.apple.keylayout.RussianWin
```

### 2. Edit the config

```bash
$EDITOR ~/.config/voyager-layers/config.json
```

```json
{
  "kontrollPath": "/usr/local/bin/kontroll",
  "logLevel": "info",
  "debounceMs": 50,
  "mappings": [
    {
      "inputSource": "com.apple.keylayout.ABC",
      "layer": 0,
      "label": "English"
    },
    {
      "inputSource": "com.apple.keylayout.Russian",
      "layer": 1,
      "label": "Russian"
    }
  ]
}
```

Add as many mappings as you need — Ukrainian, Hebrew, Japanese, whatever.
Each mapping ties a macOS input source ID to a keyboard layer number.

| Field | Description |
|-------|-------------|
| `inputSource` | Full or partial input source ID from `--list` |
| `layer` | Target layer number in your Oryx/QMK layout |
| `label` | Human-readable name (shown in logs) |
| `kontrollPath` | Path to the `kontroll` binary |
| `logLevel` | `debug`, `info`, `warn`, or `error` |
| `debounceMs` | Ignore rapid duplicate switches (default: 50ms) |

### 3. Restart the daemon

```bash
launchctl kickstart -k gui/$(id -u)/com.voyager-layers.daemon
```

---

## Usage

```
voyager-layers              # start (usually via LaunchAgent)
voyager-layers --init       # create default config
voyager-layers --list       # list macOS input sources
voyager-layers --config ~   # use custom config path
voyager-layers --version    # print version
```

### Logs

```bash
tail -f ~/Library/Logs/voyager-layers.log
```

```
12:34:01 → voyager-layers started
12:34:01 → Watching 2 mapping(s):
12:34:01 →   English → layer 0
12:34:01 →   Russian → layer 1
12:34:01 → English → layer 0
12:34:05 → Russian → layer 1
12:34:08 → English → layer 0
```

---

## Uninstall

```bash
./scripts/uninstall.sh
```

Stops the daemon, removes the binary and LaunchAgent. Optionally removes the config.

---

## How it works

1. The daemon subscribes to `com.apple.Carbon.TISNotifySelectedKeyboardInputSourceChanged` — a
   distributed notification that macOS fires whenever the active input source changes.

2. On each notification, it reads the current input source ID via the Text Input Source API.

3. It looks up the matching layer in your config and calls `kontroll set-layer N`.

4. Kontroll talks to Keymapp via gRPC over a Unix socket, and Keymapp sends the layer
   change to your keyboard over USB.

The daemon is stateless between launches, ~2MB in memory, and does nothing between input source changes.

---

## Keyboard setup tips

On the Voyager side (Oryx or QMK):

- **Don't** put language-switching keys on the keyboard. Let macOS handle that (Ctrl+Space, Caps Lock,
  or whatever you prefer). The daemon will follow.

- **Do** set up distinct layers for each language. For most people, the layers will have identical
  physical layouts — the difference is that macOS interprets the keycodes differently depending on the
  active input source.

- If you use a custom Russian layout where keycodes differ from standard ЙЦУКЕН-on-QWERTY, that's
  where per-language layers become essential — map each key to the correct keycode for that layout.

---

## Limitations

- **ZSA keyboards only.** Kontroll/Keymapp is ZSA-specific. For ZMK keyboards (Glove80, Go60, etc.),
  see the discussion in [this issue](#) about extending ZMK Studio's RPC protocol.

- **Keymapp must be running.** The daemon communicates through Keymapp's API socket.

- **USB only for now.** Kontroll works over USB. Bluetooth support depends on Keymapp.

---

## License

MIT
