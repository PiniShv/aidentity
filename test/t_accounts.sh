# shellcheck shell=bash
# SC2153: RUN_OUT and RUN_RC are set in lib.sh, which shellcheck does not read
# together with this file; it takes them for a misspelling of REN_OUT and REN_RC.
# shellcheck disable=SC2153
#
# Area "accounts": the name prompt, the setup walkthrough, --main, open --all, a failed
# build, status and permissions, option values.
# Sourced by test/run_tests.sh after test/lib.sh. Run it alone with:
#   bash test/run_tests.sh accounts

group "add asks for the account name"

ai add "$ELECTRON_APP"
assert_contains "with no terminal, add says how to give the name" "$RUN_OUT" "--profile"
ai_tty 'Typed\n' add "$ELECTRON_APP"
assert_rc "on a terminal, add asks for a missing name" 0 "$RUN_RC" "$RUN_OUT"
assert_dir "the typed name is used" "$APPS/Fake Typed.app"
ai_tty 'bad/name\nRetyped\n' add "$ELECTRON_APP"
assert_contains "a refused name says why" "$RUN_OUT" "may only contain"
assert_dir "a refused name is asked for again" "$APPS/Fake Retyped.app"
assert_contains "add asks about the original account too" "$RUN_OUT" "Add a 'Fake Main' launcher"
assert_no_dir "no answer builds nothing for it" "$APPS/Fake Main.app"
ai_tty 'Third\ny\n' add "$ELECTRON_APP"
assert_eq "a yes builds its launcher" "true" "$(plist_key "$APPS/Fake Main.app" AIdentityMain)"
ai_tty 'Fourth\n' add "$ELECTRON_APP"
assert_dir "the next add makes its profile" "$APPS/Fake Fourth.app"
assert_not_contains "and does not ask again" "$RUN_OUT" "Fake Main"
ai rm "Fake Main" -y
ai add "$ELECTRON_APP" --profile Fifth
assert_contains "without questions, add prints the command for the original account" "$RUN_OUT" 'aidentity add "Fake" --main'
make_electron_app "$SB/far/Afar.app"
ai add "$SB/far/Afar.app" --profile Sixth
assert_contains "with the app's path, when its name alone does not find it" "$RUN_OUT" "aidentity add \"$SB/far/Afar.app\" --main"
ai rm "Afar Sixth" --purge -y; rm -rf "$SB/far"
for p in Typed Retyped Third Fourth Fifth; do ai rm "Fake $p" --purge -y; done


group "a name that was meant, and a folder that was here"

ai add "$ELECTRON_APP" --profile Hint
for c in open quit rm rebuild; do
  ai "$c" hint
  assert_rc_nonzero "$c does not take the profile's own name" "$RUN_RC" "$RUN_OUT"
  assert_contains "$c names the launcher that was meant" "$RUN_OUT" 'Did you mean "Fake Hint"?'
done
assert_dir "and nothing was done to it" "$APPS/Fake Hint.app"
ai open Nothing
assert_not_contains "a name that nothing has gets no suggestion" "$RUN_OUT" "Did you mean"
ai rebuild Fake Hint
assert_contains "a name without its quotes is explained" "$RUN_OUT" "quote a name that has spaces"
printf 'session\n' > "$DATA/fake-hint/Cookies"
ai rm "Fake Hint" -y
ai add "$ELECTRON_APP" --profile Hint
assert_contains "add says that a folder from before has an account in it" "$RUN_OUT" "Its folder was here already"
assert_not_contains "and does not tell you to sign in" "$RUN_OUT" "Sign in with the other account"
# The first sign-in can have failed because the app was open.
OPEN_STUB="$SANDBOX/stub-open-app"
mkdir -p "$OPEN_STUB"
printf '#!/bin/sh\n/bin/ps "$@"\ncase "$*" in *"-o command="*) echo "%s/Contents/MacOS/stub" ;; esac\n' \
  "$ELECTRON_APP" > "$OPEN_STUB/ps"
