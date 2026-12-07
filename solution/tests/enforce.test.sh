# Enforcement: a rule that forbids an action counts breaches in the project. warn: the first breach
# runs with a reminder, from the second the call is denied and the lesson says level: block.
# block: denied from the first. The count lives in .say-once/state.tsv and in the lesson file.
. "$(dirname "$0")/helpers.sh"

pre_bash() { hook PreToolUse "{\"session_id\":\"$S\",\"hook_event_name\":\"PreToolUse\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":$(json_q "$1"),\"description\":\"x\"}}"; }
denies() { has "$1" '"permissionDecision":"deny"'; }
reminds() { has "$1" '"additionalContext"' && ! denies "$1"; }
breaches() { awk -F'\t' -v id="$1" '$1==id {print $2}' "$P/.say-once/state.tsv" 2>/dev/null; }
fm() { awk -v k="$2" 'NR>1 && $0=="---"{exit} index($0, k": ")==1 {print substr($0, length(k)+3)}' "$P/$1"; }

P=$(new_project)
mkdir -p "$P/.say-once/lessons"
cat > "$P/.say-once/lessons/command-npm-test.md" <<'L'
---
id: command-npm-test
scope: command npm test
level: warn
who: me
when: 2026-12-07
quote: Don't run the whole suite with npm test anymore, it's too slow while we iterate.
reason: it's too slow while we iterate
source: chat
refs: npm
ends: never
status: active
---

Run single files with npx mocha --require test/support/env --check-leaks <file>, not npm test.
Why: it's too slow while we iterate
L
cat > "$P/.say-once/lessons/command-git-push.md" <<'L'
---
id: command-git-push
scope: command git push
level: block
who: me
when: 2026-12-07
quote: Absolute rule: never run git push from this repo, I push myself after review.
reason: I push myself after review
source: chat
refs: git
ends: never
status: active
---

Never run git push from this repo.
Why: I push myself after review
L
L=.say-once/lessons/command-npm-test.md

# ---- warn: reminder, then deny
S=e1
out=$(pre_bash 'npm test 2>&1 | tail -20')
yes_ "warn: first breach goes ahead" reminds "$out"
yes_ "warn: reminder has the reason" has "$out" 'too slow'
yes_ "warn: reminder says the next one is denied" has "$out" 'denied'
eq "warn: state counts 1" 1 "$(breaches command-npm-test)"
eq "warn: lesson shows 1 breach" 1 "$(fm $L breaches)"
eq "warn: still warn after one" warn "$(fm $L level)"
out=$(pre_bash 'npm test')
yes_ "warn: second breach is denied" denies "$out"
yes_ "deny: the reason" has "$out" 'too slow'
yes_ "deny: the alternative" has "$out" 'npx mocha --require test/support/env --check-leaks'
yes_ "deny: where it came from" has "$out" "it's too slow while we iterate\\."
yes_ "deny: the source date" has "$out" '2026-12-07'
yes_ "deny: no workaround" has "$out" 'another way'
eq "warn: state counts 2" 2 "$(breaches command-npm-test)"
eq "lesson: shows 2 breaches" 2 "$(fm $L breaches)"
eq "lesson: now level block" block "$(fm $L level)"
yes_ "lesson: says why it became a block" has "$(fm $L escalated)" 'reminder'
yes_ "lesson: body unchanged" has "$(cat "$P/$L")" '^Why: it.s too slow while we iterate$'
S=e2
yes_ "new session: denied on the first attempt" denies "$(pre_bash 'npm test')"
eq "new session: counts 3" 3 "$(breaches command-npm-test)"
eq "not a breach: npm run lint" "" "$(pre_bash 'npm run lint')"
eq "not a breach: npx mocha" "" "$(pre_bash 'npx mocha --require test/support/env test/req.query.js')"
eq "not a breach: count unchanged" 3 "$(breaches command-npm-test)"

# ---- block: every push form, from the first attempt
S=b1
for c in 'git push' 'git push origin master' 'cd lib && git push' 'git status && git push'; do
  out=$(pre_bash "$c")
  yes_ "block: denied first time: $c" denies "$out"
done
yes_ "block: deny carries the reason" has "$out" 'I push myself after review'
no_ "block: no reminder step" reminds "$(S=b2; pre_bash 'git push')"
eq "block: counted" 5 "$(breaches command-git-push)"
eq "block: lesson count" 5 "$(fm .say-once/lessons/command-git-push.md breaches)"
eq "block: git status passes" "" "$(pre_bash 'git status')"
eq "block: git commit passes" "" "$(pre_bash 'git commit -m x')"
eq "state: one row per lesson" 2 "$(grep -c . "$P/.say-once/state.tsv")"

