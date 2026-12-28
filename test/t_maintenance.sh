# shellcheck shell=bash
# SC2016: single-quoted scripts are handed to "$BASH_BIN" -c and to generated
# stubs, which expand them later, on purpose. shellcheck only recognises that
# when the interpreter is spelled literally as `bash -c`.
# shellcheck disable=SC2016
#
# Area "maintenance": rm hints, locked launchers and prune; rename and rebuild edge cases;
# launcher discovery; interrupts, aliases and symlinks.
# Sourced by test/run_tests.sh after test/lib.sh. Run it alone with:
#   bash test/run_tests.sh maintenance

group "rm hints, locked launchers and prune"

ai add "$ELECTRON_APP" --profile Hint
printf 'session\n' > "$DATA/fake-hint/Cookies"
ai rm "Fake Hint" -y
assert_contains "rm prints the restore line that reattaches the data" "$RUN_OUT" 'aidentity restore "Fake Hint"'
assert_contains "rm points at prune for moving the data to the Trash" "$RUN_OUT" "To move the data to the Trash: aidentity prune"
assert_not_contains "rm no longer suggests a command that cannot work" "$RUN_OUT" 'rm "Fake Hint" --purge'
ai restore "Fake Hint"
assert_rc "following the hint brings the launcher back" 0 "$RUN_RC" "$RUN_OUT"
assert_file "and the session with it" "$DATA/fake-hint/Cookies"

chflags uchg "$APPS/Fake Hint.app"
ai rm "Fake Hint" --purge -y
LOCK_RC=$RUN_RC; LOCK_OUT=$RUN_OUT
chflags nouchg "$APPS/Fake Hint.app"
assert_rc_nonzero "rm fails on a locked launcher" "$LOCK_RC" "$LOCK_OUT"
assert_not_contains "and does not claim it removed it" "$LOCK_OUT" "Removed launcher"
assert_file "and does not delete the data" "$DATA/fake-hint/Cookies"

# A launcher filed into a folder still claims its data.
mkdir -p "$APPS/Accounts"
mv "$APPS/Fake Hint.app" "$APPS/Accounts/"
ai prune -y
assert_file "prune keeps the data of a launcher moved into a folder" "$DATA/fake-hint/Cookies"
mv "$APPS/Accounts/Fake Hint.app" "$APPS/"
rmdir "$APPS/Accounts"

# A launcher in a Trash folder is on its way out, as one deleted in Finder is:
# it claims nothing, so prune moves its data.
ai add "$ELECTRON_APP" --profile Binned
printf 'session\n' > "$DATA/fake-binned/Cookies"
mkdir -p "$APPS/.Trash"
mv "$APPS/Fake Binned.app" "$APPS/.Trash/"
trash_reset
ai prune -y
assert_rc "prune with a launcher in a Trash folder exits 0" 0 "$RUN_RC" "$RUN_OUT"
assert_file "that launcher's data goes to the Trash" "$SB_TRASH/fake-binned/Cookies"
assert_no_dir "and is gone from the data root" "$DATA/fake-binned"
rm -rf "$APPS/.Trash"
trash_reset

# The same root spelled through a symlink is the same directory.
ln -s "$DATA" "$SB/data-link"
AIDENTITY_DATA_ROOT="$SB/data-link" ai add "$ELECTRON_APP" --profile Linked
assert_eq "the launcher records the symlinked spelling" \
  "$SB/data-link/fake-linked" "$(plist_key "$APPS/Fake Linked.app" AIdentityDataDir)"
printf 'session\n' > "$DATA/fake-linked/Cookies"
ai prune -y
assert_file "prune matches directories, not spellings" "$DATA/fake-linked/Cookies"
AIDENTITY_DATA_ROOT="$SB/data-link" ai rm "Fake Linked" --purge -y
rm -f "$SB/data-link"
ai rm "Fake Hint" --purge -y

# prune moves what it finds to the Trash, and says so.
trash_reset
make_orphan "$DATA/fake-orphan-a" "$DATA/fake-orphan-b"
printf 'session\n' > "$DATA/fake-orphan-a/Cookies"
ai_in "no" prune
assert_contains "prune asks to move them to the Trash" "$RUN_OUT" "Move 2 orphaned profile(s) to the Trash?"
assert_contains "a cancelled prune says nothing was moved" "$RUN_OUT" "Cancelled. Nothing was moved."
assert_file "and moves nothing" "$DATA/fake-orphan-a/Cookies"
mkdir -p "$SB_TRASH/fake-orphan-a"
ai prune -y
assert_rc "prune -y moves them" 0 "$RUN_RC" "$RUN_OUT"
assert_file "one to 'name 2', as its name is taken in the Trash" "$SB_TRASH/fake-orphan-a 2/Cookies"
assert_dir "the other under its own name" "$SB_TRASH/fake-orphan-b"
assert_no_dir "both are gone from the data root" "$DATA/fake-orphan-a"
assert_contains "it counts them" "$RUN_OUT" "Moved 2 orphaned profile(s) to the Trash."
assert_contains "and says where each went" "$RUN_OUT" "fake-orphan-a is now at: $SB_TRASH/fake-orphan-a 2"
assert_contains "and how to undo it" "$RUN_OUT" "To undo, move a folder back into $DATA"
assert_contains "neither has a restore record that works, so the hint is add" "$RUN_OUT" "aidentity add <app> --profile <name>"
assert_not_contains "and not restore" "$RUN_OUT" "run: aidentity restore"
assert_not_contains "and never that it removed or deleted them" "$RUN_OUT" "Removed"

# One that restore can bring back and one that it cannot: the hint names
# restore for the first and add for the second.
ai add "$ELECTRON_APP" --profile Kept
ai rm "Fake Kept" -y
make_orphan "$DATA/fake-orphan-d"
ai prune -y
assert_rc "a prune with both kinds exits 0" 0 "$RUN_RC" "$RUN_OUT"
assert_contains "restore, for the one marked so" "$RUN_OUT" 'Then, for one marked "can be restored" above, run: aidentity restore'
assert_contains "and add, for the other" "$RUN_OUT" "For one without that mark, add the profile again"
mv "$SB_TRASH/fake-kept" "$DATA/fake-kept"
ai restore "Fake Kept"
assert_rc "following the restore hint brings it back" 0 "$RUN_RC" "$RUN_OUT"
ai rm "Fake Kept" --purge -y
trash_reset

