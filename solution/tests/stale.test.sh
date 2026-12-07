# Staleness: nobody set a condition, but the code moved. At session start every path, script and
# project command an active lesson names is checked; a gone one flags the lesson, with a replacement
# when the project shows an obvious one. The flag never ends the lesson.
. "$(dirname "$0")/helpers.sh"

S=sess-1
start() { hook SessionStart "{\"session_id\":\"$S\",\"source\":\"startup\",\"hook_event_name\":\"SessionStart\"}"; }
prompt() { hook UserPromptSubmit "{\"session_id\":\"$S\",\"hook_event_name\":\"UserPromptSubmit\",\"prompt\":$(json_q "$1")}"; }
stop() { hook Stop "{\"session_id\":\"$S\",\"hook_event_name\":\"Stop\",\"stop_hook_active\":false,\"last_assistant_message\":$(json_q "$1")}"; }
bash_() { hook PreToolUse "{\"session_id\":\"$S\",\"hook_event_name\":\"PreToolUse\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":$(json_q "$1")}}"; }
# blk RULE REASON QUOTE SCOPE
blk() { printf 'Noted.\n\n<say-once>\nrule: %s\nreason: %s\nwho: me\nquote: %s\nscope: %s\nends: never\nlevel: warn\n</say-once>' "$1" "$2" "$3" "$4"; }
g() { git -C "$P" -c user.name=t -c user.email=t@t -c commit.gpgsign=false "$@"; }
L=.say-once/lessons
repo() {
  P=$(new_project); g init -q -b master
  mkdir -p "$P/test/support" "$P/lib"
  echo 'process.env.NODE_ENV = "test"' > "$P/test/support/env.js"; echo x > "$P/lib/app.js"
  printf '{\n  "name": "x",\n  "scripts": {\n    "test": "mocha --require test/support/env --check-leaks test/",\n    "lint": "eslint ."\n  }\n}\n' > "$P/package.json"
  g add -A; g commit -qm init
}
Q="Always run the tests through npm test, never plain mocha, because test/support/env.js sets NODE_ENV to test and silences the deprecation warnings."
teach() {
  start >/dev/null; prompt "$Q" >/dev/null
  stop "$(blk 'Run the tests with npm test, never plain mocha.' 'test/support/env.js sets NODE_ENV to test and silences the deprecation warnings' "$Q" 'command mocha')" >/dev/null
  F="$P/$L/command-mocha.md"
}

# ---- refs come from what the lesson names, kept only when they exist
repo; teach
yes_ "refs: the path the reason names" grep -qE '^refs: .*test/support/env\.js' "$F"
yes_ "refs: the script it names" grep -qE '^refs: .*script:test' "$F"
no_ "refs: no global tool" grep -qE '^refs: .*(^|, )mocha(,|$)' "$F"
P2=$P
P=$(new_project); S=x1; start >/dev/null
Qx="Never edit docs/later.md by hand, it's generated."
prompt "$Qx" >/dev/null
stop "$(blk 'Never edit docs/later.md by hand.' "it's generated" "$Qx" always)" >/dev/null
no_ "refs: a path that doesn't exist yet isn't kept" grep -q '^refs:.*docs/later.md' "$P/.claude/rules/say-once/"*.md
P=$P2

# ---- 2.2: the file moves with git mv; nothing committed
S=sess-2; b=$(start)
eq "nothing moved: no flag" "" "$(grep -i stale "$P/.say-once/INDEX.md")"
g mv test/support/env.js test/support/setup.js
sed 's#test/support/env#test/support/setup#g' "$P/package.json" > "$P/p.tmp" && mv "$P/p.tmp" "$P/package.json"
S=sess-3; b=$(start)
yes_ "stale: index flags it" grep -qE 'command-mocha .*stale: test/support/env\.js gone, maybe test/support/setup\.js' "$P/.say-once/INDEX.md"
yes_ "stale: log has it" grep -q 'stale command-mocha: test/support/env.js no longer exists; maybe test/support/setup.js' "$P/.say-once/log.md"
yes_ "stale: briefing names it" has "$b" 'stale'
yes_ "stale: briefing names the file and the replacement" has "$b" 'test/support/env.js, which no longer exists.*test/support/setup.js'
yes_ "stale: the lesson stays active" grep -qx 'status: active' "$F"
out=$(bash_ 'mocha test/req.query.js')
yes_ "stale: at the point of use the note comes with the rule" has "$out" 'test/support/env.js, which no longer exists'
S=sess-4; b=$(start)
no_ "told once: not in the next briefing" has "$b" 'stale'
yes_ "told once: still in the index" grep -q 'stale:' "$P/.say-once/INDEX.md"
yes_ "told once: logged once" eval "[ \$(grep -c 'stale command-mocha' '$P/.say-once/log.md') = 1 ]"

# ---- the file comes back: the flag clears
g mv test/support/setup.js test/support/env.js
S=sess-5; start >/dev/null
no_ "fresh: index clear" grep -q 'stale:' "$P/.say-once/INDEX.md"
yes_ "fresh: logged" grep -q 'fresh command-mocha' "$P/.say-once/log.md"

# ---- a committed rename is found too
repo; S=c1; teach
g mv test/support/env.js test/support/boot.js; g commit -qm mv
S=c2; start >/dev/null
yes_ "committed rename: suggested" grep -q 'maybe test/support/boot.js' "$P/.say-once/INDEX.md"

# ---- no git: a unique file of the same name elsewhere
repo; S=u1; teach; rm -rf "$P/.git"
mkdir -p "$P/spec"; mv "$P/test/support/env.js" "$P/spec/env.js"
S=u2; start >/dev/null
yes_ "same name: suggested" grep -q 'maybe spec/env.js' "$P/.say-once/INDEX.md"

# ---- two candidates: flag, no suggestion
repo; S=a1; teach; rm -rf "$P/.git"
mkdir -p "$P/a" "$P/b"; cp "$P/test/support/env.js" "$P/a/env.js"; mv "$P/test/support/env.js" "$P/b/env.js"
S=a2; start >/dev/null
yes_ "ambiguous: flagged" grep -q 'stale: test/support/env.js gone' "$P/.say-once/INDEX.md"
no_ "ambiguous: no suggestion" grep -q 'maybe' "$P/.say-once/INDEX.md"

# ---- a script renamed, same command: suggested
repo; S=s1; teach
printf '{\n  "name": "x",\n  "scripts": {\n    "test:unit": "mocha --require test/support/env --check-leaks test/",\n    "lint": "eslint ."\n  }\n}\n' > "$P/package.json"
S=s2; start >/dev/null
yes_ "script renamed: flagged with the new name" grep -q 'stale: script test gone, maybe script test:unit' "$P/.say-once/INDEX.md"

# ---- an ended lesson isn't checked
repo; S=e1; teach
printf -- '---\nid: x\nscope: always\nlevel: note\nrefs: gone/away.js\nends: date 2000-01-01\nstatus: active\n---\n\nr\n' > "$P/$L/x.md"
S=e2; start >/dev/null
no_ "ended: not flagged" grep -q 'gone/away.js' "$P/.say-once/INDEX.md"
