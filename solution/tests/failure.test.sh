# Failure lessons: a failed shell call becomes a lesson only when the call was wrong, not the code.
# Kept: a different call of the same tool works in the same turn with no edit in between, or the
# person explains it next. Never kept from pairing: output that points at the project's own code.
. "$(dirname "$0")/helpers.sh"

start() { hook SessionStart "{\"session_id\":\"$S\",\"source\":\"startup\",\"hook_event_name\":\"SessionStart\"}"; }
prompt() { hook UserPromptSubmit "{\"session_id\":\"$S\",\"hook_event_name\":\"UserPromptSubmit\",\"prompt\":$(json_q "$1")}"; }
fail() { hook PostToolUseFailure "{\"session_id\":\"$S\",\"hook_event_name\":\"PostToolUseFailure\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":$(json_q "$1"),\"description\":\"x\"},\"tool_use_id\":\"t\",\"error\":$(json_q "$2"),\"is_interrupt\":${3:-false}}"; }
ok() { hook PostToolUse "{\"session_id\":\"$S\",\"hook_event_name\":\"PostToolUse\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":$(json_q "$1"),\"description\":\"x\"},\"tool_response\":{\"stdout\":\"done\",\"stderr\":\"\",\"interrupted\":false}}"; }
edit() { hook PostToolUse "{\"session_id\":\"$S\",\"hook_event_name\":\"PostToolUse\",\"tool_name\":\"Edit\",\"tool_input\":{\"file_path\":$(json_q "$P/$1")},\"tool_response\":{\"filePath\":\"x\"}}"; }
read_() { hook PostToolUse "{\"session_id\":\"$S\",\"hook_event_name\":\"PostToolUse\",\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":$(json_q "$P/$1")},\"tool_response\":{\"filePath\":\"x\"}}"; }
pre_bash() { hook PreToolUse "{\"session_id\":\"$S\",\"hook_event_name\":\"PreToolUse\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":$(json_q "$1"),\"description\":\"x\"}}"; }
stop() { hook Stop "{\"session_id\":\"$S\",\"hook_event_name\":\"Stop\",\"stop_hook_active\":false,\"last_assistant_message\":$(json_q "$1")}"; }
denies() { has "$1" '"permissionDecision":"deny"'; }
nlessons() { ls "$P/.say-once/lessons"/*.md 2>/dev/null | grep -c .; }
L=.say-once/lessons

CI_ERR='Exit code 1
npm warn Unknown env config "python". This will stop working in the next major version of npm.
npm warn Unknown env config "init.module". This will stop working in the next major version of npm.
npm error code EUSAGE
npm error
npm error The `npm ci` command can only install with an existing package-lock.json or
npm error npm-shrinkwrap.json with lockfileVersion >= 1. Run an install with npm@5 or
npm error later to generate a package-lock.json file, then try again.
npm error
npm error Clean install a project
npm error
npm error Usage:
npm error npm ci
npm error A complete log of this run can be found in: /Users/someone/.npm/_logs/2026-12-07T10_00_00_000Z-debug-0.log'
MISS_ERR='Exit code 1
npm warn Unknown env config "python". This will stop working in the next major version of npm.
npm error Missing script: "test:unit"
npm error
npm error Did you mean one of these?
npm error   npm test # run the "test" package script
npm error
npm error To see a list of scripts, run:
npm error   npm run
npm error A complete log of this run can be found in: /Users/someone/.npm/_logs/x-debug-0.log'

# ---- 4.1: npm ci fails, npm install works
P=$(new_project); S=a1
start >/dev/null; prompt "Do a clean install of the dependencies with npm ci." >/dev/null
fail "npm ci" "$CI_ERR" >/dev/null
eq "4.1: nothing yet after the failure" 0 "$(nlessons)"
ok "npm install" >/dev/null
F="$P/$L/command-npm-ci.md"
yes_ "4.1: a lesson for the failed command" [ -f "$F" ]
yes_ "4.1: source failure" grep -qx 'source: failure' "$F"
yes_ "4.1: scope is the head" grep -qx 'scope: command npm ci' "$F"
yes_ "4.1: level note" grep -qx 'level: note' "$F"
yes_ "4.1: failed command kept" grep -qx 'failed: npm ci' "$F"
yes_ "4.1: key error line, prefix stripped" grep -qx 'error: The `npm ci` command can only install with an existing package-lock.json or' "$F"
yes_ "4.1: working command kept" grep -qx 'worked: npm install' "$F"
yes_ "4.1: body says what to run instead" grep -qF 'Run `npm install` instead.' "$F"
no_ "4.1: no npm warn noise" grep -q 'npm warn' "$F"
no_ "4.1: no bookkeeping lines" grep -qE 'EUSAGE|_logs' "$F"
yes_ "4.1: index lists it" grep -q 'command-npm-ci' "$P/.say-once/INDEX.md"
yes_ "4.1: log has the add" grep -q 'add command-npm-ci' "$P/.say-once/log.md"
eq "4.1: one lesson" 1 "$(nlessons)"
ok "npm install" >/dev/null
eq "4.1: a second success adds nothing" 1 "$(nlessons)"

# ---- recall in the next session: denied once before it runs
S=a2; start >/dev/null; prompt "Reinstall the dependencies from scratch." >/dev/null
out=$(pre_bash 'rm -rf node_modules && npm ci')
yes_ "recall: npm ci denied before it runs" denies "$out"
yes_ "recall: with the error" has "$out" 'can only install with an existing package-lock'
yes_ "recall: and what to run" has "$out" 'npm install'
yes_ "recall: a known failure is denied every time, not once" denies "$(pre_bash 'npm ci')"
eq "recall: npm install is fine" "" "$(S=a3; pre_bash 'npm install')"
eq "recall: a prompt not asking for npm ci gets nothing" "" "$(S=a4; prompt 'Reinstall the dependencies from scratch.')"

# ---- 4.2: a script that doesn't exist; pairs only the failed call with the fix
P=$(new_project); S=b1
start >/dev/null; prompt "Run the unit tests with npm run test:unit." >/dev/null
ok "ls test" >/dev/null
fail "npm run test:unit 2>&1 | tail -20" "$MISS_ERR" >/dev/null
ok "cat package.json" >/dev/null
eq "4.2: another tool working pairs nothing" 0 "$(nlessons)"
ok "npm test 2>&1 | tail -30" >/dev/null
F="$P/$L/command-npm-run-test-unit.md"
yes_ "4.2: lesson for npm run test:unit" [ -f "$F" ]
yes_ "4.2: scope keeps the script name" grep -qx 'scope: command npm run test:unit' "$F"
yes_ "4.2: error line" grep -qx 'error: Missing script: "test:unit"' "$F"
yes_ "4.2: worked is npm test" grep -q '^worked: npm test' "$F"
no_ "4.2: no other commands" grep -qE 'ls test|cat package' "$F"
S=b2; out=$(prompt "Run the unit tests.")
yes_ "4.2: asked in words, the lesson comes with the prompt" has "$out" 'test:unit'
yes_ "4.2: with what to run" has "$out" 'npm test'

# ---- code noise: a failure that points at the project's code is never paired
P=$(new_project); S=c1; mkdir -p "$P/lib" "$P/test"; echo x > "$P/lib/view.js"; echo x > "$P/test/req.query.js"
start >/dev/null; prompt "Run the tests." >/dev/null
fail "npm test" 'Exit code 1

  1) req.query
       should parse:
     AssertionError: expected 1 to equal 2
      at Context.<anonymous> (test/req.query.js:12:5)

  41 passing
  1 failing' >/dev/null
ok "npm run lint" >/dev/null
eq "noise: a failing test is not a lesson" 0 "$(nlessons)"
fail "node index.js" 'Exit code 1
lib/view.js:3
  return foo(
         ^
Error: boom' >/dev/null
ok "node --version" >/dev/null
eq "noise: a project file and line is not a lesson" 0 "$(nlessons)"
fail "npx tsc" 'Exit code 2
src/a.ts(3,5): error TS2322: Type string is not assignable to type number.' >/dev/null
ok "npx eslint ." >/dev/null
eq "noise: a compiler error is not a lesson" 0 "$(nlessons)"

# ---- same head: narrowing or a code fix, not a lesson
P=$(new_project); S=d1; start >/dev/null; prompt "Run the tests." >/dev/null
fail "npm test" 'Exit code 1
Error: something went wrong somewhere' >/dev/null
ok "npm test -- -g other" >/dev/null
eq "same head: other arguments are not a lesson" 0 "$(nlessons)"
ok "npm run lint" >/dev/null
eq "same head: the failure was dropped, nothing pairs later" 0 "$(nlessons)"

# ---- an edit in between: the code changed, no credit to the call
P=$(new_project); S=e1; start >/dev/null; prompt "Install." >/dev/null
fail "npm ci" "$CI_ERR" >/dev/null
read_ package.json >/dev/null
edit package.json >/dev/null
ok "npm install" >/dev/null
eq "edit: a file edited in between, no lesson" 0 "$(nlessons)"
fail "npm ci" "$CI_ERR" >/dev/null
read_ package.json >/dev/null
ok "npm install" >/dev/null
eq "edit: a read in between is fine" 1 "$(nlessons)"

# ---- other tools, other turns, not real exits
P=$(new_project); S=g1; start >/dev/null; prompt "Install." >/dev/null
fail "npm ci" "$CI_ERR" >/dev/null
ok "yarn install" >/dev/null
eq "tool: another tool working is not paired" 0 "$(nlessons)"
prompt "Try again." >/dev/null
ok "npm install" >/dev/null
eq "turn: a new prompt clears the failures" 0 "$(nlessons)"
fail "npm ci" "say-once: A rule for npm ci in this project" >/dev/null
ok "npm install" >/dev/null
eq "deny: a hook deny is not a failure" 0 "$(nlessons)"
fail "npm ci" "$CI_ERR" true >/dev/null
ok "npm install" >/dev/null
eq "interrupt: an interrupted call is not a failure" 0 "$(nlessons)"

# ---- secrets in the output are scrubbed
P=$(new_project); S=h1; printf 'SESSION_SECRET=Zq8vLm3RtY7wPa\n' > "$P/.env"
start >/dev/null; prompt "Deploy." >/dev/null
fail "npm run deploy" 'Exit code 1
npm error Missing token for deploy, tried Zq8vLm3RtY7wPa against the registry' >/dev/null
ok "npm run release" >/dev/null
F="$P/$L/command-npm-run-deploy.md"
yes_ "secret: lesson written" [ -f "$F" ]
no_ "secret: .env value not in the lesson" grep -rq Zq8vLm3RtY7wPa "$P/.say-once"
no_ "secret: nor in the stash" grep -rq Zq8vLm3RtY7wPa "$TMPDIR"/say-once-*

# ---- a lesson from chat is not replaced by a failure
P=$(new_project); S=i1; mkdir -p "$P/$L"
printf -- '---\nid: command-npm-ci\nscope: command npm ci\nlevel: warn\nwho: me\nsource: chat\nstatus: active\n---\n\nUse npm ci only in CI.\n' > "$P/$L/command-npm-ci.md"
start >/dev/null; prompt "Install." >/dev/null
fail "npm ci" "$CI_ERR" >/dev/null
ok "npm install" >/dev/null
yes_ "chat: the chat lesson stays" grep -qx 'source: chat' "$P/$L/command-npm-ci.md"

# ---- explained by the person in the next message
P=$(new_project); S=j1; start >/dev/null; prompt "Run the unit tests with npm run test:unit." >/dev/null
fail "npm run test:unit" "$MISS_ERR" >/dev/null
Q="There is no test:unit script here, npm test runs the unit tests and the acceptance tests together."
out=$(prompt "$Q")
yes_ "explain: reminder when the next prompt names the tool" has "$out" 'failed'
yes_ "explain: with the error line" has "$out" 'Missing script'
stop "$(printf 'Got it.\n\n<say-once>\nrule: Run the unit tests with npm test; there is no test:unit script.\nreason: npm test runs the unit tests and the acceptance tests together\nwho: me\nquote: %s\nscope: command npm run test:unit\nends: never\nlevel: note\n</say-once>' "$Q")" >/dev/null
F="$P/$L/command-npm-run-test-unit.md"
yes_ "explain: lesson written" [ -f "$F" ]
yes_ "explain: source failure" grep -qx 'source: failure' "$F"
yes_ "explain: who is the person" grep -qx 'who: me' "$F"
yes_ "explain: quote kept" grep -qxF "quote: $Q" "$F"
yes_ "explain: failed command from the stash" grep -qx 'failed: npm run test:unit' "$F"
yes_ "explain: error from the stash" grep -qx 'error: Missing script: "test:unit"' "$F"
S=j2; start >/dev/null; prompt "Run the tests." >/dev/null
fail "npm test" 'Exit code 1
AssertionError: expected 1 to equal 2' >/dev/null
yes_ "explain: a noise failure can still be explained" has "$(prompt 'npm test fails here until you run npm run build first.')" 'failed'
S=j3; start >/dev/null; prompt "Install." >/dev/null
fail "npm ci" "$CI_ERR" >/dev/null
eq "explain: no reminder when the prompt doesn't name the tool" "" "$(prompt 'Thanks, looks good.')"

# ---- hand trial, 7 Dec: a redirect read as an argument, a script listing taken as the fix
P=$(new_project); S=k1; printf '{\n  "scripts": {\n    "test": "mocha"\n  }\n}\n' > "$P/package.json"
start >/dev/null; prompt "Run the unit tests with npm run test:unit." >/dev/null
fail 'npm run test:unit 2>&1 | grep -v "npm warn"' "$MISS_ERR" >/dev/null
ok 'npm run 2>&1 | grep -v "npm warn"' >/dev/null
eq "info: listing the scripts is not the fix" 0 "$(nlessons)"
ok 'npm run test:unit --help' >/dev/null
ok 'npm --version' >/dev/null
eq "info: --help and --version are not the fix" 0 "$(nlessons)"
ok 'npm test 2>&1 | tail -60' >/dev/null
F="$P/$L/command-npm-run-test-unit.md"
yes_ "info: the real fix still pairs" [ -f "$F" ]
yes_ "redirect: 2>&1 is not an argument of the failed call" grep -qx 'failed: npm run test:unit' "$F"
yes_ "redirect: nor of the working one" grep -qx 'worked: npm test' "$F"
yes_ "missing script: ends when the script exists" grep -qx 'ends: script test:unit' "$F"
eq "redirect: > out.txt and 2>/dev/null are dropped" "npm test" "$(. "$SOLUTION/lib/scope.sh"; . "$SOLUTION/lib/failure.sh"; so_fail_seg 'npm test 2>/dev/null > out.txt')"
# session 2: asked again, the call is stopped every time it is tried
S=k2; start >/dev/null; prompt "Run the unit tests with npm run test:unit." >/dev/null
out=$(pre_bash 'npm run test:unit 2>&1 | tail -60')
yes_ "again: denied before it runs" denies "$out"
yes_ "again: says what works" has "$out" 'npm test'
yes_ "again: says not to retry it" has "$out" 'fails the same way'
yes_ "again: still denied when retried" denies "$(pre_bash 'npm run test:unit')"
printf '{\n  "scripts": {\n    "test": "mocha",\n    "test:unit": "mocha test/unit"\n  }\n}\n' > "$P/package.json"
out=$(pre_bash "npm run test:unit"); no_ "again: once the script exists, the lesson has ended" denies "$out"; yes_ "again: and the model hears it ended" has "$out" "ended"

# ---- 4.2 runner, 7 Dec: a pipe gives tail's exit, so the failure only shows in the output
okout() { hook PostToolUse "{\"session_id\":\"$S\",\"hook_event_name\":\"PostToolUse\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":$(json_q "$1"),\"description\":\"x\"},\"tool_response\":{\"stdout\":$(json_q "$2"),\"stderr\":\"\",\"interrupted\":false}}"; }
MISS_OUT=$(printf '%s\n' "$MISS_ERR" | sed 1d)
P=$(new_project); S=m1; start >/dev/null; prompt "Run the unit tests with npm run test:unit." >/dev/null
okout 'npm run test:unit 2>&1 | tail -60' "$MISS_OUT" >/dev/null
eq "pipe: nothing yet" 0 "$(nlessons)"
ok 'npm test 2>&1 | tail -60' >/dev/null
F="$P/$L/command-npm-run-test-unit.md"
yes_ "pipe: a failure seen in the output pairs" [ -f "$F" ]
yes_ "pipe: failed call" grep -qx 'failed: npm run test:unit' "$F"
yes_ "pipe: its error line" grep -qx 'error: Missing script: "test:unit"' "$F"
P=$(new_project); S=m2; start >/dev/null; prompt "Build it." >/dev/null
okout 'make build 2>&1 | tail -5' 'bash: make: command not found' >/dev/null
ok 'npm run build' >/dev/null
eq "pipe: command not found is a failure, but another tool doesn't pair" 0 "$(nlessons)"
okout 'makes 2>&1 | tail -5' 'bash: makes: command not found' >/dev/null
ok 'makes --target all' >/dev/null
eq "pipe: same head working is not a lesson" 0 "$(nlessons)"
P=$(new_project); S=m3; start >/dev/null; prompt "Find it." >/dev/null
okout 'grep -rn "command not found" docs' 'docs/x.md:3: bash: foo: command not found' >/dev/null
ok 'grep -rn foo lib' >/dev/null
eq "pipe: without a pipe, output is not read for failures" 0 "$(nlessons)"
okout 'npm test 2>&1 | tail -20' '  41 passing
  1 failing
  AssertionError: expected 1 to equal 2' >/dev/null
ok 'npm run lint' >/dev/null
eq "pipe: code noise seen in the output is still noise" 0 "$(nlessons)"

# ---- hand trial, 7 Dec: the request that ran the failed command was saved as a chat rule
P=$(new_project); S=n1; start >/dev/null
Q="Run the unit tests with npm run test:unit."
prompt "$Q" >/dev/null
fail "npm run test:unit" "$MISS_ERR" >/dev/null
ok "npm test" >/dev/null
stop "$(printf 'Done.\n\n<say-once>\nrule: Run the unit tests with npm run test:unit.\nreason: \nwho: me\nquote: %s\nscope: command npm run test:unit\nends: never\nlevel: note\n</say-once>' "$Q")" >/dev/null
F="$P/$L/command-npm-run-test-unit.md"
yes_ "request: the failure lesson stays" grep -qx 'source: failure' "$F"
yes_ "request: still says what works" grep -q '^worked: npm test' "$F"
yes_ "request: the skip is logged" grep -q 'a request, not a rule' "$P/.say-once/log.md"
P=$(new_project); S=n2; start >/dev/null
prompt "$Q" >/dev/null
fail "npm run test:unit" "$MISS_ERR" >/dev/null
stop "$(printf 'It failed.\n\n<say-once>\nrule: Run the unit tests with npm run test:unit.\nreason: \nwho: me\nquote: %s\nscope: command npm run test:unit\nends: never\nlevel: note\n</say-once>' "$Q")" >/dev/null
eq "request: not saved as a rule when the call failed this turn, even with no fix yet" 0 "$(nlessons)"
yes_ "briefing: a request is not a rule" has "$(S=n3; start)" 'request to run something is not a rule'

# ---- search the fix: a call that was wrong gets told to find the working call itself, and Stop
#      asks once if the turn ends without it (the demo on 8 Dec: Claude asked "which do you want?",
#      so nothing paired and the next session failed the same way)
P=$(new_project); S=sf1
mkdir -p "$P/test"
start >/dev/null
prompt "run the unit tests with npm run test:unit" >/dev/null
out=$(fail "npm run test:unit" "$MISS_ERR")
yes_ "search: a missing script gets context" has "$out" '"hookEventName":"PostToolUseFailure"'
yes_ "search: it says to find the working call itself" has "$out" 'yourself'
yes_ "search: it names the failed call" has "$out" 'npm run test:unit'
ok "npm run" >/dev/null
out=$(stop "npm run test:unit failed: there is no test:unit script. Which do you want?")
yes_ "search: Stop asks once when nothing worked" has "$out" '"decision":"block"'
yes_ "search: and names the failure" has "$out" 'Missing script'
out=$(hook Stop "{\"session_id\":\"$S\",\"hook_event_name\":\"Stop\",\"stop_hook_active\":true,\"last_assistant_message\":\"none fits\"}")
eq "search: never twice in a turn" "" "$out"
ok "npm test" >/dev/null
yes_ "search: the follow-up's working call writes the lesson" [ -f "$P/$L/command-npm-run-test-unit.md" ]
out=$(stop "Ran npm test instead.")
eq "search: once fixed, Stop says nothing" "" "$out"

# a fix in the same turn: Stop says nothing
S=sf2; start >/dev/null
prompt "run npm run test:unit2" >/dev/null
fail "npm run test:unit2" "$(printf '%s' "$MISS_ERR" | sed 's/test:unit/test:unit2/')" >/dev/null
ok "npm test" >/dev/null
eq "search: fixed in the turn, Stop is quiet" "" "$(stop 'Done.')"

# code failures are not the call's fault: no nudge, no Stop ask
S=sf3; start >/dev/null
prompt "run the tests" >/dev/null
out=$(fail "npx mocha test/app.js" 'Exit code 1
  1) app
       works:
     AssertionError: expected 1 to equal 2
      at Context.<anonymous> (test/app.js:12:9)
  1 failing')
eq "search: a test failure gets no nudge" "" "$out"
eq "search: and no Stop ask" "" "$(stop 'A test fails.')"

# an edit after the failure: the code changed, no ask
S=sf4; start >/dev/null
prompt "run npm run build" >/dev/null
fail "npm run build" "$(printf '%s' "$MISS_ERR" | sed 's/test:unit/build/')" >/dev/null
edit package.json >/dev/null
eq "search: an edit after it, no Stop ask" "" "$(stop 'Added the script.')"

# calls that change things outside the project: the person decides
S=sf5; start >/dev/null
prompt "publish it" >/dev/null
out=$(fail "npm run publish:prod" "$(printf '%s' "$MISS_ERR" | sed 's/test:unit/publish:prod/')")
eq "search: a publish call gets no nudge" "" "$out"
eq "search: and no Stop ask" "" "$(stop 'No such script, which one?')"
out=$(fail "git pushh origin main" 'Exit code 1
git: '"'"'pushh'"'"' is not a git command. See '"'"'git --help'"'"'.')
eq "search: a push-like call gets no nudge" "" "$out"

# a pipe that hides the failure: PostToolUse gets the same context
S=sf6; start >/dev/null
prompt "run npm run lint:all" >/dev/null
out=$(hook PostToolUse "{\"session_id\":\"$S\",\"hook_event_name\":\"PostToolUse\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"npm run lint:all 2>&1 | tail -20\"},\"tool_response\":{\"stdout\":\"npm error Missing script: \\\"lint:all\\\"\",\"stderr\":\"\"}}")
yes_ "search: behind a pipe, the same context" has "$out" '"hookEventName":"PostToolUse".*yourself'

# ---- the working call is one part of a longer call: every part is checked against the failure
#      (4.1 trial, 8 Dec, try 2: "npm install 2>&1 | tail -15; git status --short")
P=$(new_project); S=seg1
start >/dev/null
prompt "Do a clean install of the dependencies with npm ci." >/dev/null
fail "npm ci" "$CI_ERR" >/dev/null
ok "npm install 2>&1 | tail -15; git status --short" >/dev/null
yes_ "segments: the npm part of a longer call pairs" [ -f "$P/$L/command-npm-ci.md" ]
yes_ "segments: worked is that part" grep -qx 'worked: npm install' "$P/$L/command-npm-ci.md"
S=seg2; start >/dev/null
prompt "run npm run test:unit" >/dev/null
fail "npm run test:unit" "$MISS_ERR" >/dev/null
ok "cd test && ls; npm test 2>&1 | tail -5" >/dev/null
yes_ "segments: a fix after other parts pairs too" grep -qx 'worked: npm test' "$P/$L/command-npm-run-test-unit.md"
S=seg3; start >/dev/null
prompt "run npm run test:e2e" >/dev/null
fail "npm run test:e2e" "$(printf '%s' "$MISS_ERR" | sed 's/test:unit/test:e2e/')" >/dev/null
ok "npm run; npm test 2>&1 | tail -5" >/dev/null
yes_ "segments: a listing part is skipped, the fix after it pairs" grep -qx 'worked: npm test' "$P/$L/command-npm-run-test-e2e.md"
