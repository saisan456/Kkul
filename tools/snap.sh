#!/bin/zsh
# Snapshots of every page in light and dark, with seed data, on a fresh test store.
# Usage: tools/snap.sh            all pages
#        APP_SNAPSHOT_PAGES=all,settings tools/snap.sh
#        tools/snap.sh -AppleShowScrollBars Always     see the scroll bars as people with a mouse see them
#        KKUL_APP=/path/Kkul.app KKUL_SHOTS=/tmp/other-shots tools/snap.sh    another build, other folder
set -u
app=${KKUL_APP:-$HOME/Applications/Kkul.app}/Contents/MacOS/Kkul
store=${KKUL_STORE:-/tmp/Kkul-test.store}
shots=${KKUL_SHOTS:-/tmp/Kkul-shots}
# A crashed run leaves saved window state, and the next launch would wait on a "reopen windows?" alert.
rm -rf ~/Library/Saved\ Application\ State/com.sai.kkul.savedState
# Seed data only fills an empty store, so start from nothing.
rm -f $store $store-shm $store-wal $store-dictionaries.sqlite $store-dictionaries.sqlite-shm $store-dictionaries.sqlite-wal
rm -rf $store-pictures
rm -rf $shots
# A fake AnkiConnect, so the toolbar shows "Connected to Anki" without touching the real Anki,
# with a few Kkul cards for the Review tab.
python3 -I "${0:A:h}/fake-anki.py" 18766 --review-sample &
anki=$!
trap "kill $anki 2>/dev/null" EXIT
sleep 0.5
APP_KIWI_MODEL="${0:A:h}/../Vendor/kiwi-model" APP_STORE=$store APP_SEED=1 APP_SNAPSHOT=$shots APP_ANKI_URL=http://127.0.0.1:18766 APP_PIXABAY_URL=http://127.0.0.1:18766/api/ APP_PIXABAY_KEY=testkey $app "$@"
