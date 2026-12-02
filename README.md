# CleanCouchTV

**Clean the ads and bloatware off any Android TV or Google TV, then choose your home screen: keep the TV's own (now clutter-free) or switch to the Couch TV home screen.**

No root, no cable, nothing uninstalled, and a one-command restore.

CleanCouchTV combines two open-source projects into one guided setup:

| Step | What happens | Powered by |
|---|---|---|
| 1. Connect | Reaches the TV over Wi-Fi with network ADB (the TV asks you to allow this computer once). | [CleanYourTV](https://github.com/Gathin23/cleanyourtv) `tools/tv.py` |
| 2. Clean up | Picks a tested debloat list for your model (530+ models, 145+ brands), lets you keep any app you use, saves a restore record, then disables ads, telemetry, sponsored rows and preloaded junk with `pm disable-user`. | [CleanYourTV](https://github.com/Gathin23/cleanyourtv) `tools/disable.sh` |
| 3. Choose | **Keep the TV's own home screen**, or **install Couch TV**: scenes with a glass clock, your apps in your order, Keep watching across apps. | [Couch TV](https://github.com/Seagey/couch-tv) `tv-home/tools/apply.sh` |

## Quick start

**1. On the TV:** Settings → Device Preferences (or System) → About → press OK on **Build** seven times. Go back → **Developer options** → turn on **USB debugging** (and **Network debugging** / **ADB debugging** if your TV has that switch). Keep the TV on, on the same Wi-Fi as your computer.

**2. On your computer** (needs Python 3.11+; on Windows also [Git for Windows](https://git-scm.com/download/win)):

macOS / Linux:

```bash
git clone https://github.com/ChaitanyaVenky/CleanCouchTV.git
cd CleanCouchTV
./setup.sh                 # or: ./setup.sh 192.168.1.50
```

Windows (PowerShell):

```powershell
git clone https://github.com/ChaitanyaVenky/CleanCouchTV.git
cd CleanCouchTV
.\setup.ps1                # or: .\setup.ps1 -TvHost 192.168.1.50
```

**3. Follow the prompts:**

1. The script can search your Wi-Fi for TVs, or you type the TV's IP address.
2. Accept **"Allow USB debugging?"** on the TV (tick *Always allow*).
3. Pick the tested list for your model (best match first), a list suggested from what most tested lists disable, or your own list.
4. Review the apps that will be disabled and type the numbers of any you use (a streaming app, Chromecast, the voice assistant) to keep them.
5. Choose your home screen:
   - **1 — Keep the TV's own home screen.** Done: the stock launcher stays, minus the ads and clutter.
   - **2 — Install Couch TV.** Answer two optional questions (who watches, your country), review the dry run, and confirm. The official signed `couch-tv-home.apk` is downloaded from the [Couch TV releases](https://github.com/Seagey/couch-tv/releases) and checked against the release's `SHA256SUMS.txt` before it is installed.

## Undo

```bash
./restore.sh 192.168.1.50          # Windows: .\setup.ps1 -Restore -TvHost 192.168.1.50
```

This puts the TV's own home screen back (if Couch TV was installed, optionally uninstalling it) and re-enables every app the clean-up disabled, from the record saved **before** the first change. With only the TV remote: Settings → Apps → See all apps → Show system apps → open a disabled app → **Enable**.

## Safety

- **Nothing is uninstalled.** Apps are disabled for the main user only and come back with `./restore.sh`.
- **Home screens and the Google TV setup wizard are never disabled**, whichever home you choose. Some Google TVs boot-loop after a restart without them.
- **Built-in guards** (from CleanYourTV) refuse to disable core Android packages, the drivers behind HDMI/AV inputs, and the apps that open Settings, and read the TV back afterwards to confirm what actually changed.
- **A restore record is written before anything changes.** If the run stops halfway, run it again; the first record wins.
- **Security:** once you are finished, turn USB/Network debugging off in Developer options. ADB keys are stored in `cleanyourtv/tools/adbkey/` (git-ignored) and grant shell access to any TV that trusts them, so do not share them.

## Supported TVs

| Platform | Clean-up | Couch TV home |
|---|---|---|
| Google TV, Android TV (TCL, Sony, Xiaomi, Philips, Hisense Android, Nvidia Shield, Chromecast…) | Yes | Yes |
| Amazon Fire TV (Fire OS) | Yes | Partial (Amazon's home flashes up first) |
| Samsung (Tizen), LG (webOS), Roku, Vizio, Hisense VIDAA | No (no ADB) | Not through this tool; see the [Couch TV project](https://github.com/Seagey/couch-tv) |

Browse the tested lists in [`cleanyourtv/examples/`](cleanyourtv/examples/). Your model not there? Choose **Suggested list** and review it carefully, or bring your own list.

## Advanced

| Need | How |
|---|---|
| Paired Wireless debugging (Chromecast with Google TV, Google TV Streamer, port 5555 closed) | Pair with Google's `adb`, then `TV_ADB_BINARY=/path/to/adb ./setup.sh <ip>:<port>`. See [`cleanyourtv/tools/native-adb.md`](cleanyourtv/tools/native-adb.md). |
| A specific Couch TV version | `COUCHTV_VERSION=v0.13.20 ./setup.sh` |
| A Couch TV APK you built yourself | `COUCHTV_APK=/path/to/couch-tv-home.apk ./setup.sh` |
| Couch TV's extra privacy clean-up | `PRIVACY=1 ./setup.sh` ([details](couchtv/docs/PRIVACY.md)) |
| Names, weather, look, scenes | Edit `couchtv/config.json` ([all keys](couchtv/docs/CONFIG.md)), then run `./setup.sh` again. |
| Re-apply after a firmware update | Run `./setup.sh` again: it offers to re-run the same list. Also: `cd cleanyourtv && tools/venv/bin/python -I tools/check.py ../state/<tv>/debloat.txt` |

## Repository layout

```
setup.sh / setup.ps1     guided setup (clean-up, then the home screen choice)
restore.sh               undo everything setup.sh did
scripts/helper.py        list matching, list review, Couch TV config and checksum helpers
cleanyourtv/             debloat engine and 530+ tested lists (from CleanYourTV, MIT)
  tools/                 tv.py, disable.sh, restore.sh, recovery.py, check.py, match.py
  examples/<model>/      debloat.txt per TV model, with notes
  docs/                  troubleshooting, restore and firmware-update guides
couchtv/                 Couch TV home installer (from Couch TV, MIT)
  tv-home/tools/         apply.sh, undo.sh, remove-all.sh, tvadb.py, home-config.py
  bridge/                settings reader used by home-config.py
  docs/                  config, privacy, uninstall and troubleshooting guides
state/<tv>/              per-TV working list and choices (created at run time, git-ignored)
```

## Troubleshooting

- **Cannot reach the TV:** check the IP, that USB debugging (and Network debugging, if present) is on, and that you accepted the prompt on the TV. More: [`cleanyourtv/docs/TROUBLESHOOTING.md`](cleanyourtv/docs/TROUBLESHOOTING.md).
- **Couch TV is not in front after pressing Home:** on Google TV, check Settings → Accessibility → **Home button watch** is on. More: [`couchtv/docs/TROUBLESHOOTING.md`](couchtv/docs/TROUBLESHOOTING.md).
- **Something broke after the clean-up:** run `./restore.sh <tv ip>`, then run `./setup.sh` again and keep the app in question.

## Credits and license

MIT licensed. This project redistributes code from [CleanYourTV](https://github.com/Gathin23/cleanyourtv) (© 2026 Gathin) and [Couch TV](https://github.com/Seagey/couch-tv) (© 2026 Seagey), both MIT. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). Not affiliated with Google, Amazon or any TV maker; use at your own risk.
