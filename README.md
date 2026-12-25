# My dots and stuff that i use

## Installation

### Requirements

- Arch Linux (uses `pacman` and `sudo`)
- `git`, to clone this repo
- `rsync`, used to sync configs *(installed automatically when running `--full`)*

### Usage

Run interactively with a menu:

```sh
./install.sh
```

Or pass an option directly:

```sh
./install.sh [--fonts|--apps|--config|--full|--greeter|--update|--help]
```

| Option | What it does |
| --- | --- |
| `--fonts` | Installs the font packages only |
| `--apps` | Installs shell & app packages (optional Bluetooth), enables services, and applies post-install fixes |
| `--config` | Syncs dotfiles into `~/.config` (backing up replaced files to `~/.config_backup_*`) and installs `quickgreet` |
| `--full` | Full setup: fonts, programs, configs, login screen, services, and post-install fixes |
| `--greeter` | Installs/updates only the `quickgreet` login screen (`/usr/share/quickgreet`) and enables `greetd` |
| `--update` | Updates dotfiles cleanly without creating backup folders, preserving local customizations (`theme.lua`, `monitors.lua`, `gaming.lua`, `autostart.lua`, `input.lua`, `hypridle.conf`, `quicklock.json`, `quickgreet.json`, `fish_variables`, `xsettingsd.conf`, `starship.toml`, `pavucontrol.ini`) and any extra files you added outside `qsbar`, `quicklock` and `quickgreet`, and refreshing `quickgreet` if installed |
| `-h`, `--help` | Prints usage information |

> **Tip:** Run `./install.sh` as your normal user (not `root`) — it calls `sudo` only when needed.

### Brightness keys

If your laptop's brightness keys work backwards (mine does), turn on **Settings → Keyboard → Invert brightness keys**.

### Tests

GitHub Actions runs everything on Arch for each push, and pushing a `v*` tag publishes a release if it all passes. To run the tests locally (needs `rsync`, `lua`, `quickshell` and `sway`):

```sh
python3 -m unittest discover -v -s tests
python3 tests/mutations.py   # puts each fixed bug back and checks that the tests catch it
```

OBS: Some of my configs are still messy or broken. I plan to clean and fix them later. I’m publishing this now because a few of my friends showed interest.

  ![alt text](screenshots/Screenshot_01.png "Screenshot")
<details>
<summary>Screenshots</summary>

  ![alt text](screenshots/Screenshot_01.png "Screenshot")
  ![alt text](screenshots/Screenshot_02.png "Screenshot")
  ![alt text](screenshots/Screenshot_03.png "Screenshot")
  ![alt text](screenshots/Screenshot_04.png "Screenshot")
  ![alt text](screenshots/Screenshot_05.png "Screenshot")
  ![alt text](screenshots/Screenshot_06.png "Screenshot")

</details>

Credits to the people who helped me achieve my 'rice':

[end_4](https://github.com/end-4/dots-hyprland)

[BreadOnPenguins](https://github.com/BreadOnPenguins)

[Alexays](https://github.com/Alexays/Waybar)

[TheFrankyDoll](https://github.com/TheFrankyDoll/win10-style-waybar)

[ErikReider](https://github.com/ErikReider/SwayNotificationCenter)

[lvntcnylmz](https://github.com/ErikReider/SwayNotificationCenter/discussions/183#discussioncomment-5120181)

[saneAspect](https://www.youtube.com/@saneAspect)

[JaKooLit](https://github.com/JaKooLit/Hyprland-Dots)

[Samillion](https://github.com/Samillion/ModernZ)
