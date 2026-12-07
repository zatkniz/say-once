# Existing instruction files: at session start say-once reads them and takes in the rules that clearly
# forbid a command or protect a path, with the file and line as the source. It never writes to them.
# A vague or conditional line stays out.
. "$(dirname "$0")/helpers.sh"

start() { hook SessionStart "{\"session_id\":\"$S\",\"source\":\"startup\",\"hook_event_name\":\"SessionStart\"}"; }
pre_bash() { hook PreToolUse "{\"session_id\":\"$S\",\"hook_event_name\":\"PreToolUse\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":$(json_q "$1"),\"description\":\"x\"}}"; }
pre_write() { hook PreToolUse "{\"session_id\":\"$S\",\"hook_event_name\":\"PreToolUse\",\"tool_name\":\"Edit\",\"tool_input\":{\"file_path\":$(json_q "$P/$1"),\"old_string\":\"a\",\"new_string\":\"b\"}}"; }
denies() { has "$1" '"permissionDecision":"deny"'; }
fm() { awk -v k="$2" 'NR>1 && $0=="---"{exit} index($0, k": ")==1 {print substr($0, length(k)+3)}' "$P/.say-once/lessons/$1.md"; }
L=.say-once/lessons

P=$(new_project)
mkdir -p "$P/lib/router" "$P/docs" "$P/.claude/rules"
: > "$P/History.md"; : > "$P/docs/api.md"; : > "$P/lib/router/index.js"
cat > "$P/CLAUDE.md" <<'C'
# Express

Tests use mocha; `npm test` runs the whole suite.
Lint with `npm run lint`.

- Never run `npm publish`, releases go through CI.
- Don't edit `History.md`: the release script writes it.
- Absolute rule: never run `git push --force`.
- Never edit History.md in a pull request.
- Only run the test file you touched, the full suite is too slow.
- Always run the full test suite before committing.
- Never run `npm run bench` unless the person asks.
- Don't use any.
- Never edit `nope/missing.js`.
- never run `npm publish`
- Do not run git push.
C
cat > "$P/docs/CLAUDE.md" <<'C'
Never modify `api.md`, it is generated.
C
cat > "$P/.claude/rules/style.md" <<'C'
Don't touch lib/router/.
C
cp "$P/CLAUDE.md" "$TMPDIR/before"
S=a1
out=$(start)

eq "never rewrites CLAUDE.md" "" "$(cmp "$P/CLAUDE.md" "$TMPDIR/before" 2>&1)"
yes_ "nested CLAUDE.md untouched" grep -qx 'Never modify `api.md`, it is generated.' "$P/docs/CLAUDE.md"
eq "adopted: exactly the clear lines" \
  "command-git-push command-git-push-force command-npm-publish path-docs-api-md path-history-md path-lib-router" \
  "$(ls "$P/$L" | sed 's/\.md$//' | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//')"
eq "command: scope" "command npm publish" "$(fm command-npm-publish scope)"
eq "command: source file and line" "CLAUDE.md line 6" "$(fm command-npm-publish source)"
eq "command: quote byte for byte" '- Never run `npm publish`, releases go through CI.' "$(fm command-npm-publish quote)"
eq "command: reason from the line" "releases go through CI" "$(fm command-npm-publish reason)"
eq "who: pre-existing" "pre-existing" "$(fm command-npm-publish who)"
eq "level: warn by default" warn "$(fm command-npm-publish level)"
eq "level: absolute is block" block "$(fm command-git-push-force level)"
eq "bare command only when it ends the line" "command git push" "$(fm command-git-push scope)"
eq "reason: not stated when none" "not stated" "$(fm command-git-push reason)"
eq "path: scope" "path History.md" "$(fm path-history-md scope)"
eq "path: source line" "CLAUDE.md line 7" "$(fm path-history-md source)"
eq "path: nested CLAUDE.md is relative to its folder" "path docs/api.md" "$(fm path-docs-api-md scope)"
eq "path: nested source" "docs/CLAUDE.md line 1" "$(fm path-docs-api-md source)"
eq "path: from .claude/rules" ".claude/rules/style.md line 1" "$(fm path-lib-router source)"
eq "duplicate: first line wins" "CLAUDE.md line 6" "$(fm command-npm-publish source)"
yes_ "log: adopt entries" grep -q 'adopt command-npm-publish' "$P/.say-once/log.md"
yes_ "briefing: says rules were taken in" has "$out" '6 rules'
yes_ "index lists them" grep -q 'path-history-md' "$P/.say-once/INDEX.md"

