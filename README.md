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
./install.sh [--fonts|--apps|--config|--full|--greeter|--theme|--update|--restore|--dry-run|--help]
```

| Option | What it does |
| --- | --- |
| `--fonts` | Installs the font packages only |
| `--apps` | Installs shell & app packages (optional Bluetooth), enables services, and applies post-install fixes |
| `--config` | Syncs dotfiles into `~/.config` (backing up replaced files to `~/.config_backup_*`) and installs `quickgreet` |
| `--full` | Full setup: fonts, programs, configs, login screen, services, and post-install fixes |
| `--greeter` | Installs/updates only the `quickgreet` login screen (`/usr/share/quickgreet`) and enables `greetd` |
| `--theme` | Installs the [WhiteSur](https://github.com/vinceliuice/WhiteSur-icon-theme) icon theme in red, the one I use, and turns it on (`--full` asks if you want it) |
| `--update` | Updates the dotfiles, keeping your local settings and a backup of the replaced files in `~/.config_backup_update` |
| `--restore` | Puts back the files saved in one of the backups; what it replaces goes to a new backup |
| `--dry-run` | Lists the files `--update` would add, replace or delete, without changing anything (`--dry-run --config` does the same for `--config`) |
| `-h`, `--help` | Prints usage information |

> **Tip:** Run `./install.sh` as your normal user (not `root`) — it calls `sudo` only when needed.

OBS: Some of my configs are still messy or broken. I plan to clean and fix them later. I’m publishing this now because a few of my friends showed interest.

  ![Terminal, file manager, notification, control center, overview, emoji picker, settings and wallpaper change](screenshots/demo.gif "Demo")
<details>
<summary>Screenshots</summary>

  ![alt text](screenshots/Screenshot_01.jpg "Screenshot")
  ![alt text](screenshots/Screenshot_02.jpg "Screenshot")
  ![alt text](screenshots/Screenshot_03.jpg "Screenshot")
  ![alt text](screenshots/Screenshot_04.jpg "Screenshot")
  ![alt text](screenshots/Screenshot_05.jpg "Screenshot")
  ![alt text](screenshots/Screenshot_06.jpg "Screenshot")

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