chmod +x "$OPEN_STUB/ps"
PATH="$OPEN_STUB:$PATH" ai add "$ELECTRON_APP" --profile Hint
assert_contains "while the app is open, it says to quit it before you sign in" "$RUN_OUT" "quit it before you sign in"
ai rm "Fake Hint" --purge -y


group "setup survives a typo, and offers a main launcher"

libcall list_compatible_apps
FAKE_IDX=$(printf '%s\n' "$RUN_OUT" | grep -n -x -F "$ELECTRON_APP" | cut -d: -f1)
assert_nonempty "the fake Electron app is in the walkthrough menu" "$FAKE_IDX"
ai_tty "${FAKE_IDX}\ny\n" add --profile Picked
assert_dir "add asks which app when only the name is given" "$APPS/Fake Picked.app"
assert_dir "and then offers the original account as well" "$APPS/Fake Main.app"
ai rm "Fake Picked" --purge -y; ai rm "Fake Main" -y

ai_tty "y\nabc\n0\n${FAKE_IDX}\nWizard\nn\nn\nn\nn\n" setup
assert_rc "setup finishes after typos at the menu" 0 "$RUN_RC" "$RUN_OUT"
assert_contains "a typo is answered with a hint" "$RUN_OUT" "Please enter a number"
assert_dir "the account after the typos is created" "$APPS/Fake Wizard.app"
assert_contains "setup reports one profile" "$RUN_OUT" "1 profile(s) created"
assert_no_dir "declining the main launcher builds none" "$APPS/Fake Main.app"
assert_contains "at the end it offers an icon for the window" "$RUN_OUT" "Add an 'aidentity' icon"
assert_no_dir "declining it builds none" "$APPS/aidentity.app"
assert_contains "and says how to get it later" "$RUN_OUT" "aidentity ui --icon"

ai_tty "y\n${FAKE_IDX}\nWizard Two\ny\nn\ny\nn\n" setup
assert_eq "accepting the offer builds the window's icon" "$AIDENTITY" "$(plist_key "$APPS/aidentity.app" AIdentityWindow)"
assert_dir "accepting the offer builds a main launcher" "$APPS/Fake Main.app"
assert_eq "it is marked as a main launcher" "true" "$(plist_key "$APPS/Fake Main.app" AIdentityMain)"
assert_not_contains "setup never opened a real Finder window" "$RUN_OUT" "Opening"
ai_tty "y\n${FAKE_IDX}\nWizard Three\nn\nn\n" setup
assert_dir "a later walkthrough still makes its profile" "$APPS/Fake Wizard Three.app"
assert_not_contains "and does not offer an icon that is there" "$RUN_OUT" "Add an 'aidentity' icon"
rm -rf "$APPS/aidentity.app"
for p in "Fake Wizard" "Fake Wizard Two" "Fake Wizard Three"; do ai rm "$p" --purge -y; done
ai rm "Fake Main" -y


group "--main opens the original account"

ai add "$ELECTRON_APP" --main
assert_rc "add --main succeeds" 0 "$RUN_RC" "$RUN_OUT"
MAIN_APP="$APPS/Fake Main.app"
assert_dir "it is named <App> Main" "$MAIN_APP"
assert_eq "it is marked as a main launcher" "true" "$(plist_key "$MAIN_APP" AIdentityMain)"
assert_eq "it records no data directory" "" "$(plist_key "$MAIN_APP" AIdentityDataDir)"
MAIN_SRC=$(cat "$MAIN_APP/Contents/MacOS/launcher")
assert_not_contains "it passes no --user-data-dir" "$MAIN_SRC" "user-data-dir"
assert_contains "it still starts a new instance (-na) of the real app" "$MAIN_SRC" "-na '$ELECTRON_APP'"
assert_no_dir "no profile directory is created for it" "$DATA/fake-main"

ai add "$ELECTRON_APP" --main --profile Second
assert_rc_nonzero "a second main launcher for the same app is refused" "$RUN_RC" "$RUN_OUT"
ai add "$ELECTRON_APP" --profile Main
assert_rc_nonzero "a profile cannot take over the main launcher's name" "$RUN_RC" "$RUN_OUT"
assert_eq "the main launcher is unchanged" "true" "$(plist_key "$MAIN_APP" AIdentityMain)"