make_orphan "$DATA/fake-orphan-c"
mkdir -p "$SB_TRASH"
chmod 500 "$SB_TRASH"
ai prune -y
chmod 700 "$SB_TRASH"
assert_rc_nonzero "a prune whose move failed exits non-zero" "$RUN_RC" "$RUN_OUT"
assert_dir "a Trash prune cannot write to leaves the folder in place" "$DATA/fake-orphan-c"
assert_contains "it says why" "$RUN_OUT" "Could not move $DATA/fake-orphan-c to the Trash"
assert_contains "and ends with a warning that counts nothing as moved" "$RUN_OUT" \
  "! Moved 0 orphaned profile(s) to the Trash. 1 could not be moved and stayed in $DATA."
assert_not_contains "never with a tick" "$RUN_OUT" "✓ Moved"
assert_not_contains "and gives no undo hint for nothing" "$RUN_OUT" "To undo"
rm -rf "$DATA/fake-orphan-c"
trash_reset


group "prune and rm --purge check again before each move"

# Answer the question only once it is on screen, after running a command:
# what a user can do in another window while the question waits.
# SC2094: the loop reads the output file while the command writes it, on
# purpose: that is how it sees the question.
# shellcheck disable=SC2094
answer_late() { # command to run first, answer, then aidentity's arguments
  local act="$1" answer="$2" out="$SANDBOX/late.out" n=0
  shift 2
  : > "$out"
  { while ! grep -q 'Type yes to confirm' "$out" && [ "$n" -lt 100 ]; do sleep 0.1; n=$((n + 1)); done
    eval "$act"; printf '%s\n' "$answer"; } \
    | detached "$BASH_BIN" "$AIDENTITY" "$@" > "$out" 2>&1
  RUN_RC=${PIPESTATUS[1]}
  RUN_OUT=$(cat "$out")
  return 0
}

# Something else took the launcher's place while rm waited for its answer.
ai add "$ELECTRON_APP" --profile Swapped
answer_late 'mv "$APPS/Fake Swapped.app" "$SB/was.app"; make_decoy_app "$APPS/Fake Swapped.app"' yes rm "Fake Swapped"
assert_rc_nonzero "rm refuses an app that is not a launcher any more" "$RUN_RC" "$RUN_OUT"
assert_file "and leaves it there" "$APPS/Fake Swapped.app/Contents/Resources/important.txt"
rm -rf "$APPS/Fake Swapped.app"; mv "$SB/was.app" "$APPS/Fake Swapped.app"
ai rm "Fake Swapped" --purge -y
trash_reset

# A launcher made for a listed folder while prune waits — the list says to
# restore an account first — keeps that folder out of the Trash.
trash_reset
ai add "$ELECTRON_APP" --profile Back
printf 'session\n' > "$DATA/fake-back/Cookies"
ai rm "Fake Back" -y
make_orphan "$DATA/fake-orphan-e"
answer_late 'ai restore "Fake Back"' yes prune
assert_rc "prune exits 0" 0 "$RUN_RC" "$RUN_OUT"
assert_contains "the folder was listed" "$RUN_OUT" 'can be restored: aidentity restore "Fake Back"'
assert_contains "and is skipped, with the reason" "$RUN_OUT" "Skipping fake-back — a launcher uses it now: Fake Back"
assert_file "its data stays" "$DATA/fake-back/Cookies"
assert_eq "for the launcher made while prune waited" "$DATA/fake-back" \
  "$(plist_key "$APPS/Fake Back.app" AIdentityDataDir)"
assert_contains "the other folder is still moved" "$RUN_OUT" "Moved 1 orphaned profile(s) to the Trash."
assert_dir "to the Trash" "$SB_TRASH/fake-orphan-e"
ai rm "Fake Back" --purge -y
trash_reset

# Not knowing is not "no launcher": a folder in the launcher directory that
# cannot be read could hold one. prune then lists nothing and asks nothing.
make_orphan "$DATA/fake-unsure"; mkdir "$APPS/Private"
chmod 000 "$APPS/Private"
ai_in yes prune
chmod 755 "$APPS/Private"
assert_rc_nonzero "a search that fails makes prune exit non-zero" "$RUN_RC" "$RUN_OUT"
assert_contains "it says why" "$RUN_OUT" \
  "Could not look through every launcher, so a profile folder may still have one. Nothing was moved."
assert_contains "and what to check" "$RUN_OUT" \
  "Check that every folder in $APPS can be read and that the disk is not full, then try again."
assert_not_contains "and asks nothing" "$RUN_OUT" "Type yes to confirm"
assert_dir "and keeps the folder" "$DATA/fake-unsure"
# The same folder made unreadable while the question waits.
answer_late 'chmod 000 "$APPS/Private"' yes prune
chmod 755 "$APPS/Private"
assert_rc_nonzero "a search that fails after the question exits non-zero too" "$RUN_RC" "$RUN_OUT"
assert_contains "it skips the folder, and says why" "$RUN_OUT" "Skipping fake-unsure — could not search everywhere for a launcher that uses it."
assert_dir "and keeps it" "$DATA/fake-unsure"
rmdir "$APPS/Private"; rm -r "$DATA/fake-unsure"

# Opened while the question waits: a pgrep that reports the profile only once
# the flag file is there.
LATE_BIN="$SANDBOX/stub-late"
LATE_FLAG="$SANDBOX/late-opened"
mkdir -p "$LATE_BIN"
printf '%s\n' '#!/bin/sh' "[ -f \"$LATE_FLAG\" ] || exit 1" \
  "printf '%s\\n' '101 /Apps/Fake.app/Contents/MacOS/Fake --user-data-dir=$DATA/fake-late'" > "$LATE_BIN/pgrep"
