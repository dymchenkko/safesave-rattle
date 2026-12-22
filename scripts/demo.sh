#!/bin/bash
# Uses safesave on real files, next to what usually goes wrong, and fails if anything isn't as promised.
# It needs sudo for one step, to make a tiny disk.
set -u
safesave=$(realpath "$1")
work=$(mktemp -d)
cd "$work" || exit 1
ok() { echo "   ✅ $*"; }
bad() { echo "   ❌ $*"; exit 1; }

echo "1. The trap: sorting a file back into itself with >"
printf 'Carol\nAlice\nBob\n' > contacts.txt
sort contacts.txt > contacts.txt
[ ! -s contacts.txt ] || bad "the shell was meant to empty it"
ok "the shell emptied contacts.txt before sort could read it: $(wc -c < contacts.txt) bytes left"

echo "2. The same with safesave"
printf 'Carol\nAlice\nBob\n' > contacts.txt
sort contacts.txt | "$safesave" contacts.txt || bad "safesave failed"
[ "$(paste -sd' ' contacts.txt)" = "Alice Bob Carol" ] || bad "contacts.txt is wrong"
ok "contacts.txt is sorted: $(paste -sd' ' contacts.txt)"
[ ! -e contacts.txt.safesave ] || bad "a leftover file"
ok "no leftover file"

echo "3. The disk fills up halfway through saving"
mkdir small
sudo mount -t tmpfs -o size=64k tmpfs small && sudo chown "$(id -u)" small || bad "could not make the small disk"
printf 'important settings\n' > small/settings.txt
printf 'important settings\n' > small/copy.txt
head -c 1000000 /dev/zero > small/copy.txt 2>/dev/null
ok "with >, copy.txt is now $(wc -c < small/copy.txt) bytes of zeros: the settings are gone"
head -c 1000000 /dev/zero | "$safesave" small/settings.txt
status=$?
[ "$status" -ne 0 ] || bad "safesave was meant to fail"
ok "safesave stopped with status $status"
[ "$(cat small/settings.txt)" = "important settings" ] || bad "settings.txt changed"
ok "settings.txt still says: $(cat small/settings.txt)"
[ ! -e small/settings.txt.safesave ] || bad "a leftover file"
ok "no leftover file, and the disk has room again"
sudo umount small

echo "4. Another save into the same file is already under way"
printf 'version 1\n' > notes.txt
printf 'the other save\n' > notes.txt.safesave
echo 'version 2' | "$safesave" notes.txt
status=$?
[ "$status" -ne 0 ] || bad "safesave was meant to refuse"
[ "$(cat notes.txt)" = "version 1" ] || bad "notes.txt changed"
[ "$(cat notes.txt.safesave)" = "the other save" ] || bad "it touched the other save's file"
ok "safesave refused (status $status), and left both files alone"

echo "5. Saving a big file"
head -c 50000000 /dev/urandom > big.bin
start=$(date +%s.%N)
"$safesave" big-copy.bin < big.bin || bad "safesave failed"
end=$(date +%s.%N)
cmp -s big.bin big-copy.bin || bad "the copy differs"
ok "50 MB saved and identical, in $(echo "$end - $start" | bc | cut -c1-4) s, sync to the disk included"

echo "6. No file named"
"$safesave" < /dev/null
status=$?
[ "$status" -eq 2 ] || bad "expected status 2"
ok "status 2"
