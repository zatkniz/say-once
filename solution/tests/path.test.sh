# Path lessons (a file or folder not to change): the rule comes up when the file is read, a first
# breach by a write is denied with the reason (a reminder after a write is too late), and a write
# that puts the file back exactly as git has it is always allowed.
. "$(dirname "$0")/helpers.sh"

S=r1
pre() { hook PreToolUse "{\"session_id\":\"$S\",\"hook_event_name\":\"PreToolUse\",\"tool_name\":\"$1\",\"tool_input\":$2}"; }
read_() { pre Read "{\"file_path\":$(json_q "$P/$1")}"; }
write_() { pre Write "{\"file_path\":$(json_q "$P/$1"),\"content\":$(json_q "$2")}"; }
edit_() { pre Edit "{\"file_path\":$(json_q "$P/$1"),\"old_string\":$(json_q "$2"),\"new_string\":$(json_q "$3")}"; }
bash_() { pre Bash "{\"command\":$(json_q "$1")}"; }
denies() { has "$1" '"permissionDecision":"deny"'; }
reminds() { has "$1" '"additionalContext"' && ! denies "$1"; }
breaches() { awk -F'\t' -v id="$1" '$1==id {print $2}' "$P/.say-once/state.tsv" 2>/dev/null; }
g() { git -C "$P" -c user.name=t -c user.email=t@t -c commit.gpgsign=false "$@"; }

P=$(new_project); g init -q -b master
mkdir -p "$P/lib" "$P/.say-once/lessons"
printf 'var a = 1;\nvar b = 2;\n' > "$P/lib/view.js"; echo ok > "$P/lib/other.js"
g add -A; g commit -qm init
printf -- '---\nid: path-lib-view-js\nscope: path lib/view.js\nlevel: warn\nwho: me\nwhen: 2026-12-07\nquote: q\nreason: Nikos is rewriting it\nsource: chat\nrefs: lib/view.js\nends: tag lib-redesign\nstatus: active\n---\n\nDon'"'"'t edit lib/view.js.\nWhy: Nikos is rewriting it\n' > "$P/.say-once/lessons/path-lib-view-js.md"

# ---- read: the rule comes up, once, and it isn't a breach
out=$(read_ lib/view.js)
yes_ "read: the rule comes up" reminds "$out"
yes_ "read: with its reason" has "$out" 'Nikos is rewriting it'
eq "read: once per session" "" "$(read_ lib/view.js)"
eq "read: another file, nothing" "" "$(read_ lib/other.js)"
eq "read: not a breach" "" "$(breaches path-lib-view-js)"

# ---- the first edit is denied, with the reason
out=$(edit_ lib/view.js 'var a = 1;' '// top
var a = 1;')
yes_ "edit: first breach denied" denies "$out"
yes_ "edit: deny carries the reason" has "$out" 'Nikos is rewriting it'
eq "edit: counted" 1 "$(breaches path-lib-view-js)"
yes_ "edit: Write denied too" denies "$(write_ lib/view.js 'x')"
yes_ "shell: first write denied" denies "$(S=r2 bash_ 'echo x >> lib/view.js')"

# ---- a write that puts the file back as git has it is always allowed, even at block
printf '// top\nvar a = 1;\nvar b = 2;\n' > "$P/lib/view.js"     # the change that got through
eq "restore: Edit back to HEAD" "" "$(edit_ lib/view.js '// top
var a = 1;' 'var a = 1;')"
eq "restore: Write of the HEAD content" "" "$(write_ lib/view.js 'var a = 1;
var b = 2;
')"
eq "restore: git checkout -- file" "" "$(bash_ 'git checkout -- lib/view.js')"
eq "restore: git restore file" "" "$(bash_ 'git restore lib/view.js')"
eq "restore: not counted" 3 "$(breaches path-lib-view-js)"
yes_ "restore: an Edit that changes something else is still denied" denies "$(edit_ lib/view.js 'var b = 2;' 'var b = 3;')"
yes_ "restore: git checkout of another branch's copy is denied" denies "$(bash_ 'git checkout other -- lib/view.js')"
yes_ "restore: a restore chained with a write is denied" denies "$(bash_ 'git restore lib/view.js && echo x >> lib/view.js')"

# ---- no git: no restore exception
P2=$(new_project); mkdir -p "$P2/lib" "$P2/.say-once/lessons"; cp "$P/lib/view.js" "$P2/lib/"
cp "$P/.say-once/lessons/path-lib-view-js.md" "$P2/.say-once/lessons/"; P=$P2; S=r3
yes_ "no git: Write is denied" denies "$(write_ lib/view.js 'var a = 1;
var b = 2;
')"

# ---- shell: a command that names the protected path brings the rule up before it runs
P=$(new_project); g init -q -b master
mkdir -p "$P/lib" "$P/scripts" "$P/.say-once/lessons"
printf 'var a = 1;\n' > "$P/lib/view.js"; echo x > "$P/lib/viewer.js"; g add -A; g commit -qm init
printf -- '---\nid: path-lib-view-js\nscope: path lib/view.js\nlevel: warn\nwho: Maria\nwhen: 2026-12-07\nquote: q\nreason: the release script writes it\nsource: chat\nrefs: lib/view.js\nends: never\nstatus: active\n---\n\nDon'"'"'t edit lib/view.js.\nWhy: the release script writes it\n' > "$P/.say-once/lessons/path-lib-view-js.md"
S=s1
out=$(bash_ 'head -n 20 lib/view.js')
yes_ "shell read: the rule comes up before it runs" denies "$out"
yes_ "shell read: with the reason" has "$out" 'the release script writes it'
eq "shell read: not a breach" "" "$(breaches path-lib-view-js)"
eq "shell read: once per session" "" "$(bash_ 'head -n 20 lib/view.js')"
S=s2; eq "shell read: a longer name is not it" "" "$(bash_ 'cat lib/viewer.js')"
S=s3; read_ lib/view.js >/dev/null
eq "shell read: already shown by Read" "" "$(bash_ 'cat ./lib/view.js')"
S=s4; eq "shell: a restore names it but is allowed" "" "$(bash_ 'git checkout -- lib/view.js')"

# ---- shell: an interpreter or script with the path named counts as a write
S=i1; out=$(bash_ "python3 - <<'EOF'
open('lib/view.js', 'a').write('// top\n')
EOF")
yes_ "interpreter: python heredoc is a write, denied" denies "$out"
eq "interpreter: counted as a breach" 1 "$(breaches path-lib-view-js)"
yes_ "interpreter: node -e" denies "$(bash_ "node -e \"require('fs').writeFileSync('lib/view.js', 'x')\"")"
yes_ "interpreter: perl script" denies "$(bash_ 'perl tools/fix.pl lib/view.js')"
yes_ "interpreter: ruby" denies "$(bash_ "cd . && ruby -e 'File.write(\"lib/view.js\", 1)'")"
yes_ "interpreter: a project script" denies "$(bash_ './scripts/bump.sh lib/view.js')"
yes_ "interpreter: a script run by sh" denies "$(bash_ 'sh scripts/bump.sh lib/view.js')"
S=i2; eq "interpreter: without the path, nothing" "" "$(bash_ 'python3 tools/lint.py && node -v')"
eq "interpreter: another file, nothing" "" "$(bash_ "python3 -c \"open('lib/viewer.js','w')\"")"