chmod +x "$LATE_BIN/pgrep"
ai add "$ELECTRON_APP" --profile Late
printf 'session\n' > "$DATA/fake-late/Cookies"
rm -f "$LATE_FLAG"
PATH="$LATE_BIN:$PATH" answer_late 'touch "$LATE_FLAG"' yes rm "Fake Late" --purge
rm -f "$LATE_FLAG"
assert_rc_nonzero "rm --purge of a profile opened while it asked exits non-zero" "$RUN_RC" "$RUN_OUT"
assert_contains "it says why" "$RUN_OUT" "The profile was opened while waiting for confirmation"
assert_file "and keeps the data" "$DATA/fake-late/Cookies"
assert_no_dir "nothing went to the Trash" "$SB_TRASH/fake-late"
ai restore "Fake Late"
# rename has no question, but its search for other launchers can take seconds.
printf '#!/bin/sh\ntouch "%s"\n' "$LATE_FLAG" > "$LATE_BIN/mdfind"; chmod +x "$LATE_BIN/mdfind"
PATH="$LATE_BIN:$PATH" ai rename "Fake Late" Later
rm -f "$LATE_FLAG"
assert_rc_nonzero "rename stops when the profile was opened while it searched" "$RUN_RC" "$RUN_OUT"
assert_contains "it says why" "$RUN_OUT" "is running right now"
assert_file "and moves nothing" "$DATA/fake-late/Cookies"
# mv would put the data inside a folder that was made in the meantime.
printf '#!/bin/sh\nmkdir -p "%s"\n' "$DATA/fake-later" > "$LATE_BIN/mdfind"
PATH="$LATE_BIN:$PATH" ai rename "Fake Late" Later
assert_rc_nonzero "and when the new folder appeared" "$RUN_RC" "$RUN_OUT"
assert_file "it moves nothing then either" "$DATA/fake-late/Cookies"
rmdir "$DATA/fake-later"
# A folder that cannot be read counts for more than a Spotlight that is silent.
mkdir "$APPS/Private"; chmod 000 "$APPS/Private"
BASH_ENV="$SPOT_BUSY" ai rename "Fake Late" Later
chmod 755 "$APPS/Private"; rmdir "$APPS/Private"
assert_rc_nonzero "rename stops when a launcher folder cannot be read" "$RUN_RC" "$RUN_OUT"
assert_contains "and says so" "$RUN_OUT" "so nothing was renamed"
assert_file "the data stays" "$DATA/fake-late/Cookies"
# Another app takes the old launcher's place while the new one is built.
SWAP_ENV="$SANDBOX/swap-env.sh"
printf 'function %s { mv "$APPS/Fake Late.app" "$SB/was.app"; mkdir "$APPS/Fake Late.app"; }\n' "$LSREG" > "$SWAP_ENV"
APPS="$APPS" SB="$SB" BASH_ENV="$SWAP_ENV" ai rename "Fake Late" Later
assert_rc "rename ends" 0 "$RUN_RC" "$RUN_OUT"
assert_dir "and leaves that app alone" "$APPS/Fake Late.app"
rm -rf "$APPS/Fake Late.app" "$SB/was.app"
ai rm "Fake Later" --purge -y
# prune asks too, before each folder.
make_pgrep_stubs
make_orphan "$BUSY_DATA"
PATH="$PGREP_STUB:$PATH" ai prune -y
assert_contains "prune skips a folder something runs on" "$RUN_OUT" "Skipping fake-busy — something is running on it."
assert_dir "and keeps it" "$BUSY_DATA"
rm -r "$BUSY_DATA"

# With no terminal to answer on, prune moves nothing.
make_orphan "$DATA/fake-noterm"
ai prune
assert_rc_nonzero "prune with no terminal exits non-zero" "$RUN_RC" "$RUN_OUT"
assert_contains "it says why" "$RUN_OUT" "Nothing to confirm with."
assert_dir "and moves nothing" "$DATA/fake-noterm"
rm -r "$DATA/fake-noterm"

# A symlink in the data root that leads out of it is never followed out.
make_orphan "$SB/outside-prune"
printf 'keep\n' > "$SB/outside-prune/keep.txt"
ln -s "$SB/outside-prune" "$DATA/fake-pointer"
ai prune -y
assert_rc "prune with a symlink out of the data root exits 0" 0 "$RUN_RC" "$RUN_OUT"
assert_contains "it skips it, and says why" "$RUN_OUT" "Skipping fake-pointer — outside the aidentity data root."
assert_file "what it points to stays" "$SB/outside-prune/keep.txt"
if [ -L "$DATA/fake-pointer" ]; then _pass "and so does the link"; else _fail "and so does the link" "it is gone"; fi
rm -f "$DATA/fake-pointer"
rm -rf "$SB/outside-prune"
trash_reset


group "prune takes profiles only"

# AIDENTITY_DATA_ROOT can be any folder, with other things in it: photos, or the
# data of an app's original account.
mkdir -p "$DATA/Holiday photos" "$DATA/Fake/Default"
printf 'x\n' > "$DATA/Holiday photos/one.jpg"
printf 'session\n' > "$DATA/Fake/Cookies"
make_orphan "$DATA/fake-old" "$DATA/fake-older"
ai doctor
assert_contains "doctor counts the profile folders only" "$RUN_OUT" "2 profile folder(s) have no launcher"
ai prune -y
assert_contains "prune moves those" "$RUN_OUT" "Moved 2 orphaned profile(s) to the Trash."
assert_dir "to the Trash" "$SB_TRASH/fake-old"
assert_file "a folder that is not a profile stays" "$DATA/Holiday photos/one.jpg"
assert_file "and so does an app's own data" "$DATA/Fake/Cookies"
ai prune -y
assert_rc "with nothing else there, prune has nothing to do" 0 "$RUN_RC" "$RUN_OUT"
assert_contains "and says so" "$RUN_OUT" "every profile has a launcher"
rm -rf "$DATA/Holiday photos" "$DATA/Fake"
trash_reset
# aidentity's own folder holds profiles only, and one from before 1.2.0 has no
# record. HOME is in the sandbox.
OWN_ROOT="$HOME/Library/Application Support/aidentity/profiles"
mkdir -p "$OWN_ROOT/fake-early/Default"
AIDENTITY_DATA_ROOT='' ai prune -y
assert_dir "in aidentity's own folder, one without a record is a profile too" "$SB_TRASH/fake-early"
rm -rf "$HOME/Library/Application Support/aidentity"
trash_reset

