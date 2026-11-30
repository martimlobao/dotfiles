# Martim's dotfiles

![Screenshot of my shell prompt](static/screenshot.png)

This repository contains my personal dotfiles, as well as several scripts to install applications
and configure settings. It's built for macOS, and also sets up a leaner command-line environment on
Linux (tested on a Raspberry Pi running 64-bit Raspberry Pi OS, and on Debian and Ubuntu).

Here's a short description of each script in this repository:

- [`bootstrap.sh`](bootstrap.sh) bootstrap install everything, including cloning this repository
  (callable using `bootstrap`)
- [`run.sh`](run.sh) install Homebrew and run all the following scripts
- [`dotsync.sh`](scripts/dotsync.sh) sync and symlink dotfiles from this repository to your home
  directory
- [`macos.sh`](scripts/macos.sh) configure several macOS settings
- [`aerials.py`](scripts/aerials.py) download macOS Aerial live wallpapers (callable using
  `aerials`)
- [`chshell.sh`](scripts/chshell.sh) change shell to zsh
- [`t3.sh`](scripts/t3.sh) run the [T3 Code](https://t3.codes) server in the background on Linux
- [`app.py`](scripts/app.py) CLI tool to manage and sync fonts, tools, and apps using Homebrew,
  [`uv`](https://docs.astral.sh/uv/), and the Mac App Store, listed in[`apps.toml`](apps.toml)
- [`dock.sh`](scripts/dock.sh) configure macOS dock
- [`local.sh`](scripts/local.sh) final local settings, like configuring git user details and
  registering apps using keys stored in 1Password
- [`remote.sh`](scripts/remote.sh) bootstrap a machine over SSH and send it its credentials from
  1Password (callable using `bootstrap <host>`)
- [`bash_traceback.sh`](bash_traceback.sh) helper script used by other scripts to print a more
  helpful traceback on failure (does nothing by itself)

All these scripts are idempotent, meaning they can be run multiple times without issue.

**Warning:** Running these dotfiles blindly will overwrite settings and install apps and fonts that
you probably don't need. Use at your own risk!

## Installation

On a fresh (or not so fresh) macOS or Linux install, run the following command to install Homebrew
and run all scripts. The same command works on both, since the scripts detect the OS themselves:

```bash
bash <(curl -s https://raw.githubusercontent.com/martimlobao/dotfiles/main/bootstrap.sh)
```

For my own convenience, I have a shorter `https://dot.lobao.io` URL that redirects to the same
script. However, you probably shouldn't run arbitrary code from a stranger on the internet, so
unless you're me or you fully trust me, it might be best to use the longer version.

The easier-to-remember command is:

```bash
bash <(curl -L dot.lobao.io)
```

To run the script without interactive prompts, just add `-y` to the end:

```bash
bash <(curl -sL https://dot.lobao.io) -y
```

### Linux and Raspberry Pi

Linux runs the same command, and only needs `curl` and a user with `sudo` (Raspberry Pi OS has
both). Use the 64-bit OS, since Homebrew doesn't support 32-bit ARM. Compared to macOS, Linux:

- installs `git` and Homebrew's prerequisites with `apt` first
- only installs the command-line groups of [`apps.toml`](apps.toml) (`core`, `system-binaries`,
  `shell-tools`, `languages`, `cli-tools`, `linters` and `agents`), skipping the Mac App Store and
  anything macOS-only or too heavy to build on a small machine. To install an app on Linux too,
  move its line into one of these groups
- generates the `en_US.UTF-8` locale, which macOS's ssh client asks for
- installs the [T3 Code](https://t3.codes) server as a background service and signs it in to T3
  Connect (the first run shows a URL and code), so you can drive the host's agents from T3 Code on
  your other devices
- skips the macOS settings, Dock, wallpapers, and 1Password setup in `local.sh`

A headless machine can't unlock 1Password, so bootstrap it from your Mac instead, using the host
name from your `~/.ssh/config` (add `-b <branch>` to test a branch):

```bash
bootstrap hydrogen
```

It runs the same bootstrap on the host over SSH, then reads the host's credentials from 1Password
on the Mac and sends them over, so it works on any machine you reach over SSH, and rerunning it
after a reinstall restores the same key and token. The host gets:

- its own SSH key (`<host> Agent SSH Key` in your Private vault), which GitHub accepts for pushing
  and for signed commits, so you can revoke one machine without touching the others
- your git identity in `~/.gitconfig.private`
- a GitHub CLI login for pull requests, from one classic token (`GitHub Agent Token`) shared by
  every host. GitHub has no API to create tokens, so the first run opens the page to make one
- the token of a read-only [1Password service account](#secrets-for-repos) on the `Dev` vault (kept
  as `<host> 1Password Service Account`), for its shells and the T3 Code service

Then sign in to the agents on the host once (`claude auth login`, `codex login --device-auth`).

### Secrets for repos

Repos keep their secrets in the `Dev` vault and commit a `.env.op` file of references instead of a
`.env`:

```dotenv
CLOUDFLARE_API_TOKEN=op://Dev/myrepo cloudflare/credential
```

Run anything that needs them through `op run --env-file=.env.op -- <command>`. You unlock `op` with
Touch ID on the Mac, while agents, and everything on hosts set up with `bootstrap <host>`, use a
read-only service account per machine (`<machine> 1Password Service Account` in Private), so the
same command works unattended, including in fresh worktrees. Agents can read anything in `Dev`, so
keep personal or high-stakes credentials in Private.

### 1Password Requirements

1Password is required to store secrets used by these scripts. These include but are not limited to:

- `op://Private/GitHub/name` to set your git `user.name`
- `op://Private/GitHub/email` and `op://Private/GitHub/username` to configure git and push to
  GitHub
- `op://Private/GitHub SSH Commit Signing Key/public key` to configure SSH commit signing
- `op://Private/GitHub SSH Authentication Key/public key` to configure SSH authentication
- `op://Private/iStat Menus 6/registered email` and `op://Private/iStat Menus 6/license key` to
  register iStat Menus 6
- `op://Private/Charles/registered name` and `op://Private/Charles/license key` to register Charles
- SSH keys for AWS

## Features

- Symlink dotfiles from this repository to your home directory
- Install apps, fonts, and tools using Homebrew, [`uv`](https://docs.astral.sh/uv/), and the Mac
  App Store
- Set up straightforward Python configuration using `uv`
- Set up macOS Dock with most used apps
- Register and configure iStat Menus 6, Charles, 1Password, AWS CLI, and GitHub CLI
- TouchID for sudo
- Configure git user details
- Configure SSH client
- Configure GPG client

## Managing Apps with `app`

Use the `app` CLI (backed by [`scripts/app.py`](scripts/app.py)) to keep [`apps.toml`](apps.toml)
up to date:

```bash
app add <app> <source> [--group <group>] [--description <text>]
app remove <app>
app validate
app sync [--yes] [--no-cask] [--no-formula] [--no-uv] [--no-mas] [--group <group>]...
```

By default, adding an app will also install it via the chosen source, and removing an app will
uninstall it. Pass `--no-install` to skip those steps and only update `apps.toml`. `sync` installs
every group unless given one or more `--group`, which is how Linux skips the macOS-only groups.

## Aerial Live Wallpapers

This repository contains a [script](scripts/aerials.py) that downloads the wallpapers from Apple's
servers and caches them to your local machine. It can also delete existing wallpapers and list all
available wallpapers.

To use the script, run `uv run scripts/aerials.py` or simply `./scripts/aerials.py` (requires
installing [`uv`](https://docs.astral.sh/uv/getting-started/installation/)).

You can even run the script directly from GitHub using `uv`:

```bash
curl -LsSf https://astral.sh/uv/install.sh | sh  # Install uv if not already installed
uv run https://raw.githubusercontent.com/martimlobao/dotfiles/refs/heads/main/scripts/aerials.py
```

![Aerial Live Wallpapers](static/aerials.png)

## Thanks and Inspiration

Several people and repositories have contributed to or been a source of inspiration for this
repository:

- [@mathiasbynens](https://mathiasbynens.be/)/[dotfiles](https://github.com/mathiasbynens/dotfiles),
  off of which this repository was initially based
- [@kevinsuttle](https://kevinsuttle.com/)/[macOS-Defaults](https://github.com/kevinSuttle/macOS-Defaults)
- [@ryanpavlick](https://github.com/rpavlick)/[add_to_dock](https://github.com/rpavlick/add_to_dock)
- [@mikeswanson](https://github.com/mikeswanson)/[WallGet](https://github.com/mikeswanson/WallGet)
- [@lejacobroy](https://github.com/lejacobroy)/[aerials-downloader](https://github.com/lejacobroy/aerials-downloader)
- [@br3ndonland](https://github.com/br3ndonland)/[dotfiles](https://github.com/br3ndonland/dotfiles)
- [@MichaelAquilina](https://github.com/MichaelAquilina)/[zsh-auto-notify](https://github.com/MichaelAquilina/zsh-auto-notify)
- [@Niraj-Kamdar](https://github.com/Niraj-Kamdar)/[macos-the-long-running-task-notifier](https://dev.to/kniraj/macos-the-long-running-task-notifier-35o1)
- [@ikuwow](https://github.com/ikuwow)/[dotfiles](https://github.com/ikuwow/dotfiles)
- [@kennethreitz](https://www.kennethreitz.org/)/[dotfiles](https://github.com/kennethreitz/dotfiles)
- [@br3ndonland](https://github.com/br3ndonland)/[dotfiles](https://github.com/br3ndonland/dotfiles)
- [@pablopunk](https://github.com/pablopunk)/[dotfiles](https://github.com/pablopunk/dotfiles)
- [@demophoon](https://github.com/demophoon)/[dotfiles](https://github.com/demophoon/dotfiles)
- [@lupin3000](https://github.com/lupin3000)/[macOS-defaults](https://lupin3000.github.io/macOS/defaults/)