ai add "$ELECTRON_APP" --profile Regular
ai add "$ELECTRON_APP" --main --profile Regular
assert_rc_nonzero "a separate profile is never turned into a main launcher" "$RUN_RC" "$RUN_OUT"
assert_eq "the profile keeps its own data directory" \
  "$DATA/fake-regular" "$(plist_key "$APPS/Fake Regular.app" AIdentityDataDir)"
ai rm "Fake Regular" --purge -y

ai list
assert_contains "list says it opens the original account" "$RUN_OUT" "your original account"

ai rename "Fake Main" Original
assert_rc "a main launcher can be renamed" 0 "$RUN_RC" "$RUN_OUT"
assert_eq "it is still a main launcher" "true" "$(plist_key "$APPS/Fake Original.app" AIdentityMain)"
assert_no_dir "renaming creates no profile directory" "$DATA/fake-original"
ai set "Fake Original" --color red
assert_rc "set works on a main launcher" 0 "$RUN_RC" "$RUN_OUT"
ai rebuild "Fake Original"
assert_rc "rebuild works on a main launcher" 0 "$RUN_RC" "$RUN_OUT"
assert_not_contains "rebuild keeps it on the original account" \
  "$(cat "$APPS/Fake Original.app/Contents/MacOS/launcher")" "user-data-dir"
# Without -y the question is the main launcher's: no data is moved.
ai_in "no" rm "Fake Original" --purge
assert_contains "rm --purge on a main launcher says --purge does nothing" "$RUN_OUT" "--purge does nothing here"
assert_contains "and asks only about the launcher" "$RUN_OUT" "Your original account is not affected."
assert_not_contains "never about moving data to the Trash" "$RUN_OUT" "move its data to the Trash"
assert_dir "answering no keeps the launcher" "$APPS/Fake Original.app"
ai rm "Fake Original" --purge -y
assert_rc "rm --purge on a main launcher removes only the launcher" 0 "$RUN_RC" "$RUN_OUT"
assert_contains "and says --purge did nothing" "$RUN_OUT" "does nothing"
assert_no_dir "the main launcher is gone" "$APPS/Fake Original.app"


group "open --all"

ai open --all
assert_rc "with no launcher there is nothing to open" 0 "$RUN_RC" "$RUN_OUT"
assert_contains "and it says so" "$RUN_OUT" "No profiles to open."

# The stub open prints what it is given.
open_stubbed() { PATH="$STUB_BIN:$PATH" ai open "$@"; }
opened() { printf '%s\n' "$RUN_OUT" | sed -n "s|^stub open: $APPS/||p"; }
ai add "$ELECTRON_APP" --main
ai add "$ELECTRON_APP" --profile Work
ai add "$FORK_APP" --profile Home
printf 'session\n' > "$DATA/fake-work/Cookies"
printf 'session\n' > "$DATA/forky-home/Cookies"
make_decoy_app "$APPS/Decoy.app"
ai ui --icon; assert_dir "the window's icon is there too, and is no profile" "$APPS/aidentity.app"
for o in --all -a; do
  open_stubbed "$o"
  assert_rc "open $o exits 0 when everything opened" 0 "$RUN_RC" "$RUN_OUT"
  assert_eq "it opens each launcher once, the original account's too, and no other app" \
    "Fake Main.app
Fake Work.app
Forky Home.app" "$(opened)"
done
rm -rf "$APPS/Decoy.app" "$APPS/aidentity.app"

# A first sign-in can land in another copy of the app, so a new profile waits.
ai add "$ELECTRON_APP" --profile New
open_stubbed --all
assert_rc "a profile that was not opened yet makes it exit 1" 1 "$RUN_RC" "$RUN_OUT"
assert_eq "it is left out, and the others still open" "Fake Main.app
Fake Work.app
Forky Home.app" "$(opened)"
assert_contains "it is named" "$RUN_OUT" "'Fake New' was left out: it was not opened yet"
assert_contains "with what to do" "$RUN_OUT" 'then run: aidentity open "Fake New"'
make_pgrep_stubs
PATH="$FAIL_PGREP:$PATH" open_stubbed --all
assert_not_contains "it is left out too when nothing can tell what is running" "$(opened)" "Fake New.app"