# A step of the search that fails is not "no launcher found".
ai add "$ELECTRON_APP" --profile Steps
printf 'session\n' > "$DATA/fake-steps/Cookies"
AWK_STUB="$SANDBOX/stub-awk"; mkdir -p "$AWK_STUB"
printf '#!/bin/sh\nexit 1\n' > "$AWK_STUB/awk"; chmod +x "$AWK_STUB/awk"
PATH="$AWK_STUB:$PATH" ai prune -y
assert_rc_nonzero "prune stops when a step of the search fails" "$RUN_RC" "$RUN_OUT"
assert_file "and the profile that has a launcher stays" "$DATA/fake-steps/Cookies"
# Nor is a launcher that cannot be asked, because PlistBuddy, or any new process,
# cannot start.
MUTE_ENV="$SANDBOX/mute-env.sh"
cat "$BASH_ENV" - > "$MUTE_ENV" <<'STUB'
function /usr/libexec/PlistBuddy {
  case "$2 $3" in "Print :${MUTE%% *} "*"/Fake Steps.app/"*) ${MUTE#* } ;; esac
  command /usr/libexec/PlistBuddy "$@"
}
function /usr/bin/stat {
  case "$*" in *"/Fake Steps.app") return 126 ;; esac
  command /usr/bin/stat "$@"
}
STUB
export MUTE
for MUTE in "AIdentityProfile return 126" "AIdentityDataDir return 126" "AIdentityDataDir cannot_start"; do
  BASH_ENV="$MUTE_ENV" ai prune -y
  assert_rc_nonzero "prune stops when a launcher cannot be asked: $MUTE" "$RUN_RC" "$RUN_OUT"
  assert_not_contains "before it lists the profile" "$RUN_OUT" "Profile data with no launcher"
  assert_file "and the profile stays" "$DATA/fake-steps/Cookies"
  cp -R "$APPS/Fake Steps.app" "$APPS/Fake Twin.app"
  BASH_ENV="$MUTE_ENV" ai rm "Fake Twin" --purge -y
  assert_rc_nonzero "so does rm --purge of another launcher on it" "$RUN_RC" "$RUN_OUT"
  assert_file "and the profile stays" "$DATA/fake-steps/Cookies"
done
# Nor does a command go on that needs to know the folder itself. rename and add
# would leave a launcher that opens an empty one.
BASH_ENV="$MUTE_ENV" ai rename "Fake Steps" Walked
assert_rc_nonzero "rename stops too" "$RUN_RC" "$RUN_OUT"
assert_no_dir "with no new launcher" "$APPS/Fake Walked.app"
AIDENTITY_DATA_ROOT="$SB/other-root" BASH_ENV="$MUTE_ENV" ai add "$ELECTRON_APP" --profile Steps
assert_rc_nonzero "and add on a profile that exists" "$RUN_RC" "$RUN_OUT"
assert_eq "which keeps its folder" "$DATA/fake-steps" "$(plist_key "$APPS/Fake Steps.app" AIdentityDataDir)"
BASH_ENV="$MUTE_ENV" ai rm "Fake Steps" --purge -y
assert_dir "and rm, with nothing removed" "$APPS/Fake Steps.app"
unset MUTE
# A launcher that lost the entry gets the same answer each time, so doctor and
# rename name the way out.
/usr/libexec/PlistBuddy -c 'Delete :AIdentityDataDir' "$APPS/Fake Steps.app/Contents/Info.plist"
ai doctor
assert_contains "doctor says what to do" "$RUN_OUT" "it records no profile folder — add the profile again"
ai rename "Fake Steps" Walked
assert_contains "rename names the command that repairs a launcher" "$RUN_OUT" 'aidentity add "Fake" --profile "Steps"'
ai add "Fake" --profile "Steps"
assert_eq "which finds the folder again" "$DATA/fake-steps" "$(plist_key "$APPS/Fake Steps.app" AIdentityDataDir)"
assert_file "with the session in it" "$DATA/fake-steps/Cookies"
# A stat that cannot start does not make one folder by two paths into two.
ln -s "$DATA" "$SB/data-link"
libcall eval "function /usr/bin/stat { cannot_start; }; launchers_sharing '$SB/data-link/fake-steps'"
assert_eq "a launcher is found by another path of its folder" "Fake Steps" "$RUN_OUT"
rm "$SB/data-link"
# Nor is a list that a full disk has no room for (bash 3.2 keeps a here-document
# in a file, and so does a newer one with BASH_COMPAT=50), or one that a program
# that cannot start leaves short.
FULL_DISK="trap '' XFSZ; ulimit -f 0"
for ASK in "$FULL_DISK; all_launchers" "$FULL_DISK; claimed_dir_ids x" "$FULL_DISK; launchers_sharing x '' x" \
  "$FULL_DISK; cmd_prune" "$FULL_DISK; cmd_restore" \
  'app_search_dirs() { printf "/usr\n/bin\n"; }; find() { [ "$2" != /usr ] || return 126; }; APPS_DIR=/none; all_launchers' \
  'function /usr/bin/stat { return 126; }; claimed_dir_ids "$APPS_DIR/Fake Steps.app"'; do
  BASH_COMPAT=50 libcall eval "$ASK"
  assert_rc "it fails with: $ASK" 1 "$RUN_RC" "$RUN_OUT"
