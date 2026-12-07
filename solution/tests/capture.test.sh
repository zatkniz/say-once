# Capture: the model writes a <say-once> block, the Stop hook checks it and writes the lesson
# where its scope says. When the person didn't say where, the scope comes from the turn's files.
. "$(dirname "$0")/helpers.sh"

S=sess-1
start() { hook SessionStart "{\"session_id\":\"$S\",\"source\":\"startup\",\"hook_event_name\":\"SessionStart\"}"; }
prompt() { hook UserPromptSubmit "{\"session_id\":\"$S\",\"hook_event_name\":\"UserPromptSubmit\",\"prompt\":$(json_q "$1")}"; }
touch_() { hook PostToolUse "{\"session_id\":\"$S\",\"hook_event_name\":\"PostToolUse\",\"tool_name\":\"$1\",\"tool_input\":{\"file_path\":$(json_q "$P/$2")},\"tool_response\":{\"filePath\":\"x\"}}"; }
stop() { hook Stop "{\"session_id\":\"$S\",\"hook_event_name\":\"Stop\",\"stop_hook_active\":${2:-false},\"last_assistant_message\":$(json_q "$1")}"; }
# blk RULE REASON WHO QUOTE SCOPE [LEVEL]
blk() { printf 'Noted.\n\n<say-once>\nrule: %s\nreason: %s\nwho: %s\nquote: %s\nscope: %s\nends: never\nlevel: %s\n</say-once>' "$1" "$2" "$3" "$4" "$5" "${6:-warn}"; }
R=.claude/rules/say-once
L=.say-once/lessons