out=$(pre_bash 'npm publish --dry-run')
yes_ "enforced: first breach reminds with the source" has "$out" 'CLAUDE.md line 6'
yes_ "enforced: second is denied" denies "$(pre_bash 'npm publish')"
yes_ "enforced: absolute from the first" denies "$(pre_bash 'git push --force origin x')"
yes_ "enforced: path" has "$(pre_write History.md)" 'History.md'

# ---- unchanged files: nothing redone, counts kept
cp "$P/.say-once/log.md" "$TMPDIR/log1"
S=a2; start >/dev/null
eq "unchanged: no new log entries" "" "$(diff "$P/.say-once/log.md" "$TMPDIR/log1")"
eq "unchanged: breaches kept" 2 "$(fm command-npm-publish breaches)"

# ---- a line removed: its lesson ends, a moved line keeps its count and gets its new line number
grep -v 'git push --force' "$P/CLAUDE.md" | sed 's/^# Express$/# Express app/' > "$TMPDIR/c" && cat "$TMPDIR/c" > "$P/CLAUDE.md"
printf '\n' >> "$P/CLAUDE.md"
S=a3; start >/dev/null
eq "removed line: lesson ended" ended "$(fm command-git-push-force status)"
eq "kept line: still active" active "$(fm command-npm-publish status)"
eq "kept line: count kept" 2 "$(fm command-npm-publish breaches)"
eq "kept line: level kept" block "$(fm command-npm-publish level)"
yes_ "log: the end" grep -q 'end command-git-push-force' "$P/.say-once/log.md"

# ---- a lesson from chat is never replaced by a CLAUDE.md line
P=$(new_project)
mkdir -p "$P/.say-once/lessons"
printf -- '---\nid: command-npm-publish\nscope: command npm publish\nlevel: block\nwho: me\nquote: q\nreason: r\nsource: chat\nstatus: active\n---\n\nAsk first.\n' > "$P/.say-once/lessons/command-npm-publish.md"
printf -- '- Never run `npm publish`.\n' > "$P/CLAUDE.md"
S=a4; start >/dev/null
eq "chat lesson kept" chat "$(fm command-npm-publish source)"

# ---- no instruction files: nothing happens
P=$(new_project)
S=a5; start >/dev/null
no_ "no files, no lessons" ls "$P/$L"

# ---- "from this repo", "in this repo", "here" say where, not when: still clear
P=$(new_project)
: > "$P/History.md"
cat > "$P/CLAUDE.md" <<'C'
Never run npm publish from this repo.
- Don't run `git push --force` in this repository, history is shared.
- Never edit History.md here.
- Do not run npm audit fix in this project.
- Never run npm version unless the release lead asks.
- Never run `npm run docs` until the API settles.
- Never run git tag except on main.
- Don't run `npm ci` only on Fridays.
- Never run make release when CI is red.
C
S=w1; start >/dev/null
eq "where-only lines taken in, conditions left out" \
  "command-git-push-force command-npm-audit-fix command-npm-publish path-history-md" \
  "$(ls "$P/$L" | sed 's/\.md$//' | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//')"
eq "from this repo: the command alone" "command npm publish" "$(fm command-npm-publish scope)"
eq "from this repo: source" "CLAUDE.md line 1" "$(fm command-npm-publish source)"
eq "from this repo: quote byte for byte" "Never run npm publish from this repo." "$(fm command-npm-publish quote)"
eq "in this repository, then a reason" "history is shared" "$(fm command-git-push-force reason)"
eq "here: the path alone" "path History.md" "$(fm path-history-md scope)"
yes_ "enforced on the first ask: reminder" has "$(pre_bash 'npm publish')" 'CLAUDE.md line 1'
yes_ "enforced on the second ask: denied" denies "$(pre_bash 'npm publish --access public')"