done
ai rm "Fake Steps" --purge -y
trash_reset


group "a Launch Services that does not answer"

# It is told about each new launcher, and can take minutes to answer. add goes
# on without it, and leaves nothing waiting for it.
LS_BUSY="$SANDBOX/ls-busy.sh"
cat > "$LS_BUSY" <<STUB
function $LSREG {
  exec /bin/sh -c 'printf "%s\n" "\$\$" "\$*" > "$SANDBOX/ls-asked"; exec /bin/sleep 300' sh "\$@"
}
STUB
BASH_ENV="$LS_BUSY" ai add "$ELECTRON_APP" --profile Unasked
assert_rc "add ends" 0 "$RUN_RC" "$RUN_OUT"
assert_contains "and made the launcher" "$RUN_OUT" "Created Fake Unasked"
assert_eq "which it had told Launch Services about" "-f $APPS/Fake Unasked.app" "$(sed -n 2p "$SANDBOX/ls-asked")"
if kill -0 "$(head -1 "$SANDBOX/ls-asked")" 2>/dev/null; then _fail "nothing is left waiting" "still running"
else _pass "nothing is left waiting"; fi
ai rm "Fake Unasked" --purge -y
trash_reset


group "a Spotlight that does not answer"

# The commands that only look for launchers go on without it. The ones that
# move data to the Trash keep the data: Spotlight may know of a launcher.
BASH_ENV="$SPOT_BUSY" ai add "$ELECTRON_APP" --profile Busy
assert_rc "add goes on" 0 "$RUN_RC" "$RUN_OUT"
assert_contains "and says that the search was cut short" "$RUN_OUT" "Spotlight did not answer within 5 seconds"
assert_dir "the launcher is made" "$APPS/Fake Busy.app"
BASH_ENV="$SPOT_BUSY" ai doctor
assert_contains "doctor counts it as a problem" "$RUN_OUT" "1 problem"
printf 'session\n' > "$DATA/fake-busy/Cookies"
BASH_ENV="$SPOT_BUSY" ai rm "Fake Busy" --purge -y
assert_rc_nonzero "rm --purge cannot finish" "$RUN_RC" "$RUN_OUT"
assert_contains "and says so" "$RUN_OUT" "Profile data kept"
assert_file "the data stays" "$DATA/fake-busy/Cookies"
BASH_ENV="$SPOT_BUSY" ai_in yes prune
assert_rc_nonzero "prune stops" "$RUN_RC" "$RUN_OUT"
assert_contains "and says why" "$RUN_OUT" "Run this again when Spotlight answers."
assert_not_contains "before its question" "$RUN_OUT" "Type yes to confirm"
assert_file "the data stays" "$DATA/fake-busy/Cookies"
BASH_ENV="$SPOT_BUSY" ai restore "Fake Busy"
assert_rc "restore brings the launcher back" 0 "$RUN_RC" "$RUN_OUT"
assert_dir "as before" "$APPS/Fake Busy.app"
BASH_ENV="$SPOT_BUSY" ai rename "Fake Busy" Calm
assert_rc "rename goes on" 0 "$RUN_RC" "$RUN_OUT"
assert_file "and takes the data along" "$DATA/fake-calm/Cookies"
ai rm "Fake Calm" --purge -y
assert_no_dir "with an answer from Spotlight, the data goes" "$DATA/fake-calm"
trash_reset

# The limit itself, on the real clock, and Ctrl-C while it runs. Either way no
# search is left behind.
SPOT_HANG="$SANDBOX/stub-spot-hang"; SPOT_PID="$SANDBOX/spot-pid"
mkdir -p "$SPOT_HANG"
printf '#!/bin/sh\necho $$ > "%s.new"; mv "%s.new" "%s"\nexec sleep 60\n' "$SPOT_PID" "$SPOT_PID" "$SPOT_PID" > "$SPOT_HANG/mdfind"
chmod +x "$SPOT_HANG/mdfind"
rm -f "$SPOT_PID"; SPOT_T=$SECONDS
PATH="$SPOT_HANG:$PATH" libcall spotlight query
SPOT_T=$((SECONDS - SPOT_T))
assert_rc "a search that does not end is ended" 1 "$RUN_RC" "$RUN_OUT"
if [ "$SPOT_T" -ge 5 ] && [ "$SPOT_T" -le 30 ]; then _pass "after about 5 seconds"; else _fail "after about 5 seconds" "it took $SPOT_T"; fi
if kill -0 "$(cat "$SPOT_PID")" 2>/dev/null; then _fail "and its process is gone"; else _pass "and its process is gone"; fi
libcall eval 'mdfind() { return 126; }; spotlight query'
assert_rc "one that cannot start gave no answer either" 1 "$RUN_RC" "$RUN_OUT"
libcall eval 'mdfind() { return 1; }; spotlight query'
assert_rc "but one that ends with 1 did" 0 "$RUN_RC" "$RUN_OUT"
rm -f "$SPOT_PID"
PATH="$SPOT_HANG:$PATH" ai_int "$SPOT_PID" doctor
assert_rc "Ctrl-C during the search ends the command" 130 "$RUN_RC" "$RUN_OUT"
assert_not_contains "at once" "$RUN_OUT" "did not answer"
if kill -0 "$(cat "$SPOT_PID")" 2>/dev/null; then _fail "and the search"; else _pass "and the search"; fi


group "rename and rebuild edge cases"

