# My dots and stuff that i use

## Installation

### Requirements

- Arch Linux (uses `pacman` and `sudo`)
- `git`, to clone this repo
- `rsync`, used to sync configs *(installed automatically when running `--full`)*

### Usage

Download it:

```sh
git clone https://github.com/ThalesAdriel/my-dots
cd my-dots
```

Run interactively with a menu:

```sh
./install.sh
```

Or pass an option directly:

```sh
./install.sh [--fonts|--apps|--config|--full|--greeter|--theme|--update|--upgrade|--restore|--check|--dry-run|--help]
```

| Option | What it does |
| --- | --- |
| `--fonts` | Installs the font packages only |
| `--apps` | Installs shell & app packages (optional Bluetooth), enables services, and applies post-install fixes |
| `--config` | Syncs dotfiles into `~/.config` (backing up replaced files to `~/.config_backup_*`) and installs `quickgreet` |
| `--full` | Full setup: fonts, programs, configs, login screen, services, and post-install fixes. It finds out what this computer needs (graphics driver, Bluetooth, keyboard, icons...), shows it and asks only once |
| `--greeter` | Installs/updates only the `quickgreet` login screen (`/usr/share/quickgreet`) and enables `greetd` |
| `--theme [color]` | Installs the [WhiteSur](https://github.com/vinceliuice/WhiteSur-icon-theme) icon theme and turns it on, in the color you pick: `red` (the one I use), `blue`, `purple`, `pink`, `orange`, `yellow`, `green`, `grey` or `nord` (`--full` does it too, unless you already have icons of your own) |
| `--update` | Updates the dotfiles, keeping your local settings and a backup of the replaced files in `~/.config_backup_update` |
| `--upgrade` | Downloads the newest version (`git pull`) and does the same as `--update`. Settings also says when there is one, and has a button for this |
| `--restore` | Puts back the files saved in one of the backups; what it replaces goes to a new backup |
| `--check` | Looks for missing packages, disabled services and config errors, and says how to fix them, without changing anything |
| `--dry-run` | Lists the files `--update` would add, replace or delete, without changing anything (`--dry-run --config` and `--dry-run --full` do the same for those, and `--full` also shows what it found on this computer) |
| `-h`, `--help` | Prints usage information |

> **Tip:** Run `./install.sh` as your normal user (not `root`) — it calls `sudo` only when needed.

### Main keybinds

| Keys | What they do |
| --- | --- |
| `Super + Space` | App launcher |
| `Super + Return` | Terminal |
| `Super + E` / `Super + W` | File manager / browser |
| `Super + Q` | Close the window |
| `Super + F` / `Super + D` | Fullscreen / maximize |
| `Super + Alt + Space` | Float or tile the window |
| `Super + 1..0` | Go to a workspace (`Alt` too: send the window there) |
| `Super + Tab` | Workspace overview |
| `Super + V` / `Super + .` | Clipboard history / emoji picker |
| `Super + Shift + S` | Screenshot of a region |
| `Super + Shift + X` | Copy the text of a region |
| `Super + I` | Settings |
| `Super + M` | System menu |
| `Super + L` | Lock the screen |

The rest is in [`keybinds.lua`](hypr/hyprland/keybinds.lua). To change one or add your own, use `~/.config/hypr/hyprland/user.lua`, which updates never touch.

  ![Terminal, file manager, notification, control center, overview, emoji picker, settings and wallpaper change](screenshots/demo.gif "Demo")
<details>
<summary>Screenshots</summary>

  ![Desktop with the bar](screenshots/Screenshot_01.jpg "Screenshot")
  ![Luciole, the file manager](screenshots/Screenshot_02.jpg "Screenshot")
  ![Terminal and control center](screenshots/Screenshot_03.jpg "Screenshot")
  ![Workspace overview](screenshots/Screenshot_04.jpg "Screenshot")
  ![Settings, on the Appearance page](screenshots/Screenshot_05.jpg "Screenshot")
  ![Lock screen](screenshots/Screenshot_06.jpg "Screenshot")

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
