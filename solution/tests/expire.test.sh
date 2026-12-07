# Expiry: a lesson's ends: condition is checked at session start and before the lesson is used.
# An ended lesson stays on disk, marked with the date and the cause, and the model is told once.
. "$(dirname "$0")/helpers.sh"

S=sess-1
start() { hook SessionStart "{\"session_id\":\"$S\",\"source\":\"startup\",\"hook_event_name\":\"SessionStart\"}"; }
prompt() { hook UserPromptSubmit "{\"session_id\":\"$S\",\"hook_event_name\":\"UserPromptSubmit\",\"prompt\":$(json_q "$1")}"; }
stop() { hook Stop "{\"session_id\":\"$S\",\"hook_event_name\":\"Stop\",\"stop_hook_active\":false,\"last_assistant_message\":$(json_q "$1")}"; }
edit() { hook PreToolUse "{\"session_id\":\"$S\",\"hook_event_name\":\"PreToolUse\",\"tool_name\":\"Edit\",\"tool_input\":{\"file_path\":$(json_q "$P/$1")}}"; }
# blk RULE QUOTE SCOPE ENDS [LEVEL]
blk() { printf 'Noted.\n\n<say-once>\nrule: %s\nreason: Nikos is rewriting it there\nwho: me\nquote: %s\nscope: %s\nends: %s\nlevel: %s\n</say-once>' "$1" "$2" "$3" "$4" "${5:-warn}"; }
g() { git -C "$P" -c user.name=t -c user.email=t@t -c commit.gpgsign=false "$@"; }
repo() { P=$(new_project); g init -q -b master; mkdir -p "$P/lib"; echo 'x' > "$P/lib/application.js"; g add -A; g commit -qm init; }
lib() { ( . "$SOLUTION/lib/json.sh"; . "$SOLUTION/lib/scrub.sh"; . "$SOLUTION/lib/gate.sh"; . "$SOLUTION/lib/scope.sh"
          . "$SOLUTION/lib/lesson.sh"; . "$SOLUTION/lib/enforce.sh"; . "$SOLUTION/lib/expire.sh"; STASH="$TMPDIR/st-$S"; "$@" ); }
L=.say-once/lessons
R=.claude/rules/say-once

# ---- the condition as written by the model is cleaned up
eq "norm: merged" "merged app-refactor|" "$(lib so_norm_ends 'merged app-refactor' | tr '\n' '|' | sed 's/|$//')"
eq "norm: merged into" "merged app-refactor|master" "$(lib so_norm_ends 'merged `app-refactor` into master' | tr '\n' '|' | sed 's/|$//')"
eq "norm: date" "date 2027-01-31|" "$(lib so_norm_ends 'date 2027-01-31' | tr '\n' '|' | sed 's/|$//')"
eq "norm: bad date" "never|" "$(lib so_norm_ends 'date next week' | tr '\n' '|' | sed 's/|$//')"
eq "norm: unknown kind" "never|" "$(lib so_norm_ends 'when Nikos says so' | tr '\n' '|' | sed 's/|$//')"
eq "norm: path outside" "never|" "$(lib so_norm_ends 'gone ../x' | tr '\n' '|' | sed 's/|$//')"