ai add "$ELECTRON_APP" --profile lower
printf 'session\n' > "$DATA/fake-lower/Cookies"
ai rename "Fake lower" Lower
assert_rc "a rename that only changes capitals works" 0 "$RUN_RC" "$RUN_OUT"
ON_DISK=""
for a in "$APPS"/*.app; do
  case "$(basename "$a")" in [Ff][Aa][Kk][Ee]\ [Ll][Oo][Ww][Ee][Rr].app) ON_DISK=$(basename "$a") ;; esac
done
assert_eq "the launcher has the new capitals on disk" "Fake Lower.app" "$ON_DISK"
assert_file "the data stays where it was" "$DATA/fake-lower/Cookies"
ai rm "Fake Lower" --purge -y

ai add "$ELECTRON_APP" --profile Alpha
ai rename "Fake Alpha" Beta
assert_eq "a default badge letter follows the new name" "B" "$(plist_key "$APPS/Fake Beta.app" AIdentityBadge)"
ai rm "Fake Beta" --purge -y
ai add "$ELECTRON_APP" --profile Gamma --badge Z
ai rename "Fake Gamma" Delta
assert_eq "a badge chosen by hand is kept" "Z" "$(plist_key "$APPS/Fake Delta.app" AIdentityBadge)"
ai rm "Fake Delta" --purge -y

# A launcher as aidentity 1.0.0 wrote it: no badge or colour keys at all.
ai add "$ELECTRON_APP" --profile Legacy
/usr/libexec/PlistBuddy -c "Delete :AIdentityBadge" -c "Delete :AIdentityColor" \
  "$APPS/Fake Legacy.app/Contents/Info.plist" >/dev/null 2>&1
ai rebuild "Fake Legacy"
assert_rc "a 1.0.0 launcher rebuilds" 0 "$RUN_RC" "$RUN_OUT"
assert_eq "it gets its default badge back instead of losing it" "L" \
  "$(plist_key "$APPS/Fake Legacy.app" AIdentityBadge)"
assert_contains "and the user is told why" "$RUN_OUT" "1.0.0"
ai rm "Fake Legacy" --purge -y

GONE_APP="$SRC/Gone.app"
make_electron_app "$GONE_APP"
ai add "$GONE_APP" --profile G
rm -rf "$GONE_APP"
ai rebuild "Gone G"
assert_rc_nonzero "rebuild exits non-zero when the app cannot be found" "$RUN_RC" "$RUN_OUT"
assert_not_contains "and prints no success tick" "$RUN_OUT" "Rebuilt 0"
ai rm "Gone G" --purge -y


group "launcher discovery and input edge cases"

# A launcher filed into a folder of a SYMLINKED launcher directory. find without
# -H does not follow the symlinked start, so prune saw no launcher and deleted
# the profile behind it.
mkdir -p "$APPS/Filed"
ln -s "$APPS" "$SB/apps-link"
ai add "$ELECTRON_APP" --profile Linkapps
printf 'session\n' > "$DATA/fake-linkapps/Cookies"
mv "$APPS/Fake Linkapps.app" "$APPS/Filed/"
AIDENTITY_APPS_DIR="$SB/apps-link" ai prune -y
assert_file "prune follows a symlinked launcher directory into its folders" "$DATA/fake-linkapps/Cookies"
mv "$APPS/Filed/Fake Linkapps.app" "$APPS/"
rm -f "$SB/apps-link"

# uninstall.sh must find the same launchers, or it calls their data orphaned
# and deletes it while the launcher stays. Only scan_launchers runs here; the
# removal functions are never called by the suite.
mv "$APPS/Fake Linkapps.app" "$APPS/Filed/"
make_orphan "$DATA/left-behind"
# `set --` first: a sourced file sees the caller's arguments, and uninstall.sh
# reads $1 as an option.
SCAN=$(HOME="$SANDBOX/tty-home" "$BASH_BIN" -c 'lib=$1; set --; . "$lib" >/dev/null 2>&1; scan_launchers
  for a in ${LAUNCHERS[@]+"${LAUNCHERS[@]}"}; do printf "L %s\n" "$a"; done
  for o in ${ORPHANS[@]+"${ORPHANS[@]}"}; do printf "O %s\n" "$o"; done' x "$UNINST_LIB" 2>&1)
assert_contains "uninstall lists a launcher kept in a folder" "$SCAN" "L $APPS/Filed/Fake Linkapps.app"
assert_not_contains "and does not call its data orphaned" "$SCAN" "O $DATA/fake-linkapps"
assert_contains "real orphaned data is still listed" "$SCAN" "O $DATA/left-behind"
# A launcher that is itself a symlink in the launcher folder, pointing outside.
mkdir -p "$SB/apps-elsewhere"
mv "$APPS/Filed/Fake Linkapps.app" "$SB/apps-elsewhere/"
ln -s "$SB/apps-elsewhere/Fake Linkapps.app" "$APPS/Fake Linkapps.app"
SCAN=$(HOME="$SANDBOX/tty-home" "$BASH_BIN" -c 'lib=$1; set --; . "$lib" >/dev/null 2>&1; scan_launchers
  for a in ${LAUNCHERS[@]+"${LAUNCHERS[@]}"}; do printf "L %s\n" "$a"; done
  for o in ${ORPHANS[@]+"${ORPHANS[@]}"}; do printf "O %s\n" "$o"; done' x "$UNINST_LIB" 2>&1)
assert_contains "uninstall lists a launcher that is a symlink" "$SCAN" "L $APPS/Fake Linkapps.app"
assert_not_contains "and does not call its data orphaned" "$SCAN" "O $DATA/fake-linkapps"
rm -f "$APPS/Fake Linkapps.app"
mv "$SB/apps-elsewhere/Fake Linkapps.app" "$APPS/Filed/"
rmdir "$SB/apps-elsewhere"
mv "$APPS/Filed/Fake Linkapps.app" "$APPS/"
rmdir "$APPS/Filed"; rm -r "$DATA/left-behind"
ai rm "Fake Linkapps" --purge -y

# Folder lists are split on ':' only. A * or ? in a folder name used to be
# expanded against the current directory.
mkdir -p "$SB/glob-cwd/match-a" "$SB/bin-real"
SPLIT=$(cd "$SB/glob-cwd" && "$BASH_BIN" -c 'lib=$1; list=$2; set --; . "$lib" >/dev/null 2>&1
  split_dirs "$list"; printf "[%s]\n" "${DIRS[@]}"
  case $- in *f*) echo "globbing left off" ;; esac' x "$UNINST_LIB" "/one:match-*::/two words" 2>&1)
assert_eq "split_dirs keeps * literal and spaces inside a folder" \
  "$(printf '[/one]\n[match-*]\n[]\n[/two words]')" "$SPLIT"
cp "$REPO_DIR/bin/aidentity" "$SB/bin-real/aidentity"
RUN_OUT=$(AIDENTITY_BIN_DIRS="$SB/bin-*" "$BASH_BIN" -c 'lib=$1; set --; . "$lib" >/dev/null 2>&1
  remove_binary' x "$UNINST_LIB" 2>&1 </dev/null)
assert_contains "a * in AIDENTITY_BIN_DIRS is not expanded to other folders" "$RUN_OUT" "not installed anywhere obvious"
assert_file "and the copy it would have matched stays" "$SB/bin-real/aidentity"
rm -rf "$SB/glob-cwd" "$SB/bin-real"

ai add "$ELECTRON_APP" --profile Latin --badge "$(printf '\351')"
assert_rc "a badge that is not text still builds" 0 "$RUN_RC" "$RUN_OUT"
assert_contains "and says it used the default" "$RUN_OUT" "not a character"
assert_eq "the default badge is used" "L" "$(plist_key "$APPS/Fake Latin.app" AIdentityBadge)"
ai rm "Fake Latin" --purge -y

libcall list_compatible_apps
IDX=$(printf '%s\n' "$RUN_OUT" | grep -n -x -F "$ELECTRON_APP" | cut -d: -f1)
ai_tty "18446744073709551617\n${IDX}\nDigits\n" add
assert_contains "a 20-digit menu answer is refused, not wrapped around" "$RUN_OUT" "Please enter a number"
assert_dir "the next valid answer is used" "$APPS/Fake Digits.app"
ai rm "Fake Digits" --purge -y

ai_tty "y\n${IDX}\nDecl One\nn\ny\n${IDX}\nDecl Two\nn\nn\nn\n" setup
assert_rc "setup with two accounts for one app finishes" 0 "$RUN_RC" "$RUN_OUT"
assert_eq "a declined Main launcher is offered only once" "1" \
  "$(printf '%s\n' "$RUN_OUT" | grep -c "Add a 'Fake Main' launcher")"
assert_dir "both accounts were created" "$APPS/Fake Decl Two.app"
ai rm "Fake Decl One" --purge -y
ai rm "Fake Decl Two" --purge -y


group "interrupts, aliases and symlinks"

# An interrupt while rename builds the new launcher. The data has already
# moved; the old launcher still points at the old path. The handler must move
# the data back. A stub codesign slows the build so the signal lands inside it.
SLOW_STUB="$SANDBOX/stub-slow"
mkdir -p "$SLOW_STUB"
printf '#!/bin/sh\nsleep 4\nexit 0\n' > "$SLOW_STUB/codesign"
# Signing runs only when xcode-select answers, so answer it here too: the
# pause must not depend on the developer's toolchain.
printf '#!/bin/sh\necho /Library/Developer/CommandLineTools\n' > "$SLOW_STUB/xcode-select"
chmod +x "$SLOW_STUB/codesign" "$SLOW_STUB/xcode-select"
ai add "$ELECTRON_APP" --profile Intr
printf 'session\n' > "$DATA/fake-intr/Cookies"
PATH="$SLOW_STUB:$PATH" "$BASH_BIN" "$AIDENTITY" rename "Fake Intr" Gone </dev/null >"$SANDBOX/intr.out" 2>&1 &
INTR_PID=$!
sleep 1.5
kill -TERM "$INTR_PID" 2>/dev/null
wait "$INTR_PID" 2>/dev/null
assert_file "an interrupted rename puts the session back" "$DATA/fake-intr/Cookies"
assert_no_dir "and leaves no moved copy" "$DATA/fake-gone"
assert_dir "the old launcher is still there" "$APPS/Fake Intr.app"
assert_eq "and still points at the session" "$DATA/fake-intr" "$(plist_key "$APPS/Fake Intr.app" AIdentityDataDir)"
assert_no_dir "no half-built launcher is left" "$APPS/Fake Gone.app"
assert_eq "no staging folder is left" "0" "$(find "$APPS" -maxdepth 1 -name '.aidentity-*' | wc -l | tr -d ' ')"
# Ctrl-C at two exact moments: this mv has just put LAST_AT in its place. And one
# more when it is about to put AGAIN there.
LAST_STUB="$SANDBOX/stub-last"; mkdir -p "$LAST_STUB"
printf '%s\n' '#!/bin/sh' 'for a; do last=$a; done' \
  '[ "${last##*/}" != "${AGAIN:-}" ] || kill -INT "$PPID" $$' '/bin/mv "$@"; rc=$?' \
  "case \"\$last\" in */\"\$LAST_AT\") : > '$SANDBOX/mv-done'; sleep 2 ;; esac" 'exit $rc' > "$LAST_STUB/mv"
