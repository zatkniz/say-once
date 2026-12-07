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