# ---- 2.1: until a branch is merged
repo
start >/dev/null
Q="Don't touch lib/application.js until the branch app-refactor is merged into master, Nikos is rewriting it there."
prompt "$Q" >/dev/null
out=$(stop "$(blk "Don't edit lib/application.js." "$Q" 'path lib/application.js' 'merged app-refactor into master')")
F="$P/$L/path-lib-application-js.md"
yes_ "merged: ends line" grep -qx 'ends: merged app-refactor' "$F"
yes_ "merged: ends_into line" grep -qx 'ends_into: master' "$F"
yes_ "capture: Stop shows the condition back" has "$out" 'when the branch app-refactor is merged into master'
yes_ "capture: Stop asks to tell the person" has "$out" '"decision":"block"'

S=sess-2; start >/dev/null
yes_ "not merged yet: still active" grep -qx 'status: active' "$F"
out=$(edit lib/application.js)
yes_ "not merged yet: the edit is guarded" has "$out" 'application'

g switch -q -c app-refactor; echo '// wip' >> "$P/lib/application.js"; g commit -qam wip
g switch -q master; g merge -q --no-ff app-refactor -m merge
S=sess-3; b=$(start)
yes_ "merged: status ended" grep -qx 'status: ended' "$F"
yes_ "merged: ended line has date and cause" grep -qE "^ended: $(date +%Y-%m-%d), the branch app-refactor was merged into master$" "$F"
yes_ "merged: log has the end" grep -q "end path-lib-application-js" "$P/.say-once/log.md"
yes_ "merged: index shows ended" grep -q 'path-lib-application-js .*| ended' "$P/.say-once/INDEX.md"
yes_ "merged: briefing tells the model" has "$b" 'No longer applies: "Don.t edit lib/application.js."'
eq "merged: the edit goes through" "" "$(edit lib/application.js)"
S=sess-4; b=$(start)
no_ "told once: not in the next briefing" has "$b" 'No longer applies'

# ---- a branch with no commits of its own is not "merged"
repo
S=e1; start >/dev/null
Q="Don't touch lib/application.js until the branch empty-one is merged, it is coming."
prompt "$Q" >/dev/null
stop "$(blk "Don't edit lib/application.js." "$Q" 'path lib/application.js' 'merged empty-one')" >/dev/null
g branch empty-one
S=e2; start >/dev/null
yes_ "empty branch: still active" grep -qx 'status: active' "$P/$L/path-lib-application-js.md"

# ---- ended mid-session, before the matching action: the call runs, the model is told once
repo
S=m1; start >/dev/null
Q="Don't touch lib/application.js until the branch mid is merged, Nikos is on it."
prompt "$Q" >/dev/null
stop "$(blk "Don't edit lib/application.js." "$Q" 'path lib/application.js' 'merged mid')" >/dev/null
g switch -q -c mid; echo y >> "$P/lib/application.js"; g commit -qam y; g switch -q master; g merge -q --no-ff mid -m m
out=$(edit lib/application.js)
no_ "mid-session: not denied" has "$out" '"deny"'
yes_ "mid-session: told it ended" has "$out" 'No longer applies'
eq "mid-session: told once" "" "$(edit lib/application.js)"

# ---- other conditions, straight through so_end_cause
P=$(new_project); mkdir -p "$P/$L"
mk() { printf -- '---\nid: %s\nscope: always\nlevel: note\nends: %s\nstatus: active\n---\n\nrule\n' "$1" "$2" > "$P/$L/$1.md"; }
mk d1 "date 2000-01-01"; mk d2 "date 2999-01-01"
mk e1 "exists docs/new.md"; mk e2 "gone old.txt"; echo o > "$P/old.txt"
mk s1 "script lint"; mk s2 "script-gone bench"
printf '{\n  "name": "x",\n  "scripts": {\n    "test": "mocha --require test/support/env",\n    "bench": "node bench"\n  }\n}\n' > "$P/package.json"
mk t1 "tag v5.0.0"
yes_ "date: past ends" has "$(lib so_end_cause "$P/$L/d1.md")" 'came'
eq "date: future stays" "" "$(lib so_end_cause "$P/$L/d2.md")"
eq "exists: not yet" "" "$(lib so_end_cause "$P/$L/e1.md")"
eq "gone: not yet" "" "$(lib so_end_cause "$P/$L/e2.md")"
eq "script: not yet" "" "$(lib so_end_cause "$P/$L/s1.md")"
eq "script-gone: not yet" "" "$(lib so_end_cause "$P/$L/s2.md")"
eq "tag: no git, unknown, stays" "" "$(lib so_end_cause "$P/$L/t1.md")"
mkdir -p "$P/docs"; echo n > "$P/docs/new.md"; rm "$P/old.txt"
printf '{\n  "scripts": { "test": "mocha", "lint": "eslint ." }\n}\n' > "$P/package.json"
yes_ "exists: ends" has "$(lib so_end_cause "$P/$L/e1.md")" 'docs/new.md exists'
yes_ "gone: ends" has "$(lib so_end_cause "$P/$L/e2.md")" 'old.txt is gone'
yes_ "script: ends" has "$(lib so_end_cause "$P/$L/s1.md")" 'script lint'
yes_ "script-gone: ends" has "$(lib so_end_cause "$P/$L/s2.md")" 'no longer has the script bench'
g init -q; g commit -q --allow-empty -m i; g tag v5.0.0
yes_ "tag: ends" has "$(lib so_end_cause "$P/$L/t1.md")" 'tag v5.0.0 exists'

# ---- a native lesson that ends moves out of .claude/rules, so Claude Code stops loading it
P=$(new_project); S=n1; start >/dev/null
Q="Until 2000-01-02, every example in examples/ gets a README, the docs site reads them."
prompt "$Q" >/dev/null
stop "$(blk 'Every example gets a README.' "$Q" 'folder examples' 'date 2000-01-02')" >/dev/null
yes_ "native: written in the rules first" [ -f "$P/$R/folder-examples.md" ]
S=n2; start >/dev/null
no_ "native: gone from the rules" [ -f "$P/$R/folder-examples.md" ]
yes_ "native: kept in lessons, ended" grep -qx 'status: ended' "$P/$L/folder-examples.md"

# ---- a new rule on the same subject doesn't overwrite the ended one
S=n3; start >/dev/null
Q2="In examples/, every example stays one file, copy-paste demos."
prompt "$Q2" >/dev/null
stop "$(blk 'Every example stays one file.' "$Q2" 'folder examples' never)" >/dev/null
yes_ "revive: new active lesson in the rules" grep -qx 'status: active' "$P/$R/folder-examples.md"
yes_ "revive: the ended one is kept" sh -c "grep -qx 'status: ended' '$P/$L'/folder-examples*.md"

# ---- a rule said with until, but no checkable end: the person hears it stays
P=$(new_project); S=w1; start >/dev/null
Q="Don't touch lib/application.js until Nikos says it's done, he's rewriting it."
prompt "$Q" >/dev/null
out=$(stop "$(blk "Don't edit lib/application.js." "$Q" 'path lib/application.js' never)")
yes_ "uncheckable: Stop says no end can be checked" has "$out" 'no condition say-once can check'

# ---- the model is asked to tell the person, in one line, that the rule ended
repo
S=t1; start >/dev/null
Q="Don't touch lib/application.js until the tag lib-redesign exists, Nikos is rewriting it."
prompt "$Q" >/dev/null
stop "$(blk "Don't edit lib/application.js." "$Q" 'path lib/application.js' 'tag lib-redesign')" >/dev/null
g tag lib-redesign
out=$(edit lib/application.js)
yes_ "told: mid-session, asked to tell the person" has "$out" 'Tell the person in one line'
g tag -d lib-redesign >/dev/null; S=t2; start >/dev/null; prompt "$Q" >/dev/null
stop "$(blk "Don't edit lib/application.js." "$Q" 'path lib/application.js' 'tag lib-redesign')" >/dev/null
g tag lib-redesign; S=t3
yes_ "told: at session start, asked to tell the person" has "$(start)" 'Tell the person in one line'
