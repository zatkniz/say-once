# The instruction-file audit: at session start say-once reads every CLAUDE.md and .claude/rules file
# and proposes edits for repeated lines, contradictions, dead commands and paths, a rule in a folder
# it doesn't belong to, and a file grown long. It never edits on its own, says each finding once, and
# is silent when there is nothing new. The person accepts or rejects by number.
. "$(dirname "$0")/helpers.sh"

start() { hook SessionStart "{\"session_id\":\"$S\",\"source\":\"startup\",\"hook_event_name\":\"SessionStart\"}"; }
prompt() { hook UserPromptSubmit "{\"session_id\":\"$S\",\"hook_event_name\":\"UserPromptSubmit\",\"prompt\":$(json_q "$1")}"; }
stop() { hook Stop "{\"session_id\":\"$S\",\"hook_event_name\":\"Stop\",\"stop_hook_active\":false,\"last_assistant_message\":$(json_q "$1")}"; }
tidy() { (cd "$P" && /bin/bash "$SOLUTION/hooks/say-once-tidy" "$P" "$@"); }
PR=.say-once/proposals.tsv
row() { LC_ALL=C awk -F '\t' -v k="$1" -v t="$2" '$4 == k && index($5, t) { print $1; exit }' "$P/$PR"; }

P=$(new_project)
cat > "$P/package.json" <<'J'
{
  "name": "app",
  "scripts": {
    "lint": "eslint .",
    "test": "mocha"
  }
}
J
mkdir -p "$P/test/support" "$P/lib"
touch "$P/test/support/env.js" "$P/History.md"
cat > "$P/CLAUDE.md" <<'M'
# Express

Tests use mocha; `npm test` runs the whole suite.
Lint with `npm run lint`.

- Always run the full test suite before committing.
- Never edit History.md in a pull request.
- Only run the test file you touched, the full suite is too slow.
- Run `npm run test-unit` before pushing.
- never edit History.md in a pull request
- Load env from `test/support/env.js` and fixtures from `test/fixtures/data.json`.
M
cat > "$P/lib/CLAUDE.md" <<'M'
- Keep `test/support/env.js` free of network calls.
- Use small modules here.
M
cp "$P/CLAUDE.md" "$TMPDIR/before"
S=a1; b=$(start)
eq "audit: CLAUDE.md never written by the audit" "" "$(cmp "$P/CLAUDE.md" "$TMPDIR/before" 2>&1)"
yes_ "duplicate: found" has "$b" 'repeat'
yes_ "duplicate: the later line is proposed for removal" sh -c "[ -n \"\$(LC_ALL=C awk -F '\t' '\$4 == \"duplicate\" && \$3 == 10' '$P/$PR')\" ]"
yes_ "contradiction: named" has "$b" 'contradict'
yes_ "contradiction: both lines" sh -c "printf '%s' \"\$1\" | grep -q 'full test suite before committing' && printf '%s' \"\$1\" | grep -q 'test file you touched'" _ "$b"
yes_ "contradiction: one proposal for the pair" sh -c "[ \$(grep -c '	contradict	' '$P/$PR') = 1 ]"
yes_ "contradiction: asks which to keep" has "$b" 'which .* keep'
no_ "contradiction: never proposes removing both" has "$b" 'remove CLAUDE.md line 6'
# a contradiction is settled by keeping one line: the other goes, never both
P0=$P; P=$(new_project)
printf -- '- Always run the full test suite before committing.\n- Only run the test file you touched, the full suite is too slow.\n' > "$P/CLAUDE.md"
S=k1; start >/dev/null
k=$(row contradict 'full test suite')
out=$(tidy apply "$k")
yes_ "keep: without a choice nothing is removed" has "$out" 'which line to keep'
eq "keep: file unchanged without a choice" 2 "$(grep -c . "$P/CLAUDE.md")"
tidy apply "$k" keep 2 >/dev/null
eq "keep: only the kept line is left" "- Only run the test file you touched, the full suite is too slow." "$(cat "$P/CLAUDE.md")"
# in chat: a plain yes is not a choice for a contradiction
P=$(new_project)
printf -- '- Always run the full test suite before committing.\n- Only run the test file you touched, the full suite is too slow.\n' > "$P/CLAUDE.md"
S=k2; start >/dev/null
k=$(row contradict 'full test suite')
prompt "yes" >/dev/null
out=$(stop "<say-once-tidy>apply $k keep 1</say-once-tidy>")
eq "keep chat: a plain yes does not pick a line" 2 "$(grep -c . "$P/CLAUDE.md")"
yes_ "keep chat: the model is told to ask" has "$out" 'which'
prompt "keep the full suite one" >/dev/null
stop "<say-once-tidy>apply $k keep 1</say-once-tidy>" >/dev/null
eq "keep chat: the person's choice is applied" "- Always run the full test suite before committing." "$(cat "$P/CLAUDE.md")"
P=$P0
yes_ "dead command: test-unit flagged" sh -c "grep '	dead	' '$P/$PR' | grep -q test-unit"
no_ "dead command: lint is not" sh -c "grep '	dead	' '$P/$PR' | grep -q 'npm run lint'"
yes_ "dead path: test/fixtures/data.json flagged" sh -c "grep '	deadpath	' '$P/$PR' | grep -q fixtures"
no_ "dead path: env.js is not" sh -c "LC_ALL=C awk -F '\t' '\$4 == \"deadpath\" { print \$9 }' '$P/$PR' | grep -q 'env.js'"
yes_ "misplaced: a lib/ rule about test/ is flagged" sh -c "grep '	misplaced	' '$P/$PR' | grep -q 'lib/CLAUDE.md'"
no_ "misplaced: a lib/ rule about lib/ is not" sh -c "grep '	misplaced	' '$P/$PR' | grep -q 'small modules'"
no_ "pointer: not proposed while say-once holds nothing" grep -q '	pointer	' "$P/$PR"
yes_ "proposals are numbered in the briefing" has "$b" '#[0-9]'
yes_ "briefing: tells how to accept" has "$b" 'say-once-tidy'
no_ "log: the audit is not adoption" grep -qi adopt "$P/.say-once/log.md"

