# Security Policy

## Reporting a vulnerability

Email **contact@pinishv.com**. Put "aidentity" in the subject line. Or use
**Report a vulnerability** on the repository's
[Security tab](https://github.com/PiniShv/aidentity/security). It opens a
private report.

Do not open a public issue for anything that lets one user's code or data reach
another user's applications, profile data or credentials.

Include:

- what you did, in commands anyone can re-run
- what happened, and what you expected instead
- the output of `aidentity doctor`
- your macOS version and the aidentity version

Expect an acknowledgement within a few days. This is a one-person project with
no bug bounty and no formal SLA; I will tell you honestly when I can look at it.
Please give me a reasonable window to ship a fix before publishing. Credit in
the changelog if you want it.

## Trust model

Read this before deciding whether a finding is a bug.

- **aidentity runs as you, with your permissions.** It is a shell script. No
  daemon, no root, no `sudo`, no privileged helper, no launch agent. Anything it
  can do, you could do from a terminal.
- **It builds a local app bundle that Apple has not signed.** The launcher in
  `~/Applications` is ad-hoc signed at most (`codesign --sign -`). It is not
  notarised and never will be, because it is generated on your Mac. macOS treats
  it as a locally-built app.
- **It makes no network calls except when you run `aidentity update`.** No
  telemetry, no analytics, no automatic update check, no crash reporting.
  `aidentity update` (and `update --check`) is the only code in the script that
  connects anywhere. It uses `curl` over HTTPS only (TLS 1.2 or later, also on
  redirects). It does not read your `~/.curlrc`, so settings there cannot turn
  off certificate checks. It contacts:
  - `github.com`, to read the tag of the latest release;
  - `raw.githubusercontent.com`, to download that release's `bin/aidentity`
    and `SHA256SUMS` (not with `--check`).

  It sends nothing about your profiles or apps — only what any HTTPS download
  sends, such as your IP address and curl's user agent.

  Before it replaces anything, it checks that the tag is a plain version
  number (`v1.2.3`), that the script matches the published checksum (no
  checksum, no update), and that it says it is the version of the tag. It
  never downgrades and never runs `sudo`. A copy managed by Homebrew, or run
  from a git checkout, is left to `brew upgrade` or `git pull`. A failed
  check leaves the old file untouched.

  The installer (`install.sh`) checks its download with the same code. It
  refuses to install unless the script matches the checksum published at the
  same ref (no checksum, no install), and for a release tag the script must
  say it is that version. Its own downloads do not read `~/.curlrc`; the
  `curl` that you pipe into `bash` still does.

  The checksum is published in the same repository as the script. It catches
  a damaged, cut-off or swapped download, but not a compromise of the
  repository itself. The Homebrew formula pins a checksum reviewed at release
  time, so it is the stronger channel.
- **It never copies, patches or re-signs the app you already have.** The
  launcher points at the installed app in place. Your app keeps its Apple
  signature, its keychain access groups and its auto-update.
- **Profile data is not encrypted by aidentity.** Each profile directory under
  `~/Library/Application Support/aidentity/profiles/` holds session cookies and
  tokens for the account signed into it, exactly as the app's normal data
  directory does. It is protected by your account's file permissions and by
  FileVault if you have it on — nothing more. A second profile is a second live
  session on your disk. Treat it accordingly. A profile folder that `rm --purge`,
  `prune` or the uninstaller moved to the Trash keeps that session until the
  Trash is emptied.
- **It reads one note that Claude Desktop keeps.** To show how much of its plan
  an account has used, `list`, `ui` and `ui --window` read
  `plan-usage-history.json` in the folder of a Claude profile, or in Claude's
  own folder for a Main launcher. The file holds percentages, times and an
  organisation ID. Only the percentages and their times are shown, and nothing
  is sent anywhere. The account's cookies and sign-in are never read for this.
- **A launcher runs an app you already trust.** aidentity adds a
  `--user-data-dir` argument to an app that is already installed, plus any
  per-profile settings you chose from a short allowlist. It does not inject
  code into it. Before opening the app, the launcher removes variables such as
  `NODE_OPTIONS` from the environment it was started with. It shows a dialog in
  two cases: it may show one the first time a new profile opens while the app
  already runs, and it shows one when its app is not there any more.
- **Each profile folder holds a small restore record** (`.aidentity-profile.plist`)
  that `aidentity restore` reads. Its contents are checked as if typed on the
  command line.
- **`aidentity ui --window` opens no port and runs no server.** A small
  `osascript` program draws the window with the web view that is part of
  macOS. The page in it comes from the script itself. It loads nothing from
  outside, and its content policy lets nothing else run. For each click, the
  program runs `aidentity` itself: the words of the request go to it as
  separate arguments, never through a shell, and it checks each one. That
  runs the command you would type, and the window shows it; Edit can run two,
  `set` and then `rename`. It runs with no terminal prompts, so a question
  fails and nothing waits for an answer. An action on a profile names it by its launcher's
  name and by its data folder. It runs only while that launcher still opens
  that folder, so a profile that was renamed or made again elsewhere is
  refused, not guessed at. Names and command output are shown as text, never
  as markup. aidentity writes no file for the window, and the window ends
  when you close it, after any action that is still running. The icon that
  `aidentity ui --icon` makes runs the same program, from the `aidentity` file
  it was made with.

## In scope

- **The installer and the CLI** (`bin/aidentity`, `install.sh`, the Homebrew
  formula): command injection through a profile name, app name or path;
  anything that gets arbitrary code into the generated launcher script;
  unsafe handling of `AIDENTITY_APPS_DIR` or `AIDENTITY_DATA_ROOT`; a TOCTOU
  window in bundle creation.
- **The generated launcher**: anything that makes it execute a binary other
  than the app recorded in its `Info.plist`, or point at a data directory other
  than the one recorded; an escaping failure in the embedded paths or settings;
  a switch or variable outside the allowlist reaching the app.
- **The restore record**: anything in it that `restore` acts on without the
  checks a command-line value gets.
- **`aidentity update`**: anything that makes it install a file other than the
  release's published script, replace a file other than the copy you ran,
  downgrade, connect over plain HTTP, or leave a broken file in place.
- **The removal logic** (`rm`, `--purge`, `prune`, the uninstaller, and the
  overwrite path in `add` and `ui --icon`): anything that removes or overwrites
  a bundle without its marker key (`AIdentityProfile` for a launcher,
  `AIdentityWindow` for the window's icon), or moves or deletes a path
  outside `$AIDENTITY_DATA_ROOT`. Profile data goes to the Trash; anything
  that moves something else there, or loses data on the way, is in scope.
  Symlink and path-traversal tricks in a profile name are exactly the kind of
  thing I want to hear about.
- **`aidentity quit`**: anything that makes it quit or signal a process other
  than the chosen profile's own app.
- **`aidentity import`**: the file is untrusted input. Anything in it that
  reaches a path, a shell, the generated launcher or the terminal without the
  checks a command-line value gets, or that changes a launcher that already
  exists.
- **Profile-name validation**: any input accepted by `validate_profile_name`
  that then misbehaves as a directory name, a bundle name, a slug, or a string
  embedded in the launcher.
- **`aidentity ui --window`**: anything that makes it run a command other
  than the one it shows, act on a profile other than the one on the card,
  show text from a profile, an app or a command as markup or as script, or
  load anything from outside.

## Out of scope

- Vulnerabilities in the apps aidentity launches (Claude, ChatGPT, Slack,
  Chrome, and so on). Report those to their vendors.
- "The launcher is not notarised by Apple." That is the design, stated above.
- "Profile data can be read by someone with my unlocked Mac and my user
  account." So can the app's own data directory, your keychain-backed sessions
  and your browser cookies. aidentity does not change that boundary.
- Anything that requires root, or an attacker who already has code execution as
  your user.
- Someone hand-editing a launcher's `Info.plist` to point at their own paths.
  If a person can write to `~/Applications`, they are already you.

## Verifying a release

Each release on the [releases page](https://github.com/PiniShv/aidentity/releases)
has four files: `aidentity`, `install.sh`, `uninstall.sh` and `SHA256SUMS`. Each
has signed build provenance. It is made by the release workflow
(`.github/workflows/release.yml`) when a release tag is pushed. Releases made
before that workflow have none.

GitHub also adds two archives to every release page, "Source code (zip)" and
"Source code (tar.gz)". These are not signed and have no provenance. The
Homebrew formula installs from the tar.gz.

To check a file you downloaded, use the GitHub CLI. Install it with
`brew install gh` and sign in once with `gh auth login`, because the check
reads the provenance from GitHub:

```sh
gh attestation verify aidentity --repo PiniShv/aidentity
```

To also name the workflow and the tag, add them. Put the tag of the release
you downloaded in place of `vX.Y.Z`:

```sh
gh attestation verify aidentity --repo PiniShv/aidentity \
  --signer-workflow PiniShv/aidentity/.github/workflows/release.yml \
  --source-ref refs/tags/vX.Y.Z
```

What a pass proves:

- The file is byte for byte the one that a GitHub Actions run in this
  repository signed. With the second command, that run was `release.yml`,
  started by that tag.
- The signature comes from GitHub's identity for that run, not from a key
  stored in the repository, and the record is public.

What it does not prove:

- That the code is safe or has been reviewed. It says where a file came from,
  not what is in it. Whoever can push a release tag to this repository can make
  a signed release, so read the source if you need more than that.
- Anything about a file you did not check. This includes the "Source code"
  archives, which are not signed. The installer and the Homebrew formula do not
  run this check. The installer compares `bin/aidentity` with
  `SHA256SUMS` from the same tag, which catches a damaged download but not a
  bad release, because both files come from the same place. To verify, download
  `aidentity` from the release page and run the command above.
- Anything about releases made before provenance was added.

## Supported versions

The latest tagged release. There are no backported fixes to older versions —
upgrade with `brew upgrade aidentity`, `aidentity update`, or re-run the
installer.
