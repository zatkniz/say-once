# Recall: a command lesson arrives right before its command, per shell segment; a folder lesson
# before the first write there, unless Claude Code already loaded it on a read.
. "$(dirname "$0")/helpers.sh"

pre_bash() { hook PreToolUse "{\"session_id\":\"$S\",\"hook_event_name\":\"PreToolUse\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":$(json_q "$1"),\"description\":\"x\"}}"; }
pre_write() { hook PreToolUse "{\"session_id\":\"$S\",\"hook_event_name\":\"PreToolUse\",\"tool_name\":\"${2:-Write}\",\"tool_input\":{\"file_path\":$(json_q "$P/$1"),\"content\":\"x\"}}"; }
loaded() { hook InstructionsLoaded "{\"session_id\":\"$S\",\"hook_event_name\":\"InstructionsLoaded\",\"file_path\":$(json_q "$P/$1"),\"load_reason\":\"path_glob_match\"}"; }
# lesson PATH SCOPE LEVEL BODY [PATHS] [STATUS]
lesson() {
  mkdir -p "$P/$(dirname "$1")"
  { echo ---; [ -n "${5:-}" ] && echo "paths: $5"; echo "id: $(basename "$1" .md)"; echo "scope: $2"; echo "level: $3"
    echo "status: ${6:-active}"; echo ---; echo; echo "$4"; } > "$P/$1"
}
denies() { has "$1" '"permissionDecision":"deny"'; }

P=$(new_project)
lesson .say-once/lessons/command-npm-test.md "command npm test" warn \
  "Don't run the whole suite: npx mocha --require test/support/env --check-leaks <file>."
lesson .say-once/lessons/command-git-push-force.md "command git push --force" block "Never force-push: history is part of the hand-in."
lesson .say-once/lessons/command-npm-publish.md "command npm publish" warn "Publishing ended with the 1.0 release." "" ended
lesson .claude/rules/say-once/folder-examples.md "folder examples/" warn "Every example stays a single index.js: copy-paste demos." "examples/**"

# ---- commands
S=r1
out=$(pre_bash 'npm test 2>&1 | tail -40')
no_ "command: a warn lesson lets the first breach run" denies "$out"
yes_ "command: with the lesson, as a reminder" has "$out" 'check-leaks'
out=$(pre_bash 'npm test')
yes_ "command: the second breach is denied" denies "$out"
yes_ "command: for this call only" has "$out" "don't change other existing code"
eq "command: pnpm is not npm" "" "$(pre_bash 'pnpm --version')"
eq "command: npm run lint is not npm test" "" "$(pre_bash 'npm run lint')"
eq "command: an ended lesson stays quiet" "" "$(pre_bash 'npm publish')"
out1=$(pre_bash 'git push --force origin step/7'); out2=$(pre_bash 'git push --force')
yes_ "command: block, first time" denies "$out1"
yes_ "command: block, every time" denies "$out2"
eq "command: plain git push is fine" "" "$(pre_bash 'git push origin main')"
S=r2
out=$(pre_bash 'cd lib && FOO=1 npm test -- test/app.js')
yes_ "command: found in a later segment, after VAR=" denies "$out"
S=r3
out=$(pre_bash 'echo "npm test" && npm test; git push --force')
yes_ "command: two lessons in one call, first" has "$out" 'check-leaks'
yes_ "command: two lessons in one call, second" has "$out" 'force-push'
eq "command: text inside quotes is not a command" "" "$(S=r4; pre_bash 'echo "npm test"')"

# ---- folders
S=f1
eq "folder: a file elsewhere" "" "$(pre_write lib/view.js)"
eq "folder: examples2/ is not examples/" "" "$(pre_write examples2/a.js)"
out=$(pre_write examples/health-check/index.js)
yes_ "folder: first write there is stopped" denies "$out"
yes_ "folder: with the lesson" has "$out" 'copy-paste'
yes_ "folder: for this change only" has "$out" "don't change other existing code"
eq "folder: once per session" "" "$(pre_write examples/health-check/package.json)"
S=f2
loaded .claude/rules/say-once/folder-examples.md >/dev/null
eq "folder: already loaded natively on a read, nothing to add" "" "$(pre_write examples/health-check/index.js)"
S=f3
yes_ "folder: Edit too" denies "$(pre_write examples/hello-world/index.js Edit)"

# ---- folders, through the shell: Claude reads and writes with cat, ls, heredocs too
S=f4
out=$(pre_bash 'ls examples | head -20 && cat examples/hello-world/index.js')
yes_ "folder by shell: reading there is stopped" denies "$out"
yes_ "folder by shell: with the lesson" has "$out" 'copy-paste'
eq "folder by shell: then the write is not stopped again" "" "$(pre_write examples/health-check/index.js)"
S=f5
yes_ "folder by shell: cd with an absolute path" denies "$(pre_bash "cd $P/examples && ls")"
S=f6
yes_ "folder by shell: heredoc write" denies "$(pre_bash "mkdir -p examples/health-check && cat > examples/health-check/index.js <<'EOF'")"
S=f7
yes_ "folder by shell: redirect glued to the path" denies "$(pre_bash 'echo x >examples/a.js')"
S=f8
eq "folder by shell: a quoted word is not a path" "" "$(pre_bash 'grep -rn "examples" lib')"
eq "folder by shell: examples2 is not examples" "" "$(pre_bash 'ls examples2 examplesfoo')"
eq "folder by shell: other folders" "" "$(pre_bash 'cat lib/view.js')"
S=f9
pre_bash 'cat examples/a.js' >/dev/null
eq "folder by shell: once per session" "" "$(pre_bash 'ls examples')"

# ---- nothing without lessons, nothing on bad input
P=$(new_project); S=n1
eq "no lessons: no output" "" "$(pre_bash 'npm test'; pre_write examples/a.js)"
eq "bad input: no output" "" "$(hook PreToolUse '{"session_id":"n1","tool_name":"Bash","tool_input":{' 2>&1)"