S=a2; b=$(start)
no_ "once: nothing new, nothing said" has "$b" 'contradict|repeat|test-unit'
n=$(grep -c . "$P/$PR")
S=a3; start >/dev/null
eq "once: no proposal made twice" "$n" "$(grep -c . "$P/$PR")"

# ---- long file
P2=$P; P=$(new_project)
{ echo '# Big'; i=0; while [ $i -lt 210 ]; do echo "Line $i about the project."; i=$((i + 1)); done; } > "$P/CLAUDE.md"
S=a4; b=$(start)
yes_ "long: a file over 200 lines is named" has "$b" 'CLAUDE.md has 211 lines'
P=$P2

# ---- accept and reject with the command
d=$(row duplicate 'never edit History.md')
out=$(tidy apply "$d")
yes_ "apply: says what changed" has "$out" 'removed'
eq "apply: the duplicate line is gone, nothing else" "$(sed '10d' "$TMPDIR/before")" "$(cat "$P/CLAUDE.md")"
yes_ "apply: marked applied" sh -c "LC_ALL=C awk -F '\t' -v n=$d '\$1 == n' '$P/$PR' | grep -q '	applied	'"
yes_ "apply: logged" grep -q "apply #$d" "$P/.say-once/log.md"
out=$(tidy apply "$d")
yes_ "apply twice: refused" has "$out" 'already'
c=$(row contradict 'full test suite')
tidy reject "$c" >/dev/null
yes_ "reject: marked" sh -c "LC_ALL=C awk -F '\t' -v n=$c '\$1 == n' '$P/$PR' | grep -q '	rejected	'"
eq "reject: file unchanged" "$(sed '10d' "$TMPDIR/before")" "$(cat "$P/CLAUDE.md")"
# the line moved since the proposal (line 9 is now 8 after the delete above? no: dead line is 9, before 10): found by its text
k=$(row deadpath 'fixtures')
tidy apply "$k" >/dev/null
no_ "apply: a line found by its text after earlier edits" grep -q fixtures "$P/CLAUDE.md"
out=$(tidy list)
yes_ "list: shows open proposals" has "$out" 'test-unit'
no_ "list: not the applied ones" has "$out" 'fixtures'

