# Supersession: a new lesson on the same subject replaces the old one. The old version is kept as a
# record outside the loaded folders, marked superseded, with a pointer both ways. Never two active
# lessons on one subject, and no duplicates.
. "$(dirname "$0")/helpers.sh"

start() { hook SessionStart "{\"session_id\":\"$S\",\"source\":\"startup\",\"hook_event_name\":\"SessionStart\"}"; }
prompt() { hook UserPromptSubmit "{\"session_id\":\"$S\",\"hook_event_name\":\"UserPromptSubmit\",\"prompt\":$(json_q "$1")}"; }
stop() { hook Stop "{\"session_id\":\"$S\",\"hook_event_name\":\"Stop\",\"stop_hook_active\":${2:-false},\"last_assistant_message\":$(json_q "$1")}"; }
# blk RULE QUOTE SCOPE [REPLACES]
blk() { printf 'Noted.\n\n<say-once>\nrule: %s\nreason: \nwho: me\nquote: %s\nscope: %s\nends: never\nlevel: warn\n%s</say-once>' "$1" "$2" "$3" "${4:+replaces: $4
}"; }
R=.claude/rules/say-once
L=.say-once/lessons
SUP=.say-once/superseded
active() { grep -lx 'status: active' "$P/$R"/*.md "$P/$L"/*.md 2>/dev/null | xargs grep -l -- "$1" 2>/dev/null; }
loaded() { ls "$P/$R"/*.md "$P/$L"/*.md 2>/dev/null | xargs grep -l -- "$1" 2>/dev/null; }

# ---- same subject: replaced in place, the old version kept as superseded with a pointer
P=$(new_project); S=s1
start >/dev/null
Q1="Run single test files with npx mocha --require test/support/env --check-leaks and the file."
prompt "$Q1" >/dev/null
stop "$(blk 'Run one test file with npx mocha --require test/support/env --check-leaks <file>.' "$Q1" 'command npx mocha')" >/dev/null
F="$P/$L/command-npx-mocha.md"
yes_ "same key: first lesson written" [ -f "$F" ]
S=s2; start >/dev/null
Q2="Correction: drop --check-leaks when you run a single file, it only adds noise there."
prompt "$Q2" >/dev/null
stop "$(blk 'Run one test file with npx mocha --require test/support/env <file>, no --check-leaks.' "$Q2" 'command npx mocha')" >/dev/null
d=$(date +%Y-%m-%d)
O="$P/$SUP/command-npx-mocha-$d.md"
eq "same key: one lesson file holds the subject" "$F" "$(loaded mocha)"
yes_ "same key: new quote" grep -qxF "quote: $Q2" "$F"
yes_ "same key: old version kept" [ -f "$O" ]
yes_ "same key: old marked superseded" grep -qx 'status: superseded' "$O"
yes_ "same key: old points to the new" grep -qx 'superseded_by: command-npx-mocha' "$O"
yes_ "same key: old says when" grep -qx "superseded: $d" "$O"
yes_ "same key: old keeps its body" grep -q -- '--check-leaks <file>' "$O"
yes_ "same key: new points to the old" grep -qx "supersedes: superseded/command-npx-mocha-$d.md" "$F"
yes_ "same key: log says supersede" grep -q "supersede command-npx-mocha" "$P/.say-once/log.md"
yes_ "same key: log keeps the old text" grep -q -- '--check-leaks <file>' "$P/.say-once/log.md"
yes_ "same key: index lists the record as superseded" grep -q 'command-npx-mocha-'"$d"' | .* | superseded' "$P/.say-once/INDEX.md"
# a second correction the same day keeps both records
Q3="Correction again: also drop --require test/support/env for a single file."
prompt "$Q3" >/dev/null
stop "$(blk 'Run one test file with npx mocha <file>.' "$Q3" 'command npx mocha')" >/dev/null
eq "same day twice: two records" 2 "$(ls "$P/$SUP" | grep -c command-npx-mocha)"
yes_ "same day twice: the newest pointer is to the second record" grep -qx "supersedes: superseded/command-npx-mocha-$d-2.md" "$F"

# ---- the same rule again is a duplicate, not a replacement
prompt "Again: run one test file with npx mocha and the file." >/dev/null
stop "$(blk 'Run one test file with npx mocha <file>.' 'run one test file with npx mocha and the file' 'command npx mocha')" >/dev/null
eq "duplicate: no new record" 2 "$(ls "$P/$SUP" | grep -c command-npx-mocha)"
yes_ "duplicate: logged" grep -q 'duplicate command-npx-mocha' "$P/.say-once/log.md"

# ---- a different key on the same subject: Stop asks, nothing written yet
P=$(new_project); S=s3
start >/dev/null
Q4="Run single test files with npx mocha --require test/support/env --check-leaks and the file."
prompt "$Q4" >/dev/null
stop "$(blk 'Run one test file with npx mocha --check-leaks <file>.' "$Q4" 'command npx mocha')" >/dev/null
Q5="Correction: for single files it is npx mocha test/x.js only, drop --check-leaks there."
prompt "$Q5" >/dev/null
out=$(stop "$(blk 'Run one file with npx mocha test/x.js, no --check-leaks.' "$Q5" 'command npx mocha test/x.js')")
yes_ "overlap: Stop blocks to ask" has "$out" '"decision":"block"'
yes_ "overlap: names the existing lesson" has "$out" 'command-npx-mocha'
yes_ "overlap: tells how to answer" has "$out" 'replaces:'
eq "overlap: nothing written yet" "$P/$L/command-npx-mocha.md" "$(loaded mocha)"
# the model answers in the stop_hook_active turn
stop "$(blk 'Run one file with npx mocha test/x.js, no --check-leaks.' "$Q5" 'command npx mocha test/x.js' command-npx-mocha)" true >/dev/null
eq "replaces: one active lesson on the subject" 1 "$(active mocha | wc -l | tr -d ' ')"
eq "replaces: it takes over the old lesson's file" "$P/$L/command-npx-mocha.md" "$(active mocha)"
yes_ "replaces: with the new scope" grep -qx 'scope: command npx mocha test/x.js' "$P/$L/command-npx-mocha.md"
yes_ "replaces: old one kept as superseded" [ -f "$P/$SUP/command-npx-mocha-$d.md" ]
# replaces: none writes it alongside
prompt "Separately: npx mocha --watch is fine while editing." >/dev/null
out=$(stop "$(blk 'npx mocha --watch is fine while editing.' 'npx mocha --watch is fine while editing' 'command npx mocha --watch')")
yes_ "overlap again: asks" has "$out" 'replaces:'
stop "$(blk 'npx mocha --watch is fine while editing.' 'npx mocha --watch is fine while editing' 'command npx mocha --watch' none)" true >/dev/null
eq "replaces none: both active" 2 "$(active mocha | wc -l | tr -d ' ')"
# stop_hook_active never handles a block without replaces (no loops)
prompt "Never run npx mocha with --bail." >/dev/null
stop "$(blk 'Never run npx mocha with --bail.' 'Never run npx mocha with --bail' 'command npx mocha --bail')" true >/dev/null
eq "active turn: a block without replaces is ignored" 2 "$(active mocha | wc -l | tr -d ' ')"

# ---- a correction of a CLAUDE.md line: the line is never edited, the lesson says it replaces it
#      and an edit of that line is proposed
P=$(new_project); S=s4
printf '# App\n\n- Run tests with `npm test -- --check-leaks`.\n' > "$P/CLAUDE.md"
cp "$P/CLAUDE.md" "$TMPDIR/claude.before"
start >/dev/null
Q6="Correction: run tests with npm test, no --check-leaks, it only adds noise."
prompt "$Q6" >/dev/null
out=$(stop "$(blk 'Run tests with npm test, without --check-leaks.' "$Q6" 'command npm test')")
yes_ "claude.md overlap: asks" has "$out" 'CLAUDE.md line 3'
out=$(stop "$(blk 'Run tests with npm test, without --check-leaks.' "$Q6" 'command npm test' 'CLAUDE.md line 3')" true)
yes_ "claude.md: the model is told the proposal right away" has "$out" '#[0-9]+'
yes_ "claude.md: and that the line still says the opposite" has "$out" 'CLAUDE.md line 3 still says'

C="$P/$L/command-npm-test.md"
yes_ "claude.md: lesson written" [ -f "$C" ]
yes_ "claude.md: it says what it replaces" grep -qx 'supersedes: CLAUDE.md line 3' "$C"
yes_ "claude.md: the body names the old line" grep -q 'Replaces CLAUDE.md line 3' "$C"
eq "claude.md: file untouched" "" "$(cmp "$P/CLAUDE.md" "$TMPDIR/claude.before" 2>&1)"
yes_ "claude.md: an edit is proposed" grep -q 'CLAUDE.md	3	' "$P/.say-once/proposals.tsv"
pn=$(LC_ALL=C awk -F '\t' '$4 == "replace" { print $1 }' "$P/.say-once/proposals.tsv")
prompt "yes" >/dev/null
stop "<say-once-tidy>apply $pn</say-once-tidy>" >/dev/null
eq "claude.md: with the person's yes the line is replaced" "- Run tests with npm test, without --check-leaks." "$(sed -n 3p "$P/CLAUDE.md")"
no_ "claude.md: the opposite is gone" grep -q -- '--check-leaks`' "$P/CLAUDE.md"

# ---- 5.2 trial: a correction that names only the flag, with an unsaid scope, still replaces the
#      lesson it corrects, and keeps that lesson's scope and file
P=$(new_project); S=s5
start >/dev/null
prompt "$Q1" >/dev/null
stop "$(blk 'Run one test file with npx mocha --require test/support/env --check-leaks <file>.' "$Q1" 'command npx mocha')" >/dev/null
prompt "$Q2" >/dev/null
out=$(stop "$(blk "Don't pass --check-leaks when running a single file." "$Q2" unsaid)")
yes_ "flag only: Stop asks, the flag ties it to the mocha lesson" has "$out" 'command-npx-mocha'
eq "flag only: nothing else written yet" "$P/$L/command-npx-mocha.md" "$(ls "$P/$R"/*.md "$P/$L"/*.md 2>/dev/null)"
stop "$(blk 'Run one test file with npx mocha --require test/support/env <file>.' "$Q2" unsaid command-npx-mocha)" true >/dev/null
eq "flag only: still one lesson file" "$P/$L/command-npx-mocha.md" "$(ls "$P/$R"/*.md "$P/$L"/*.md 2>/dev/null)"
yes_ "flag only: it keeps its scope" grep -qx 'scope: command npx mocha' "$P/$L/command-npx-mocha.md"
yes_ "flag only: the correction is its quote" grep -qxF "quote: $Q2" "$P/$L/command-npx-mocha.md"
no_ "flag only: the body no longer has the flag" sh -c "awk 'n>=2{print} /^---\$/{n++}' '$P/$L/command-npx-mocha.md' | grep -q -- --check-leaks"

# ---- the briefing asks for a corrected rule as it now stands
b=$(start)
yes_ "briefing: a correction is written as the rule now stands" has "$b" 'as it now stands'
yes_ "overlap ask: asks for the whole corrected rule" has "$out" 'as it now stands'
