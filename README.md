<div align="center">

<img src="assets/logo.svg" alt="" width="84" height="84">

# aidentity

### Every account. Open at once.

**Stop signing out to switch accounts.**<br>
aidentity opens the same Mac app once for each account, and each one stays signed in.

[Install](#install) · [How it works](#how-it-works) · [Which apps work](#which-apps-work) · [Questions](#questions) · [Full guide](docs/guide.md) · [Website](https://aidentity.pinishv.com)

<a href="https://aidentity.pinishv.com/assets/film.mp4"><img src="assets/film-poster.jpg" alt="Play the 32-second film, with sound: signing out and in again to switch accounts, then the same chat app open three times at once, one window for each account, each one signed in" width="840"></a>

<sub>A 32-second film, with sound. Click to play.</sub>

![macOS only](https://img.shields.io/badge/macOS-only-1d1d1f?style=flat-square&logo=apple&logoColor=white)
![Latest version](https://img.shields.io/github/v/tag/PiniShv/aidentity?label=version&sort=semver&style=flat-square&color=1d1d1f)
![No dependencies](https://img.shields.io/badge/dependencies-none-1d1d1f?style=flat-square)
![Apache-2.0 licence](https://img.shields.io/badge/license-Apache--2.0-1d1d1f?style=flat-square)

</div>

Built for AI desktop apps like Claude and ChatGPT. Also tested with Slack, VS Code, Cursor, Notion and other apps built on Chromium, the engine inside Google Chrome. [See the list](#which-apps-work).

## Install

Open Terminal (press **Cmd + Space**, type `Terminal`, press **Return**) and paste:

```bash
curl -fsSL https://github.com/PiniShv/aidentity/releases/latest/download/install.sh | bash
```

Or use Homebrew:

```bash
brew install pinishv/tap/aidentity
```

1. **Say yes to the walkthrough** at the end of the installer. After Homebrew, run `aidentity setup`.
2. **Pick your app** from the list and name the account, for example `Work`.
3. **Open the new icon**, for example `Claude Work`, and sign in once. The walkthrough offers to open its folder. Drag the icon to your Dock.

> [!IMPORTANT]
> If the app is already open, quit it first. Sign in to the new icon, then open the app again. Some apps sign in through your browser, and macOS hands the result to the window that started first. [Why](docs/guide.md#signing-in-to-a-new-profile)

The installer checks the download, never uses `sudo` and leaves your shell files alone. To read it first or build from source, see [Install and upgrade](docs/guide.md#install-and-upgrade). To upgrade later, run `aidentity update`, or `brew upgrade aidentity` if you used Homebrew. A copy older than 1.4 has no `update` command, so run the install line again.

Not sure what to type? [Build your recipe](https://aidentity.pinishv.com/recipes/): pick your apps and colours, and copy the commands.

## An icon for every account

Each account gets its own icon: the app's icon, with a letter and a colour you pick. Click it and that account opens.

```bash
aidentity add Claude --profile Work --color blue       # the icon "Claude Work"
aidentity add Claude --profile Personal --color green  # the icon "Claude Personal"
aidentity add Claude --main                            # an icon for your original account
```

<div align="center">

<img src="assets/demo.gif" alt="Terminal recording: aidentity adds a Work and a Personal profile for Claude, lists them, then renames one. The renamed account stays signed in." width="760">

</div>

## Three ways to manage your accounts

**In a window.** `aidentity ui --window` shows your profiles as cards, each with its own icon. Open, quit, edit or remove one with a click. A Claude card also shows [how much of its plan](docs/guide.md#claudes-plan-usage) the account has used. It opens no port and runs no server. Close it and it ends, after any action that is still running. `aidentity ui --icon` makes an icon for it, so that a click opens it without Terminal. It needs macOS 12.3 or later. [More](docs/guide.md#aidentity-ui---window)

<div align="center">

<img src="assets/window.png" alt="The aidentity window. Four profile cards: Claude Client, Claude Main, Claude Personal and Claude Work, each with its badged icon, its status and the buttons Open, Edit and Remove. The two that are running also have a Quit button. Below them, a removed profile, Claude Test, with a Restore button." width="760">

</div>

**In a menu.** `aidentity ui` shows every profile on one screen. Pick one with the arrow keys, then one key opens, quits, recolours, renames or removes it. [More](docs/guide.md#aidentity-ui)

**With commands.** Each job is one line:

```bash
aidentity ui                                       # a menu in your terminal
aidentity ui --window                              # the same, in a window
aidentity add Claude --profile Work --color blue   # one more account, no questions
aidentity list                                     # every profile, and which are running
aidentity rename "Claude Work" Client              # stays signed in
aidentity restore "Claude Client"                  # bring back a deleted icon
aidentity quit "Claude Work"                       # quit one account, the others keep running
aidentity export > profiles.json                   # save your launchers; "aidentity import" builds them again
aidentity doctor --fix                             # check and repair
aidentity help rm                                  # options for one command (also: rm --help)
```

Tab completion for bash, zsh and fish is built in. Homebrew installs it for you; for other installs it takes [one line](docs/guide.md#aidentity-completion).

Moving to another Mac? `aidentity export > profiles.json` saves how each launcher looks and starts, and `aidentity import profiles.json` builds them there. The file holds no account data, so each profile starts signed out. It does hold launch settings such as proxy values, so keep it private. `export` warns on standard error when it finds variable values, or a password in a switch. [More](docs/guide.md#aidentity-export)

[All commands](docs/guide.md#commands)

## How it works

1. **Chromium and Electron apps lock their data folder.** The lock stops the app from starting twice.
2. **aidentity builds a small launcher for each account.** It opens your app again with `--user-data-dir`, a start-up option that points the app at a different data folder.
3. **New folder, new lock, new sign-in.** Cookies live in that folder, so each launcher opens its own account.

```text
Claude Work.app    →  Claude.app  +  profiles/claude-work    (work account)
Claude Client.app  →  Claude.app  +  profiles/claude-client  (client account)
Claude Main.app    →  Claude.app  +  Claude's own folder     (your original account)
```

There is still one `Claude.app`. [The full picture](docs/guide.md#how-it-works)

> [!NOTE]
> **The main trade-off.** While profiles run, the Dock shows the app's own tile for each one, with the same name and icon. macOS reads both from inside the app, and aidentity never changes the app. [How to tell them apart](docs/guide.md#the-rough-edge-dock-tiles-show-the-original-app)

## Easy to try. Easy to undo.

- **Your app stays untouched.** It is never copied, changed or signed again, so it keeps its signature, its keychain access and its own updates.
- **One script you can read.** A few thousand lines, mostly bash; the window's page and the small program that draws it are in the same file. [Read it](bin/aidentity) before you run it. It needs nothing extra; the Xcode Command Line Tools are optional. It makes no network calls except when you run `aidentity update`, never uses `sudo` and runs nothing in the background.
- **A deleted icon comes back.** `aidentity restore` rebuilds it, still signed in. Something looks wrong? `aidentity doctor --fix`. `rm` keeps your data unless you add `--purge`, and even then it moves the data to the Trash, so you can move it back. The [uninstaller](docs/guide.md#uninstall) asks before it removes any profile, and it also moves the data to the Trash.
- **Your original account stays one click away.** While a profile runs, clicking `Claude.app` takes you to that profile. `aidentity add Claude --main` builds a Main launcher that opens your original account instead. [Why](docs/guide.md#opening-your-original-account-while-a-profile-runs)

Worth knowing: aidentity does not encrypt profile data. Each data folder holds a live sign-in, just like the app's own folder. [Is this safe?](docs/guide.md#is-this-safe)

## Which apps work

Apps built on **Chromium** (the engine inside Google Chrome) or **Electron** (a toolkit for desktop apps built on that engine). Run `aidentity apps` to see which of yours qualify.

| Status | Apps |
|---|---|
| **Verified**: two accounts signed in at once, checked by hand | Claude Desktop |
| **Tested**: starts as its own copy with its own data folder; two sign-ins not checked yet | ChatGPT, Slack, Visual Studio Code, Cursor, Kiro, Antigravity, Notion, Notion Calendar, Podman Desktop, Postman |
| **Browsers**: detected, but their built-in profiles usually do the job better | Chrome, Edge, Brave, Arc, Vivaldi, Comet |
| **Does not work** | ChatGPT Classic and other native Mac apps (Swift or AppKit), and the few Electron apps that ignore the separate folder. |

Native apps have no Chromium inside, so they have no `--user-data-dir` option to use. `aidentity add` checks this first and refuses. A few Electron apps ignore that option, and `add` cannot tell, so they are listed above. For VS Code, Cursor and Kiro, keep profile names short. On macOS 11 or earlier, `aidentity` cannot check the length for you, and `--own-extensions` is refused. Support for native apps is not planned for version 1. [Full list and notes](docs/guide.md#which-apps-work)

Tried another app? [Tell us how it went](https://github.com/PiniShv/aidentity/issues). That is how an app moves to Verified.

## Questions

**Something went wrong. Where do I start?**

Run `aidentity doctor`. It checks your setup and every profile. If it says problems can be fixed, run `aidentity doctor --fix`. Still stuck? [Open an issue](https://github.com/PiniShv/aidentity/issues) with the `doctor` output. It can show your Mac user name and profile names, so remove anything private first.

**Can I use more than two accounts?**

Yes. aidentity sets no limit, so run `add` once per account. Your Mac's memory is the real limit, because each open profile is the app running again.

**Why do the running Dock tiles all look the same?**

That is [the main trade-off](#how-it-works). The icons you click carry the profile name and a coloured badge, so you can pick the right one. To tell running windows apart, look at the account shown in each window, or use Mission Control.

**Does it break auto-update?**

No. Your app is untouched and updates itself as before. A launcher stores the path to the app, not a copy, so the next launch uses the new version. aidentity itself never checks for updates on its own. To upgrade it, run `aidentity update`, or `brew upgrade aidentity` if you used Homebrew. A copy older than 1.4 has no `update` command, so run the install line again.

**Is this against the terms of service?**

aidentity creates separate local data folders and passes a documented command-line option. It does not get around sign-in, share credentials or change the app. Terms differ by product and plan, and some limit how many sessions one paid user can run, so check yours. This is not legal advice.

**Does it work with Claude Code or other command-line tools?**

No. It works with desktop apps. Command-line tools keep their sign-in in other ways.

[All answers](docs/guide.md#frequently-asked)

---

<div align="center">

[Full guide](docs/guide.md) · [Security policy](SECURITY.md) · [Contributing](CONTRIBUTING.md) · [Changelog](CHANGELOG.md) · [Licence](LICENSE)

Built by [Pini Shvartsman](https://pinishv.com). Apache-2.0 licence.

<sub>Not affiliated with Anthropic, OpenAI or the makers of the other apps named here. The pictures and recordings use stand-in apps, so no real account is shown.</sub>

</div>
