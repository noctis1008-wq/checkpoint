#!/usr/bin/env bash
# End-to-end test of scripts/3ds/universal/reboot_gm9.c in the host simulator:
# which button it tells the user to hold for each payload layout, that it only
# calls sys_reboot() after a yes, and that a missing payload stops it early.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
build="${BUILD:-$here/build}"
[ -x "$build/host_sim" ] || "$here/build.sh" "$build"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
sd="$work/sd"
pl="$sd/luma/payloads"
mkdir -p "$sd"
echo "000400000011C500|Test|1|0" > "$sd/titles.txt"
sed -e "s|#define PAYLOADS \"/luma/payloads\"|#define PAYLOADS \"$pl\"|" \
    "$root/scripts/3ds/universal/reboot_gm9.c" > "$work/rb.c"
grep -q "$pl" "$work/rb.c"

fail() { echo "FAIL: $*"; exit 1; }
# run <name> <expected exit> <answers...>
run() {
    local name="$1" want="$2"; shift 2
    printf '%s\n' "$@" > "$sd/answers.txt"
    echo "=== $name"
    local rc=0
    (cd "$work" && "$build/host_sim" "$sd" "$work/rb.c" "") > "$work/$name.out" 2> "$work/$name.err" || rc=$?
    if [ "$rc" != "$want" ]; then tail -30 "$work/$name.out"; tail -15 "$work/$name.err"; fail "$name exited $rc"; fi
}
# dialogs and [sim] lines are on stdout, script_log's [log] lines on stderr
has()  { cat "$work/$1.out" "$work/$1.err" | grep -q "$2" || { cat "$work/$1.out"; fail "$1: expected '$2'"; }; }
hasnt() { ! cat "$work/$1.out" "$work/$1.err" | grep -q "$2" || { cat "$work/$1.out"; fail "$1: unexpected '$2'"; }; }

# no payload folder at all
run 01-missing 1 ok
has 01-missing "is not in"
hasnt 01-missing "sys_reboot"

# the only payload, plain name: START, no menu
mkdir -p "$pl"
echo FIRM > "$pl/GodMode9_RefFix.firm"
run 02-single 0 y
has 02-single "Hold START from now"
has 02-single "\[sim\] sys_reboot()"

# declining never reboots
run 03-cancel 0 n
hasnt 03-cancel "sys_reboot"

# plain name next to other payloads: START, then the menu
echo FIRM > "$pl/GodMode9.firm"
echo notes > "$pl/readme.txt"
run 04-menu 0 y
has 04-menu "payload menu appears"
has 04-menu "2 .firm in the folder"

# hotkey names
rm "$pl/GodMode9_RefFix.firm"
echo FIRM > "$pl/x_GodMode9_RefFix.firm"
run 05-x 0 y
has 05-x "Hold X from now"
has 05-x "\[sim\] sys_reboot()"

rm "$pl/x_GodMode9_RefFix.firm"
echo FIRM > "$pl/START_godmode9_reffix.FIRM"
run 06-lstart 0 y
has 06-lstart "Hold L + START from now"

rm "$pl/START_godmode9_reffix.FIRM"
echo FIRM > "$pl/left_GodMode9_RefFix.firm"
run 07-left 0 y
has 07-left "Hold D-Pad Left from now"

# only another GodMode9 build: not ours, so nothing happens
rm "$pl/left_GodMode9_RefFix.firm"
run 08-other-only 1 ok
has 08-other-only "is not in"
hasnt 08-other-only "sys_reboot"

echo "all reboot_gm9 tests passed"
