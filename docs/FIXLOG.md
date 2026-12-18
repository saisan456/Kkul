# Fix log

## Blank window with the Get Started panel (2026-11-20)
Symptom: with the first-run panel above the Mine page's text editor, the whole window drew blank, sidebar included, with nothing logged.
Cause: a step's description used `.fixedSize(horizontal: false, vertical: true)` inside an HStack with a Spacer, above a TextEditor that takes all remaining height. The layout never settled.
Fix: removed `fixedSize`; the text wraps in its VStack on its own.
Rule: never put `fixedSize(horizontal: false, vertical: true)` in a row that shares a VStack with a TextEditor or List; snapshot every new panel before committing.

## "Database is locked" when importing several dictionaries (2026-11-20)
Symptom: importing three zips at once failed two of them with "database is locked".
Cause: each import held SQLite's write lock for its whole transaction (up to 7 s) and the busy timeout was 5 s.
Fix: imports run one after another (each waits for the previous task); the busy timeout is 120 s.
Rule: one writer at a time for the dictionary database; queue long writes instead of racing them.

## Touching ~/Documents at launch (2026-11-20)
Symptom: a "Kkul would like to access files in your Documents folder" prompt could appear on first launch, unasked.
Cause: the Yomichan folder's existence was checked when the first-run panel drew.
Fix: the folder is only checked when Import from Yomichan Folder is clicked.
Rule: touch protected folders (Documents, Desktop, Downloads) only from an action the user just took.