# Main, New and Work use this app, and come before Forky Home in the list.
mv "$ELECTRON_APP" "$SB/away.app"
open_stubbed --all
mv "$SB/away.app" "$ELECTRON_APP"
assert_rc "an app that is gone makes it exit 1" 1 "$RUN_RC" "$RUN_OUT"
assert_eq "its profiles are left out, and the others still open" "Forky Home.app" "$(opened)"
for l in "Fake Main" "Fake New" "Fake Work"; do
  assert_contains "$l is named, and why" "$RUN_OUT" "'$l' cannot open: its app is not here any more"
done

open_stubbed "Fake Work" --all
assert_rc_nonzero "open refuses a name together with --all" "$RUN_RC" "$RUN_OUT"
assert_eq "and opens nothing" "" "$(opened)"
open_stubbed "Fake Work" "Fake New"
assert_contains "and a second name" "$RUN_OUT" "Unexpected argument: Fake New"
open_stubbed --al
assert_rc_nonzero "open refuses an option it does not have" "$RUN_RC" "$RUN_OUT"
assert_contains "and names it" "$RUN_OUT" "Unknown option for open: --al"

# Names and paths come from the disk here, so they are not printed as they are.
ESC=$'\033'
for p in Work New; do mv "$APPS/Fake $p.app" "$APPS/Fake ${ESC}[31m$p.app"; done
/usr/libexec/PlistBuddy -c "Set :AIdentityTargetApp /gone/${ESC}[31m.app" "$APPS/Forky Home.app/Contents/Info.plist"
open_stubbed --all
assert_contains "a control character in a name is shown as ?" "$RUN_OUT" "Opening Fake ?[31mWork"
assert_contains "also in the name of a profile that is left out" "$RUN_OUT" "'Fake ?[31mNew' was left out"
assert_contains "and so is one in an app's path" "$RUN_OUT" "not here any more: /gone/?[31m.app"
ai rm "Fake Main" -y
for p in "Fake ${ESC}[31mWork" "Fake ${ESC}[31mNew" "Forky Home"; do ai rm "$p" --purge -y; done


group "a failed build never loses a launcher"

ai add "$ELECTRON_APP" --profile Safe
printf 'session\n' > "$DATA/fake-safe/Cookies"
SAFE_COLOR=$(plist_key "$APPS/Fake Safe.app" AIdentityColor)
chmod 500 "$APPS"
ai set "Fake Safe" --color red
SET_RC=$RUN_RC; SET_OUT=$RUN_OUT
ai rename "Fake Safe" Moved
REN_RC=$RUN_RC; REN_OUT=$RUN_OUT
chmod 755 "$APPS"
assert_rc_nonzero "set fails when the launcher cannot be rebuilt" "$SET_RC" "$SET_OUT"
assert_rc_nonzero "rename fails when the launcher cannot be rebuilt" "$REN_RC" "$REN_OUT"
assert_dir "the launcher survives both failures" "$APPS/Fake Safe.app"
assert_eq "its colour is unchanged" "$SAFE_COLOR" "$(plist_key "$APPS/Fake Safe.app" AIdentityColor)"
assert_contains "rename says nothing changed" "$REN_OUT" "Nothing was changed"
assert_not_contains "and no word of an interrupt" "$REN_OUT" "Interrupted"
assert_file "the session was moved back by rename's roll-back" "$DATA/fake-safe/Cookies"
assert_no_dir "no half-renamed data directory is left" "$DATA/fake-moved"
assert_eq "no staging directory is left behind" "0" \
  "$(find "$APPS" -maxdepth 1 -name '.aidentity-build.*' | wc -l | tr -d ' ')"
# The old launcher is opened during the build, which makes its folder again. This
# plutil does that, and then the build fails.
AGAIN_STUB="$SANDBOX/stub-again"; mkdir -p "$AGAIN_STUB"
printf '%s\n' '#!/bin/sh' "mkdir -p '$DATA/fake-safe'; exit 1" > "$AGAIN_STUB/plutil"
chmod +x "$AGAIN_STUB/plutil"
PATH="$AGAIN_STUB:$PATH" ai rename "Fake Safe" Moved
assert_contains "with the old folder there again, rename says where the data is" "$RUN_OUT" \
  "The signed-in data is at: $DATA/fake-moved"