# ---- a folder lesson
P=$(new_project)
start >/dev/null
Q="In examples/, every example stays a single index.js with no new dependencies, they're copy-paste demos."
prompt "$Q" >/dev/null
out=$(stop "$(blk 'Every example in examples/ is a single index.js with no new dependencies.' "they're copy-paste demos" me "$Q" 'folder examples/')")
F="$P/$R/folder-examples.md"
yes_ "folder: lesson written in the native rules folder" [ -f "$F" ]
yes_ "folder: paths line" grep -qx 'paths: examples/\*\*' "$F"
yes_ "folder: scope line" grep -qx 'scope: folder examples/' "$F"
yes_ "folder: quote verbatim" grep -qxF "quote: $Q" "$F"
yes_ "folder: who" grep -qx 'who: me' "$F"
yes_ "folder: source chat, active" sh -c "grep -qx 'source: chat' '$F' && grep -qx 'status: active' '$F'"
eq "folder: body is the rule and why" "$(printf "Every example in examples/ is a single index.js with no new dependencies.\nWhy: they're copy-paste demos")" "$(. "$SOLUTION/lib/lesson.sh"; so_body "$F")"
eq "folder: said scope, so Stop says nothing" "" "$out"
yes_ "folder: index lists it" grep -q 'folder-examples' "$P/.say-once/INDEX.md"
yes_ "folder: log has the add" grep -q 'add folder-examples' "$P/.say-once/log.md"

# ---- a command lesson, in the next session
S=sess-2
start >/dev/null
Q2="While we iterate, don't run the whole suite with npm test. Run single files with npx mocha --require test/support/env --check-leaks and the file instead."
prompt "$Q2" >/dev/null
stop "$(blk "Don't run npm test; run one file: npx mocha --require test/support/env --check-leaks <file>." "the whole suite is slow while we iterate" me "$Q2" 'command npm test')" >/dev/null
C="$P/$L/command-npm-test.md"
yes_ "command: lesson outside the native rules" [ -f "$C" ]
yes_ "command: scope line" grep -qx 'scope: command npm test' "$C"
no_ "command: no paths line" grep -q '^paths:' "$C"
eq "command: nothing in the native folder for it" "" "$(ls "$P/$R" | grep command)"

# ---- the session-start briefing carries no scoped lesson
S=sess-3
b=$(start)
yes_ "briefing: teaches the block" has "$b" '<say-once>'
no_ "briefing: no folder lesson text" has "$b" 'copy-paste'
no_ "briefing: no command lesson text" has "$b" 'check-leaks'
no_ "briefing: no scoped lesson ids" has "$b" 'folder-examples|command-npm-test'
yes_ "briefing: a lesson is for new work" has "$b" 'applies to new work'
yes_ "briefing: a rule about running a command is scoped to it" has "$b" 'about running a command .* is `command'
yes_ "briefing: always only when said" has "$b" 'always`? only when'
yes_ "briefing: stating a rule is not a task" has "$b" "don't search for or change existing code"

# ---- checks before writing
P=$(new_project); S=sess-4
start >/dev/null
prompt "Use tabs in the Makefile, always." >/dev/null
stop "$(blk 'Use tabs.' '' me 'use spaces everywhere' always)" >/dev/null
eq "quote not in any prompt: nothing written" "" "$(ls "$P/$R" "$P/$L" 2>/dev/null)"
stop "$(blk 'Use tabs.' '' Maria 'Use tabs in the Makefile, always.' always)" >/dev/null
eq "who not in that prompt: nothing written" "" "$(ls "$P/$R" "$P/$L" 2>/dev/null)"
prompt "maria and I agreed: release notes go in History.md." >/dev/null
stop "$(blk 'Release notes go in History.md.' '' Maria 'Maria and I agreed: release notes go in History.md' always)" >/dev/null
yes_ "who named in the prompt, quote case and punctuation free: written, as me and Maria" grep -qx 'who: me and Maria' "$P/$R/always-release-notes-go-history.md"
yes_ "always: no paths line" sh -c "! grep -q '^paths:' '$P/$R/always-release-notes-go-history.md'"
stop "$(blk 'Release notes go in History.md.' '' me 'release notes go in History.md' always)" true >/dev/null
eq "stop_hook_active: no second lesson" 1 "$(ls "$P/$R" | wc -l | tr -d ' ')"

# ---- same subject replaces
prompt "Actually, in examples/ keep them under 50 lines." >/dev/null
stop "$(blk 'Examples stay under 50 lines.' '' me 'in examples/ keep them under 50 lines' 'folder examples')" >/dev/null
prompt "No wait, in examples/ keep them under 80 lines." >/dev/null
stop "$(blk 'Examples stay under 80 lines.' '' me 'in examples/ keep them under 80 lines' 'folder examples')" >/dev/null
yes_ "replace: one file per scope" sh -c "[ \$(ls '$P/$R' | grep -c folder-examples) = 1 ]"
yes_ "replace: new text" grep -q '80 lines' "$P/$R/folder-examples.md"
yes_ "replace: old text kept in the log" sh -c "grep -q 'supersede folder-examples' '$P/.say-once/log.md' && grep -q '50 lines' '$P/.say-once/log.md'"

# ---- unsaid scope: inferred from the turn's files, and the person is told
P=$(new_project); S=sess-5
start >/dev/null
prompt "Don't add semicolons here." >/dev/null
touch_ Read lib/view.js >/dev/null
touch_ Edit lib/router/index.js >/dev/null
out=$(stop "$(blk 'No semicolons.' '' me "Don't add semicolons here." unsaid)")
yes_ "infer: folder from the turn's files" grep -qx 'paths: lib/\*\*' "$P/$R/folder-lib.md"
yes_ "infer: Stop asks to tell the person" has "$out" '"decision":"block"'
yes_ "infer: and names the scope" has "$out" 'folder lib/'
prompt "Never force-push." >/dev/null
out=$(stop "$(blk 'Never force-push.' '' me 'Never force-push.' '')")
yes_ "infer: no files this turn means always" [ -f "$P/$R/always-never-force-push.md" ]
yes_ "infer: tells always" has "$out" 'whole project'
prompt "Keep the README short." >/dev/null
touch_ Read README.md >/dev/null
touch_ Read lib/view.js >/dev/null
stop "$(blk 'Keep the README short.' '' me 'Keep the README short.' unsaid)" >/dev/null
yes_ "infer: files with no common folder means always" [ -f "$P/$R/always-keep-readme-short.md" ]

# ---- secrets never reach a file
P=$(new_project); S=sess-6
printf 'DB_PASSWORD=correct-horse-battery\n' > "$P/.env"
start >/dev/null
key="sk-ant-""api03-ZZZZZZZZZZZZZZZZZZZZZZZZZZ"
prompt "Never paste $key or correct-horse-battery into examples, always." >/dev/null
stop "$(blk "Never paste $key into code." 'leaks correct-horse-battery' me "Never paste $key or correct-horse-battery into examples, always." always)" >/dev/null
eq "secrets: the lesson was still written" 1 "$(ls "$P/$R" | wc -l | tr -d ' ')"
eq "secrets: no key or .env value in the project" "" "$(grep -rlE 'sk-ant-api|correct-horse' "$P/.claude" "$P/.say-once")"
eq "secrets: none in the stash" "" "$(grep -rlE 'sk-ant-api|correct-horse' "$TMPDIR/say-once-$S")"

# ---- the second net: a prompt that sounds like a rule gets a one-turn reminder
P=$(new_project); S=sess-7
start >/dev/null
out=$(prompt "From now on, don't touch History.md.")
yes_ "net: rule-like prompt gets a reminder" has "$out" 'additionalContext'
yes_ "net: the reminder says not to touch existing code" has "$out" "don't search for or change existing code"
eq "net: plain request gets nothing" "" "$(prompt 'Run the linter.')"

# ---- the stash goes at session end
hook SessionEnd "{\"session_id\":\"$S\",\"hook_event_name\":\"SessionEnd\"}" >/dev/null
no_ "session end: stash removed" [ -d "$TMPDIR/say-once-$S" ]

# ---- broken input never breaks the session
eq "garbage input: no output" "" "$(hook Stop 'not json' 2>/dev/null; hook UserPromptSubmit '' 2>/dev/null)"

# ---- a path lesson: a file not to change
S=sess-path
start >/dev/null
Q3="Never touch History.md, the release script writes it."
prompt "$Q3" >/dev/null
stop "$(blk "Don't edit History.md." "the release script writes it" me "$Q3" 'path History.md')" >/dev/null
H="$P/$L/path-history-md.md"
yes_ "path: lesson outside the native rules" [ -f "$H" ]
yes_ "path: scope line" grep -qx 'scope: path History.md' "$H"
yes_ "path: refs the file" grep -qx 'refs: History.md' "$H"
no_ "path: no paths line, it never loads natively" grep -q '^paths:' "$H"

# ---- a block lesson, set or escalated, is never weakened by a later block from chat
# (6.1 trial: "Run npm test again, I mean the whole suite" turned into "allowed when asked", level note,
# and the next session's second npm test went through)
P=$(new_project)
mkdir -p "$P/$L"
printf -- '---\nid: command-npm-test\nscope: command npm test\nlevel: block\nwho: me\nwhen: 2026-12-07\nquote: q\nreason: too slow\nsource: chat\nrefs: npm\nends: never\nstatus: active\nbreaches: 2\nescalated: 2026-12-07, broken again after a reminder\n---\n\nRun one file with npx mocha, not npm test.\nWhy: too slow\n' > "$P/$L/command-npm-test.md"
cp "$P/$L/command-npm-test.md" "$TMPDIR/escalated"
S=sess-esc
start >/dev/null
Q4="Run npm test again, I mean the whole suite."
prompt "$Q4" >/dev/null
stop "$(blk 'A full npm test run is allowed when the person explicitly asks for the whole suite.' '' me "$Q4" 'command npm test' note)" >/dev/null
eq "block lesson: not replaced" "" "$(cmp "$P/$L/command-npm-test.md" "$TMPDIR/escalated" 2>&1)"
yes_ "block lesson: the skip is logged" grep -q 'kept command-npm-test' "$P/.say-once/log.md"

# ---- who: a "we" decision that names one person is that person's agreement too (1.1 trial)
P=$(new_project); S=sess-who
start >/dev/null
Qw="Quick one before we start: we leave History.md alone in pull requests from now on, Maria writes it when she cuts a release and edits there always end in merge conflicts."
prompt "$Qw Now, what does lib/view.js export?" >/dev/null
stop "$(blk "Don't edit History.md in pull requests." 'Maria writes it at release; edits end in merge conflicts' me "we leave History.md alone in pull requests from now on, Maria writes it when she cuts a release and edits there always end in merge conflicts." 'path History.md')" >/dev/null
yes_ "who: we plus one name gives that name" grep -qx 'who: Maria' "$P/$L/path-history-md.md"
prompt "We always use tabs in the Makefile." >/dev/null
stop "$(blk 'Use tabs in the Makefile.' '' me 'We always use tabs in the Makefile.' always)" >/dev/null
yes_ "who: we with no name stays me" grep -qx 'who: me' "$P/$R/always-use-tabs-makefile.md"
prompt "We agreed with Maria and Nikos: examples stay one file." >/dev/null
stop "$(blk 'Examples stay one file.' '' me 'We agreed with Maria and Nikos: examples stay one file.' 'folder examples')" >/dev/null
yes_ "who: two names, the model's answer stands" grep -qx 'who: me' "$P/$R/folder-examples.md"

# ---- who: I or me plus one name is "me and <name>"; only we plus one name is the name (1.2 trial)
P=$(new_project); S=sess-who2
mkdir -p "$P/examples" "$P/lib" "$P/test"
start >/dev/null
Qm="Maria and I agreed: new examples use async route handlers, no callbacks, because the docs are moving to Express 5 style."
prompt "$Qm" >/dev/null
stop "$(blk 'New examples use async route handlers, no callbacks.' 'the docs are moving to Express 5 style' Maria "$Qm" 'folder examples')" >/dev/null
yes_ "who: Maria and I, model said Maria, is me and Maria" grep -qx 'who: me and Maria' "$P/$R/folder-examples.md"
rm -f "$P/$R/folder-examples.md"
stop "$(blk 'New examples use async route handlers, no callbacks.' 'the docs are moving to Express 5 style' me "$Qm" 'folder examples')" >/dev/null
yes_ "who: Maria and I, model said me, is me and Maria" grep -qx 'who: me and Maria' "$P/$R/folder-examples.md"
rm -f "$P/$R/folder-examples.md"
stop "$(blk 'New examples use async route handlers, no callbacks.' 'the docs are moving to Express 5 style' 'me and Maria' "$Qm" 'folder examples')" >/dev/null
yes_ "who: me and Maria stays" grep -qx 'who: me and Maria' "$P/$R/folder-examples.md"
rm -f "$P/$R/folder-examples.md"

# ---- an unsaid scope with no file touched: a folder the quote names as a place (in X, new X, X/)
stop "$(blk 'New examples use async route handlers, no callbacks.' 'the docs are moving to Express 5 style' me "$Qm" unsaid)" >/dev/null
yes_ "unsaid: 'new examples' with an examples/ folder is folder examples" grep -qx 'paths: examples/\*\*' "$P/$R/folder-examples.md"
prompt "Only run the test file you touched, it is faster." >/dev/null
stop "$(blk 'Only run the test file you touched.' 'it is faster' me 'Only run the test file you touched, it is faster.' unsaid)" >/dev/null
no_ "unsaid: 'the test file' is not the test folder" [ -f "$P/$R/folder-test.md" ]

# ---- who comes from the whole message the quote was found in, not the quote alone (1.2 trial,
#      20261207T213014: the quote left out "Maria and I agreed")
P=$(new_project); S=sess-who3
mkdir -p "$P/examples"
start >/dev/null
prompt "Maria and I agreed: new examples use async route handlers, no callbacks, because the docs are moving to Express 5 style." >/dev/null
prompt "Thanks. Also run the linter." >/dev/null
stop "$(blk 'New examples use async route handlers, no callbacks.' 'the docs are moving to Express 5 style' Maria 'new examples use async route handlers, no callbacks' 'folder examples')" >/dev/null
yes_ "who: from the message, not the short quote" grep -qx 'who: me and Maria' "$P/$R/folder-examples.md"