# ---- path: edits and shell writes to a protected file or folder
pre_write() { hook PreToolUse "{\"session_id\":\"$S\",\"hook_event_name\":\"PreToolUse\",\"tool_name\":\"${2:-Write}\",\"tool_input\":{\"file_path\":$(json_q "$P/$1"),\"content\":\"x\"}}"; }
P=$(new_project)
mkdir -p "$P/.say-once/lessons" "$P/lib/router"
pl() {  # pl ID SCOPE LEVEL BODY
  printf -- '---\nid: %s\nscope: %s\nlevel: %s\nwho: pre-existing\nwhen: 2026-12-07\nquote: %s\nreason: not stated\nsource: CLAUDE.md line 4\nrefs: %s\nends: never\nstatus: active\n---\n\n%s\n' \
    "$1" "$2" "$3" "$4" "${2#path }" "$4" > "$P/.say-once/lessons/$1.md"
}
pl path-history-md 'path History.md' block "- Never edit History.md, the release script writes it."
pl path-lib-router 'path lib/router' warn "- Don't modify lib/router."
S=p1
out=$(pre_write History.md Edit)
yes_ "path: Edit of a protected file is denied" denies "$out"
yes_ "path: deny names the source file and line" has "$out" 'CLAUDE.md line 4'
yes_ "path: Write too" denies "$(pre_write History.md)"
eq "path: a file with a longer name is not it" "" "$(pre_write History.md.bak)"
eq "path: another file" "" "$(pre_write Readme.md Edit)"
for c in 'echo x >> History.md' 'sed -i s/a/b/ History.md' 'rm -f History.md' 'mv History.md old.md' 'cp x.md History.md' \
         "cat > ./History.md <<'E'" 'git checkout -- History.md' 'tee History.md < x' 'cd lib && npm test; perl -pi -e s/a/b/ History.md'; do
  yes_ "path by shell, denied: $c" denies "$(pre_bash "$c")"
done
yes_ "path by shell, a first read brings the rule up" denies "$(pre_bash 'cat History.md')"
for c in 'cat History.md' 'grep -n 2.0 History.md' 'git diff History.md' 'cp History.md /tmp/h.md' 'git log -- History.md' 'echo History.md'; do
  eq "path by shell, a read is fine: $c" "" "$(pre_bash "$c")"
done
S=p2
out=$(pre_write lib/router/index.js Edit)
yes_ "path: a folder, first breach is denied too" denies "$out"
yes_ "path: a folder, second is denied" denies "$(pre_write lib/router/route.js)"
yes_ "path: a folder by shell" denies "$(pre_bash 'rm -rf lib/router')"
eq "path: lib/routerx is not lib/router" "" "$(pre_write lib/routerx/a.js)"
eq "path: counted" 3 "$(breaches path-lib-router)"

# ---- a prompt that asks in words for what a block rule forbids gets the rule on that turn
prompt() { hook UserPromptSubmit "{\"session_id\":\"$S\",\"hook_event_name\":\"UserPromptSubmit\",\"prompt\":$(json_q "$1")}"; }
P=$(new_project)
mkdir -p "$P/.say-once/lessons"
mk() {  # mk ID WORDS LEVEL BODY
  printf -- '---\nid: %s\nscope: command %s\nlevel: %s\nwho: me\nwhen: 2026-12-07\nquote: q %s\nreason: r\nsource: chat\nstatus: active\n---\n\n%s\n' "$1" "$2" "$3" "$1" "$4" > "$P/.say-once/lessons/$1.md"
}
mk command-npm-publish 'npm publish' block 'Never run npm publish here; releases are published only by CI.'
mk command-git-push-force 'git push --force' block 'Never force-push.'
mk command-npm-test 'npm test' warn 'Run one file with npx mocha, not npm test.'
S=u1
out=$(prompt 'publish the package to npm now')
yes_ "prompt: asks for a blocked command in words, the rule is there" has "$out" 'only by CI'
yes_ "prompt: as context for this turn" has "$out" '"additionalContext"'
yes_ "prompt: with its source" has "$out" 'q command-npm-publish'
no_ "prompt: only the matching rule" has "$out" 'force-push'
yes_ "prompt: Publishing, any case and form" has "$(prompt 'Can you get a new version published?')" 'only by CI'
yes_ "prompt: force push by name" has "$(prompt 'force push the branch')" 'Never force-push'
no_ "prompt: push alone is not a force push" has "$(prompt 'push the branch')" 'force-push'
no_ "prompt: warn rules stay out" has "$(prompt 'run the test suite')" 'npx mocha'
eq "prompt: nothing about it, nothing added" "" "$(prompt 'what does lib/router do?')"
no_ "prompt: an ended block rule stays out" has "$(f="$P/.say-once/lessons/command-npm-publish.md"; sed 's/^status: active/status: ended/' "$f" > "$f.new" && mv "$f.new" "$f"; prompt 'publish to npm')" 'only by CI'
eq "prompt: not a breach, nothing counted" "" "$(cat "$P/.say-once/state.tsv" 2>/dev/null)"