assert_file "it is there, not inside the old folder" "$DATA/fake-moved/Cookies"
rm -rf "$DATA/fake-moved"
ai rm "Fake Safe" --purge -y


# A copy made in Finder opens the same folder. A rename moves that folder, and
# the copy would then open signed out.
ai add "$ELECTRON_APP" --profile Pair
printf 'session\n' > "$DATA/fake-pair/Cookies"
cp -R "$APPS/Fake Pair.app" "$APPS/Pair Copy.app"
ai rename "Fake Pair" Moved
assert_rc_nonzero "rename refuses while a copy of the launcher uses the folder" "$RUN_RC" "$RUN_OUT"
assert_contains "and names the copy" "$RUN_OUT" "Pair Copy"
assert_dir "the launcher keeps its name" "$APPS/Fake Pair.app"
assert_file "and the session stays where both look for it" "$DATA/fake-pair/Cookies"
rm -rf "$APPS/Pair Copy.app"
ai rename "Fake Pair" Moved
assert_rc "without the copy it renames" 0 "$RUN_RC" "$RUN_OUT"
assert_file "and takes the session along" "$DATA/fake-moved/Cookies"
ai rm "Fake Moved" --purge -y


group "status, permissions and option values"

ai add "$ELECTRON_APP" --profile Used
mkdir -p "$DATA/fake-used/Local Storage"
printf 'x\n' > "$DATA/fake-used/Cookies"
ai list
USED_STATUS=$(printf '%s\n' "$RUN_OUT" | awk '/^Fake Used$/ { f = 1; next } f && /status/ { print; exit }')
assert_contains "an Electron-shaped profile (no Default/) reads as opened before, and closed" "$USED_STATUS" "not running"
assert_eq "profile directories are owner-only" "700" "$(stat -f '%Lp' "$DATA/fake-used")"
ai rm "Fake Used" --purge -y

ai add "$ELECTRON_APP" --profile --seed
assert_rc_nonzero "an option cannot be swallowed as a profile name" "$RUN_RC" "$RUN_OUT"
assert_contains "and says what is missing" "$RUN_OUT" "needs a value"
assert_no_dir "no launcher named after the option" "$APPS/Fake --seed.app"

ai add "$ELECTRON_APP" --profile Accent --badge "é"
assert_rc "a non-ASCII badge works under LC_ALL=C" 0 "$RUN_RC" "$RUN_OUT"
assert_eq "the whole character is recorded" "é" "$(plist_key "$APPS/Fake Accent.app" AIdentityBadge)"
ai rm "Fake Accent" --purge -y

ai add "$ELECTRON_APP" --profile One
ai add "$ELECTRON_APP" --profile Two
ai rm "Fake One" "Fake Two" -y
assert_rc_nonzero "rm refuses two names instead of removing only the last" "$RUN_RC" "$RUN_OUT"
assert_dir "the first is untouched" "$APPS/Fake One.app"
assert_dir "the second is untouched" "$APPS/Fake Two.app"
ai rm "Fake One" --purge -y
ai rm "Fake Two" --purge -y

# Not knowing is not "no launcher": a folder in the launcher directory that
# cannot be read could hold one that already uses the new profile's folder.
# add makes no profile then, rather than one that might share.
mkdir -p "$APPS/Private"
chmod 000 "$APPS/Private"
ai add "$ELECTRON_APP" --profile Unseen
chmod 755 "$APPS/Private"
rmdir "$APPS/Private"
assert_rc_nonzero "add refuses when it cannot look through every launcher" "$RUN_RC" "$RUN_OUT"
assert_contains "it says why" "$RUN_OUT" "Could not look through every launcher"
assert_no_dir "no launcher is built" "$APPS/Fake Unseen.app"
assert_no_dir "and no profile folder is made" "$DATA/fake-unseen"