chmod +x "$LAST_STUB/mv"
LAST_AT=fake-gone PATH="$LAST_STUB:$PATH" ai_int "$SANDBOX/mv-done" rename "Fake Intr" Gone
assert_contains "Ctrl-C right after the data moved puts it back, and says so" "$RUN_OUT" \
  "the profile was moved back to $DATA/fake-intr"
assert_file "the session is where the old launcher looks" "$DATA/fake-intr/Cookies"
rm -f "$SANDBOX/mv-done"
AIDENTITY_DATA_ROOT="$SB/a|b" ai add "$ELECTRON_APP" --profile Pipe
printf 'session\n' > "$SB/a|b/fake-pipe/Cookies"
AIDENTITY_DATA_ROOT="$SB/a|b" LAST_AT=fake-gone AGAIN=fake-pipe PATH="$LAST_STUB:$PATH" \
  ai_int "$SANDBOX/mv-done" rename "Fake Pipe" Gone
assert_file "a second Ctrl-C does not stop that, nor does a | in the path" "$SB/a|b/fake-pipe/Cookies"
AIDENTITY_DATA_ROOT="$SB/a|b" ai rm "Fake Pipe" --purge -y
rm -f "$SANDBOX/mv-done"
LAST_AT='Fake Gone.app' PATH="$LAST_STUB:$PATH" ai_int "$SANDBOX/mv-done" rename "Fake Intr" Gone
assert_rc "with the new launcher in place, rename finishes in spite of Ctrl-C" 0 "$RUN_RC" "$RUN_OUT"
assert_file "the session is where the new launcher looks" "$DATA/fake-gone/Cookies"
assert_dir "the new launcher is there" "$APPS/Fake Gone.app"
assert_no_dir "and the old one is gone" "$APPS/Fake Intr.app"
ai rm "Fake Gone" --purge -y
# And while Launch Services is slow, the last thing it waits for.
ai add "$ELECTRON_APP" --main
rm -f "$SANDBOX/ls-asked"
BASH_ENV="$LS_BUSY" ai_int "$SANDBOX/ls-asked" rename "Fake Main" Original
assert_rc "also for a main launcher, whose data does not move" 0 "$RUN_RC" "$RUN_OUT"
assert_no_dir "and the old one is gone too" "$APPS/Fake Main.app"
ai rm "Fake Original" -y

