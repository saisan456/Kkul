#!/bin/zsh
# Runs the in-app self-test against a fresh store in /tmp and a fake AnkiConnect
# (tools/fake-anki.py) on port 18765, never the real Anki. Exit code 0 when every check passed.
set -u
# KKUL_APP tests another build (./build.sh with KKUL_APP=…) instead of ~/Applications/Kkul.app.
app=${KKUL_APP:-$HOME/Applications/Kkul.app}
# First: every older version's database in Tests/Fixtures/stores must still open (upgrade).
# A failed upgrade crashes every launch for someone updating Kkul, and a fresh store can't show it.
upgrades_ok=1
for fixture in "${0:A:h}"/../Tests/Fixtures/stores/*.store(N); do
  copy=/tmp/Kkul-upgrade.store
  rm -f $copy $copy-shm $copy-wal
  cp "$fixture" $copy
  out=$(APP_STORE=$copy $app/Contents/MacOS/Kkul --upgrade-check 2>&1 | grep -E "^UPGRADE")
  [[ -z $out ]] && out="UPGRADE FAIL ${fixture:t}: Kkul crashed opening it"
  print -r -- "$out"
  [[ $out == "UPGRADE PASS"* ]] || upgrades_ok=0
done
rm -rf ~/Library/Saved\ Application\ State/com.sai.kkul.savedState
store=/tmp/Kkul-self.store
rm -f $store $store-shm $store-wal $store-dictionaries.sqlite $store-dictionaries.sqlite-shm $store-dictionaries.sqlite-wal
rm -rf $store-pictures
rm -f /tmp/Kkul-fake-anki.json
python3 -I "${0:A:h}/fake-anki.py" 18765 /tmp/Kkul-fake-anki.json &
anki=$!
trap "kill $anki 2>/dev/null" EXIT
sleep 0.5
# Launched through LaunchServices (open -n), not by running the binary: a direct launch gets no
# window while your own Kkul runs in the menu bar with its window closed, and the test never starts.
out=/tmp/Kkul-selftest-output.txt
rm -f $out
open -n -W --stdout $out --stderr $out \
  --env APP_KIWI_MODEL="${APP_KIWI_MODEL-${0:A:h}/../Vendor/kiwi-model}" --env APP_STORE=$store \
  --env APP_ANKI_URL=http://127.0.0.1:18765 --env APP_PIXABAY_URL=http://127.0.0.1:18765/api/ --env APP_PIXABAY_KEY=testkey \
  $app --args --selftest
grep -vE "^[0-9-]+ [0-9:.]+ Kkul\[" $out
result=1
grep -q "^SELFTEST PASS" $out && result=0
if (( ! upgrades_ok )); then
  print "SELFTEST FAIL an older database didn't upgrade (see UPGRADE above)"
  exit 1
fi
exit $result
