# shellcheck shell=bash
# SC2016: single-quoted scripts are handed to "$BASH_BIN" -c and to generated
# stubs, which expand them later, on purpose. shellcheck only recognises that
# when the interpreter is spelled literally as `bash -c`.
# shellcheck disable=SC2016
#
# Area "launcher": the generated launcher script: its sign-in guard and a clean environment.
# Sourced by test/run_tests.sh after test/lib.sh. Run it alone with:
#   bash test/run_tests.sh launcher

group "the generated launcher: sign-in guard and a clean environment"

# The launcher is run here with pgrep, osascript and open swapped for stubs,
# so nothing real is launched and no dialog is shown.
GUARD_STUB="$SANDBOX/stub-guard"
mkdir -p "$GUARD_STUB"
printf '#!/bin/sh\nexit "${STUB_PGREP:-0}"\n' > "$GUARD_STUB/pgrep"
printf '#!/bin/sh\nprintf "%%s\\n" "$@" > "%s/asked"\necho "${STUB_ANSWER:-open}"\n' "$SANDBOX" > "$GUARD_STUB/osascript"
printf '#!/bin/sh\n{ echo "ARGS $*"; env; } > "%s/opened"\nexit "${STUB_OPEN:-0}"\n' "$SANDBOX" > "$GUARD_STUB/open"
chmod +x "$GUARD_STUB/pgrep" "$GUARD_STUB/osascript" "$GUARD_STUB/open"
ai add "$ELECTRON_APP" --profile Guard
G_DATA="$DATA/fake-guard"
guard_copy() { # launcher
  sed -e "s|/usr/bin/pgrep|$GUARD_STUB/pgrep|; s|/usr/bin/osascript|$GUARD_STUB/osascript|; s|/usr/bin/open|$GUARD_STUB/open|" \
    "$1/Contents/MacOS/launcher" > "$SANDBOX/guard-launcher.sh"
}
guard_copy "$APPS/Fake Guard.app"
run_guard() { rm -f "$SANDBOX/opened" "$SANDBOX/asked"; env "$@" /bin/sh "$SANDBOX/guard-launcher.sh"; }

run_guard STUB_ANSWER=cancel
assert_no_file "Cancel in the first-open dialog opens nothing" "$SANDBOX/opened"
run_guard STUB_ANSWER=open
assert_file "Open Anyway opens the profile" "$SANDBOX/opened"
run_guard STUB_PGREP=1 STUB_ANSWER=cancel
assert_file "with no other copy running there is no dialog" "$SANDBOX/opened"
printf '{}' > "$G_DATA/Local State"
run_guard STUB_ANSWER=cancel
assert_file "a profile that was opened before has no dialog" "$SANDBOX/opened"
run_guard "AA_BYTES=$(printf 'caf\351')" LC_ALL=en_US.UTF-8 \
  NODE_OPTIONS=--require=/x VSCODE_PID=1 ELECTRON_RUN_AS_NODE=1 LANG=de_DE.UTF-8
OPENED=$(cat "$SANDBOX/opened")
assert_not_contains "NODE_OPTIONS never reaches the app, even beside a value that is not UTF-8" "$OPENED" "NODE_OPTIONS="
assert_not_contains "VSCODE_* from the caller never reaches the app" "$OPENED" "VSCODE_PID="
assert_not_contains "ELECTRON_* from the caller never reaches the app" "$OPENED" "ELECTRON_RUN_AS_NODE="
assert_contains "ordinary variables still do" "$OPENED" "LANG=de_DE.UTF-8"
assert_contains "and the profile directory is passed" "$OPENED" "--user-data-dir=$G_DATA"


group "the generated launcher: its app is gone"

# A launcher has no window: a click on it did nothing at all once its app had
# moved or was removed.
ai add "$ELECTRON_APP" --main
GONE_APP="$SB/away.app"
for l in "Fake Guard" "Fake Main"; do
  guard_copy "$APPS/$l.app"
  run_guard
  assert_no_file "$l: an app that opens brings no dialog" "$SANDBOX/asked"
  run_guard STUB_OPEN=1; RUN_RC=$?
  assert_rc "$l: an app that is there and does not open is a failure" 1 "$RUN_RC"
  assert_no_file "$l: without a dialog, as macOS shows its own" "$SANDBOX/asked"
  mv "$ELECTRON_APP" "$GONE_APP"
  run_guard STUB_OPEN=1; RUN_RC=$?
  ai open "$l"
  mv "$GONE_APP" "$ELECTRON_APP"
  assert_eq "$l: with the app gone, a dialog gets its name and the app's path" "-
$l
$ELECTRON_APP" "$(cat "$SANDBOX/asked" 2>&1)"
  assert_rc_nonzero "aidentity open $l fails too" "$RUN_RC" "$RUN_OUT"
  assert_contains "and says what to do" "$RUN_OUT" "put it in an Applications folder, then run: aidentity rebuild \"$l\""
  assert_not_contains "not that it opens" "$RUN_OUT" "Opening"
done
# A mistake in the AppleScript would show no dialog, and no error either.
sed -n "/<<'OSA'\$/,/^OSA\$/p" "$APPS/Fake Main.app/Contents/MacOS/launcher" | sed '1d;$d' > "$SANDBOX/gone.applescript"
assert_contains "the dialog's script is in the launcher" "$(cat "$SANDBOX/gone.applescript")" "display dialog"
RUN_OUT=$(/usr/bin/osacompile -o "$SANDBOX/gone.scpt" "$SANDBOX/gone.applescript" 2>&1); RUN_RC=$?
assert_rc "and it is valid AppleScript" 0 "$RUN_RC" "$RUN_OUT"
ai rm "Fake Main" -y
ai rm "Fake Guard" --purge -y


group "the generated launcher: names are never read as code"

# Everything a launcher carries comes from names on the disk. This app's name is
# full of shell signs, and running any of it would leave a file named "pwned".
ODD_NAME="Bob's \$(touch pwned) \"B\" \`touch pwned\` \\ ;"
make_electron_app "$SRC/$ODD_NAME.app"
ODD_CWD="$SANDBOX/odd-cwd"; mkdir -p "$ODD_CWD"
ai add "$SRC/$ODD_NAME.app" --profile Odd
assert_rc "an app with shell signs in its name gets a launcher" 0 "$RUN_RC" "$RUN_OUT"
guard_copy "$APPS/$ODD_NAME Odd.app"
from_dir "$ODD_CWD" run_guard
assert_eq "open gets the app's and the folder's exact paths" \
  "ARGS -na $SRC/$ODD_NAME.app --args --user-data-dir=$(plist_key "$APPS/$ODD_NAME Odd.app" AIdentityDataDir)" \
  "$(head -1 "$SANDBOX/opened" 2>&1)"
from_dir "$ODD_CWD" run_guard STUB_PGREP=0 STUB_ANSWER=cancel
assert_eq "the sign-in dialog gets the exact names" "-
$ODD_NAME Odd
$ODD_NAME" "$(cat "$SANDBOX/asked" 2>&1)"
mv "$SRC/$ODD_NAME.app" "$GONE_APP"
from_dir "$ODD_CWD" run_guard STUB_PGREP=1 STUB_OPEN=1
assert_eq "and so does the dialog for an app that is gone" "-
$ODD_NAME Odd
$SRC/$ODD_NAME.app" "$(cat "$SANDBOX/asked" 2>&1)"
rm -rf "$GONE_APP"
assert_eq "and none of the name was run" "" "$(ls -A "$ODD_CWD")"
ai rm "$ODD_NAME Odd" --purge -y
