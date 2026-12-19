#!/usr/bin/env bash
# End-to-end test of scripts/common/universal/c_github_downloader.c against mock_github.py.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
work="${TMPDIR:-/tmp}/github-sim"
build="$work/build"
port=18766
rm -rf "$work"
mkdir -p "$work"
"$here/build.sh" "$build" >/dev/null
sd="$work/sd"
mkdir -p "$sd"
ln -s / "$work/sdmc:"
# point the script at the mock, and its SD-root prefix at the test card
sed -e "s|https://api.github.com/repos/|http://127.0.0.1:$port/api/repos/|" \
    -e "s|https://github.com/|http://127.0.0.1:$port/|" \
    -e "s|        g_sd\[0\] = '\\\\0';|        strcpy(g_sd, \"$sd\");|" \
    "$root/scripts/common/universal/c_github_downloader.c" > "$work/gh.c"
grep -q "strcpy(g_sd, \"$sd\")" "$work/gh.c"
echo "000400000011C500|Test|1|0" > "$sd/titles.txt"
python3 "$here/mock_github.py" $port &
mock=$!
trap 'kill $mock 2>/dev/null || true' EXIT
sleep 1
fail() { echo "FAIL: $*"; exit 1; }
run() {
    local name="$1"; shift
    printf '%s\n' "$@" > "$sd/answers.txt"
    echo "=== $name"
    local rc=0
    (cd "$work" && "$build/host_sim" "$sd" "$work/gh.c" "") > "$work/$name.out" 2> "$work/$name.err" || rc=$?
    if [ "$rc" != "${EXPECT:-0}" ]; then tail -30 "$work/$name.out"; tail -15 "$work/$name.err"; fail "$name exited $rc"; fi
    grep -E "^\[sim\]" "$work/$name.out"
}
run 01-preset-firm 0 y ok
[ -f "$sd/luma/payloads/GodMode9_RefFix.firm" ] || fail "firm not saved (first preset)"
[ ! -f "$sd/luma/payloads/GodMode9_RefFix.firm.part" ] || fail ".part left behind"
run 02-preset-o3ds-luma 1 y ok
[ "$(cat "$sd/luma/payloads/Luma3DS-o3ds-rec.firm")" = "FIRMLUMAREC" ] || fail "Luma3DS-o3ds-rec.firm not saved to /luma/payloads"
run 03-preset-o3ds-rec 2 y ok
[ "$(cat "$sd/3ds/sdbench.3dsx")" = "3DSXBENCH" ] || fail "sdbench.3dsx not saved to /3ds"
run 03b-preset-dropbox 3 y ok
[ "$(cat "$sd/scripts/universal/dropbox.c")" = "/* dropbox */" ] || fail "dropbox.c not saved"
echo "/* old name */" > "$sd/scripts/universal/github_downloader.c"
run 04-self-update 4 y ok
[ -f "$sd/scripts/universal/c_github_downloader.c" ] || fail "self-update not saved"
[ "$(cat "$sd/scripts/universal/reboot_gm9.c")" = "/* reboot */" ] || fail "reboot_gm9.c not updated with the downloader"
[ ! -f "$sd/scripts/universal/github_downloader.c" ] || fail "old github_downloader.c not retired"
run 05-custom-firm 5 test/proj 0 0 ok
grep -q "\[PICK\] test/proj v1" "$work/05-custom-firm.out" || fail "asset list not shown"
cmp <(python3 -c "import sys; sys.stdout.buffer.write(b'FIRM'+bytes(range(256))*40)") "$sd/luma/payloads/tool.firm" || fail "custom firm content"
run 06-custom-script-replace 5 test/proj 1 0 ok
run 07-custom-replace-again 5 test/proj 1 0 y ok
[ -f "$sd/scripts/universal/script.c" ] || fail "script.c not saved to scripts"
EXPECT=0 run 08-bad-name 5 "not a repo" ok
grep -q "owner/repo" "$work/08-bad-name.out" || fail "bad name not explained"
EXPECT=1 run 09-missing-repo 5 nobody/none ok
grep -q "Not found (404)" "$work/09-missing-repo.out" || fail "404 not explained"
EXPECT=0 run 10-cancel 5 "<cancel>"
# one-touch RefFix update script
sed -e "s|https://github.com/|http://127.0.0.1:$port/|" -e "s|#define PAYLOADS \"/luma/payloads\"|#define PAYLOADS \"$sd/luma/payloads2\"|" \
    "$root/scripts/3ds/universal/update_reffix.c" > "$work/upd.c"
grep -q "$sd/luma/payloads2" "$work/upd.c"
runupd() {
    local name="$1"; shift
    printf '%s\n' "$@" > "$sd/answers.txt"
    echo "=== $name"
    (cd "$work" && "$build/host_sim" "$sd" "$work/upd.c" "") > "$work/$name.out" 2> "$work/$name.err" || { tail -20 "$work/$name.out"; fail "$name"; }
}
runupd 11-update-fresh ok
[ -f "$sd/luma/payloads2/GodMode9_RefFix.firm" ] || fail "fresh update not saved"
rm "$sd/luma/payloads2/GodMode9_RefFix.firm"
echo old > "$sd/luma/payloads2/x_GodMode9_RefFix.firm"
echo other > "$sd/luma/payloads2/GodMode9.firm"
runupd 12-update-hotkey ok
head -c 4 "$sd/luma/payloads2/x_GodMode9_RefFix.firm" | grep -q FIRM || fail "hotkey copy not replaced"
[ ! -f "$sd/luma/payloads2/GodMode9_RefFix.firm" ] || fail "a second copy was created"
[ "$(cat "$sd/luma/payloads2/GodMode9.firm")" = "other" ] || fail "stock GodMode9 touched"
ls "$sd/luma/payloads2" | grep -q part && fail ".part left behind" || true

echo "ALL GITHUB SIM TESTS PASSED"