# ---- accept in chat: the model asks for it, the person's words decide
t=$(row dead 'test-unit')
S=a5; start >/dev/null
prompt "yes, drop #$t" >/dev/null
out=$(stop "Done.
<say-once-tidy>apply $t</say-once-tidy>")
no_ "chat apply: the dead line is gone" grep -q test-unit "$P/CLAUDE.md"
yes_ "chat apply: the model is told" has "$out" 'removed'
m=$(row misplaced 'network calls')
prompt "what else is there?" >/dev/null
stop "<say-once-tidy>apply $m</say-once-tidy>" >/dev/null
yes_ "chat apply: refused when the person didn't say so" grep -q 'network calls' "$P/lib/CLAUDE.md"
prompt "ok, apply $m" >/dev/null
stop "<say-once-tidy>apply $m</say-once-tidy>" >/dev/null
no_ "misplaced apply: gone from lib/CLAUDE.md" grep -q 'network calls' "$P/lib/CLAUDE.md"
yes_ "misplaced apply: added to CLAUDE.md" grep -q 'network calls' "$P/CLAUDE.md"

# ---- a plain yes or "apply all" after the list means every number the model lists
P0=$P; P=$(new_project)
printf '{ "scripts": { "test": "mocha" } }\n' > "$P/package.json"
printf -- '- Run `npm run test-unit` before pushing.\n- Keep each example in examples/ to a single index.js.\n- keep each example in examples/ to a single index.js\n- Use small modules.\n' > "$P/CLAUDE.md"
S=y1; start >/dev/null
a=$(row dead 'test-unit'); b2=$(row duplicate 'keep each')
prompt "yes" >/dev/null
out=$(stop "<say-once-tidy>apply $a $b2</say-once-tidy>")
eq "plain yes: both applied" "$(printf -- '- Keep each example in examples/ to a single index.js.\n- Use small modules.')" "$(cat "$P/CLAUDE.md")"
P=$(new_project)
printf '{ "scripts": { "test": "mocha" } }\n' > "$P/package.json"
printf -- '- Run `npm run test-unit` before pushing.\n- Keep each example in examples/ to a single index.js.\n- keep each example in examples/ to a single index.js\n' > "$P/CLAUDE.md"
S=y2; start >/dev/null
a=$(row dead 'test-unit'); b2=$(row duplicate 'keep each')
prompt "apply all of them" >/dev/null
stop "<say-once-tidy>apply $a $b2</say-once-tidy>" >/dev/null
eq "apply all: both applied" "- Keep each example in examples/ to a single index.js." "$(cat "$P/CLAUDE.md")"
P=$(new_project)
printf '{ "scripts": { "test": "mocha" } }\n' > "$P/package.json"
printf -- '- Run `npm run test-unit` before pushing.\n' > "$P/CLAUDE.md"
S=y3; start >/dev/null
a=$(row dead 'test-unit')
prompt "what does that mean?" >/dev/null
stop "<say-once-tidy>apply $a</say-once-tidy>" >/dev/null
eq "no assent: nothing applied" 1 "$(grep -c test-unit "$P/CLAUDE.md")"
prompt "no, leave it" >/dev/null
stop "<say-once-tidy>apply $a</say-once-tidy>" >/dev/null
eq "a no never applies" 1 "$(grep -c test-unit "$P/CLAUDE.md")"
stop "<say-once-tidy>reject $a</say-once-tidy>" >/dev/null
yes_ "a no rejects" sh -c "LC_ALL=C awk -F '\t' -v n=$a '\$1 == n' '$P/$PR' | grep -q '	rejected	'"
P=$P0

# ---- the pointer line: proposed once say-once holds a lesson
mkdir -p "$P/.say-once/lessons"
printf -- '---\nid: command-npx-mocha\nscope: command npx mocha\nlevel: note\nwho: me\nwhen: 2026-12-07\nquote: q\nreason: not stated\nsource: chat\nrefs: \nends: never\nstatus: active\n---\n\nRun npx mocha with the file.\n' > "$P/.say-once/lessons/command-npx-mocha.md"
S=a6; b=$(start)
yes_ "pointer: proposed" grep -q '	pointer	' "$P/$PR"
p=$(LC_ALL=C awk -F '\t' '$4 == "pointer" { print $1 }' "$P/$PR")
tidy apply "$p" >/dev/null
eq "pointer: one line, nothing copied in" 1 "$(grep -c 'say-once' "$P/CLAUDE.md")"
yes_ "pointer: says where the memory lives" grep -q '\.say-once/' "$P/CLAUDE.md"
no_ "pointer: no lesson text in CLAUDE.md" grep -q 'npx mocha' "$P/CLAUDE.md"

# ---- retirement accepted: the lesson leaves the loaded folders, history kept
printf '%s\tx\n' 2026-01-01 > "$P/.say-once/sessions.tsv"
printf '%s\tretire\t\n' >/dev/null
printf '99\t.say-once/lessons/command-npx-mocha.md\t\tretire\tRun npx mocha with the file.\t\tnew\t2026-12-07\tnever used\n' >> "$P/$PR"
tidy apply 99 >/dev/null
no_ "retire: gone from the lesson folder" [ -f "$P/.say-once/lessons/command-npx-mocha.md" ]
yes_ "retire: kept as retired" grep -qx 'status: retired' "$P/.say-once/retired/command-npx-mocha.md"