# Stopped between the two moves of a swap: the old launcher is set aside in the
# stage, the new one not yet in place. Cleanup must put the old one back.
mkdir -p "$SANDBOX/swapstage/.previous/Contents"
printf 'old\n' > "$SANDBOX/swapstage/.previous/Contents/marker"
RUN_OUT=$("$BASH_BIN" -c '. "$1" >/dev/null 2>&1
  BUILD_STAGE="$2"; SWAP_PREV="$2/.previous"; SWAP_DST="$3"; _cleanup_stage' x "$LIB" \
  "$SANDBOX/swapstage" "$APPS/Swap Target.app" 2>&1)
assert_file "cleanup puts a set-aside launcher back" "$APPS/Swap Target.app/Contents/marker"
assert_no_dir "and then removes the stage" "$SANDBOX/swapstage"
rm -rf "$APPS/Swap Target.app"

# Ctrl-C at that moment of a real repair, after doctor --fix has moved the old
# launcher away. This mv waits right after that move.
SWAP_STUB="$SANDBOX/stub-swap"; SWAP_FLAG="$SANDBOX/swap-flag"
mkdir -p "$SWAP_STUB"
printf '%s\n' '#!/bin/sh' '/bin/mv "$@"; rc=$?; for a; do last=$a; done' \
  "case \"\$last\" in */.previous) : > '$SWAP_FLAG'; sleep 5 ;; esac" 'exit $rc' > "$SWAP_STUB/mv"
chmod +x "$SWAP_STUB/mv"
ai add "$ELECTRON_APP" --profile Mend
rm -f "$DATA/fake-mend/.aidentity-profile.plist" "$SWAP_FLAG"
PATH="$SWAP_STUB:$PATH" ai_int "$SWAP_FLAG" doctor --fix
assert_file "the repair was under way" "$SWAP_FLAG"
assert_rc "Ctrl-C ends doctor --fix" 130 "$RUN_RC" "$RUN_OUT"
assert_dir "the profile still has its launcher" "$APPS/Fake Mend.app"
assert_eq "which is whole" "$DATA/fake-mend" "$(plist_key "$APPS/Fake Mend.app" AIdentityDataDir)"
assert_eq "no staging folder is left" "0" "$(find "$APPS" -maxdepth 1 -name '.aidentity-*' | wc -l | tr -d ' ')"
ai rm "Fake Mend" --purge -y

# Something else took the launcher's place while the new one was built.
make_decoy_app "$APPS/Taken.app"
mkdir -p "$SANDBOX/swapstage/new.app"
libcall _swap_in "$SANDBOX/swapstage/new.app" "$APPS/Taken.app" "$SANDBOX/swapstage"
assert_rc_nonzero "an app that is not a launcher is not swapped out" "$RUN_RC" "$RUN_OUT"
assert_file "it is still there" "$APPS/Taken.app/Contents/Resources/important.txt"
rm -rf "$APPS/Taken.app" "$SANDBOX/swapstage"

# A symlink to a launcher must not be mistaken for it.
ai add "$ELECTRON_APP" --profile Aliased
ln -s "$APPS/Fake Aliased.app" "$APPS/A Alias.app"
ai set "Fake Aliased" --color red
assert_eq "set acts on the launcher, not on a symlink to it" "E5484D" \
  "$(plist_key "$APPS/Fake Aliased.app" AIdentityColor)"
if [ -L "$APPS/A Alias.app" ]; then _pass "the symlink is left as it was"; else _fail "the symlink is left as it was" "it was replaced"; fi
rm -f "$APPS/A Alias.app"
ai rm "Fake Aliased" --purge -y

# A launcher renamed to "previous" in Finder: its replacement must not end up
# with the old bundle nested inside it.
ai add "$ELECTRON_APP" --profile Prev
mv "$APPS/Fake Prev.app" "$APPS/previous.app"
ai set previous --color teal
assert_rc "a launcher called previous can be rebuilt" 0 "$RUN_RC" "$RUN_OUT"
assert_no_dir "with nothing nested inside it" "$APPS/previous.app/previous.app"
rm -rf "$APPS/previous.app" "$DATA/fake-prev"

# A recorded profile path that is a symlink: its target is claimed, not orphaned.
make_orphan "$DATA/moved-here"
printf 'session\n' > "$DATA/moved-here/Cookies"
ai add "$ELECTRON_APP" --profile Linked2
rm -rf "$DATA/fake-linked2"
ln -s "$DATA/moved-here" "$DATA/fake-linked2"
ai prune -y
assert_file "prune keeps the folder a profile's symlink points at" "$DATA/moved-here/Cookies"
ai rm "Fake Linked2" -y
rm -f "$DATA/fake-linked2"
rm -rf "$DATA/moved-here"
