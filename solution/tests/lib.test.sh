# The library: JSON in and out, the scrubber, shell segments, scopes.
. "$(dirname "$0")/helpers.sh"
. "$SOLUTION/lib/json.sh"
. "$SOLUTION/lib/scrub.sh"
. "$SOLUTION/lib/scope.sh"

# ---- json
J='{"session_id":"abc-1","tool_input":{"command":"echo \"hi\" | grep \"h\"","description":"say \"command\": x"},"stop_hook_active":false}'
eq "json: nested string with escaped quotes" 'echo "hi" | grep "h"' "$(printf '%s' "$J" | so_json_get command)"
eq "json: top-level string" 'abc-1' "$(printf '%s' "$J" | so_json_get session_id)"
eq "json: literal" 'false' "$(printf '%s' "$J" | so_json_get stop_hook_active)"
eq "json: a key-like text inside a string is not a key" 'say "command": x' "$(printf '%s' "$J" | so_json_get description)"
eq "json: spaces after the colon" 'v' "$(printf '%s' '{ "k" :  "v" }' | so_json_get k)"
eq "json: escapes" "$(printf 'a\nb\tc\\d/e')" "$(printf '%s' '{"k":"a\nb\tc\\d\/e"}' | so_json_get k)"
eq "json: \\u for ASCII" 'a<b' "$(printf '%s' '{"k":"a<b"}' | so_json_get k)"
eq "json: UTF-8 passes through" 'Στέλιος' "$(printf '%s' '{"k":"Στέλιος"}' | so_json_get k)"
no_ "json: a missing key fails" sh -c "printf '%s' '{\"a\":\"b\"}' | (. '$SOLUTION/lib/json.sh'; so_json_get zz)"
T=$(printf 'say "x" \\ y\n\tz')
eq "json: so_json_str round trip" "$T" "$(printf '{"k":%s}' "$(so_json_str "$T")" | so_json_get k)"

# ---- scrub
P=$(new_project)
k1="sk-ant-""api03-$(printf 'A%.0s' 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22)"
k2="ghp_""$(printf 'b%.0s' 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31)"
printf 'DB_PASSWORD="hunter2-long-value"\nexport API_TOKEN=tok_9f8e7d6c5b\nSHORT=abc\n# COMMENTED=not-a-value-here\n' > "$P/.env"
printf 'STAGE_SECRET=stage-secret-value\n' > "$P/.env.staging"
in="use $k1 and $k2, db hunter2-long-value, tok_9f8e7d6c5b, stage-secret-value, abc stays"
outp=$(printf '%s' "$in" | so_scrub "$P")
no_ "scrub: anthropic key removed" has "$outp" "sk-ant-"
no_ "scrub: github token removed" has "$outp" "ghp_"
no_ "scrub: .env value removed" has "$outp" "hunter2-long-value"
no_ "scrub: exported .env value removed" has "$outp" "tok_9f8e7d6c5b"
no_ "scrub: .env.* value removed" has "$outp" "stage-secret-value"
yes_ "scrub: short .env value kept" has "$outp" "abc stays"
yes_ "scrub: marks what it removed" has "$outp" '\[redacted\]'
eq "scrub: plain text unchanged" "Run single files with npx mocha." "$(printf '%s' 'Run single files with npx mocha.' | so_scrub "$P")"
eq "scrub: keeps lines" "$(printf 'a\nb')" "$(printf 'a\nb\n' | so_scrub "$P")"

# ---- shell segments
seg() { printf '%s' "$1" | so_segments | paste -sd '#' -; }
eq "segments: pipe and redirect" "npm test 2 >&1#tail -40" "$(seg 'npm test 2>&1 | tail -40')"
eq "segments: && and ||" "cd lib#npm test#echo no" "$(seg 'cd lib && npm test || echo no')"
eq "segments: ; inside quotes stays" "echo a;b#ls" "$(seg "echo 'a;b' ; ls")"
eq "segments: leading VAR=value dropped" "npm test" "$(seg 'FOO=1 BAR="x y" npm test')"
eq "segments: newline and background" "sleep 1#npm test#ls" "$(seg "$(printf 'sleep 1 &\nnpm test\nls')")"
eq "segments: subshell parens" "npm test" "$(seg '( npm test )')"
eq "segments: pnpm is its own word" "pnpm --version" "$(seg 'pnpm --version')"

# ---- shell words: one per line, U for unquoted, Q for quoted
wds() { printf '%s' "$1" | so_words | paste -sd '#' -; }
eq "words: plain and quoted" 'U grep#U -rn#Q examples#U lib' "$(wds 'grep -rn "examples" lib')"
eq "words: redirect target" 'U cat#U >#U examples/a.js#U ls' "$(wds 'cat > examples/a.js; ls')"
eq "words: quoted path with a space" 'U cat#Q a b/c' "$(wds "cat 'a b/c'")"

# ---- command match
yes_ "match: npm test" so_cmd_match "npm test" "npm test"
yes_ "match: npm test with args" so_cmd_match "npm test" "npm test -- test/app.js"
no_ "match: npm testing" so_cmd_match "npm test" "npm testing"
no_ "match: pnpm test" so_cmd_match "npm test" "pnpm test"
no_ "match: npm run lint" so_cmd_match "npm test" "npm run lint"
yes_ "match: one-word scope" so_cmd_match "git" "git push origin main"

# ---- slug, scope
eq "slug" "examples-health-check" "$(so_slug 'Examples/Health  Check!')"
long=$(so_slug "$(printf 'word %.0s' 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15)")
yes_ "slug: 50 characters at most" [ "${#long}" -le 50 ]
no_ "slug: no dash at the end" has "$long" '-$'
eq "slug: nothing usable" "lesson" "$(so_slug 'Στέλιος!')"
eq "rule id: first 4 words, small ones left out" "release-notes-go-history" "$(so_rule_id 'Release notes go in History.md.')"
eq "rule id: short rule" "never-force-push" "$(so_rule_id 'Never force-push.')"
rid=$(so_rule_id 'Authorization headers carry the registry token as a bearer token from process.env')
yes_ "rule id: 30 characters at most" [ "${#rid}" -le 30 ]
no_ "rule id: cut at a word" has "$rid" '-$'
eq "rule id: nothing usable" "lesson" "$(so_rule_id 'Στέλιος!')"
eq "scope: folder with slash" "folder examples" "$(so_norm_scope 'folder examples/')"
eq "scope: folder ./x/**" "folder examples/a" "$(so_norm_scope 'folder ./examples/a/**')"
eq "scope: command" "command npm test" "$(so_norm_scope 'command  npm   test')"
eq "scope: command in backticks" "command npm test" "$(so_norm_scope 'command `npm test`')"
eq "scope: always" "always" "$(so_norm_scope 'always')"
eq "scope: project means always" "always" "$(so_norm_scope 'project')"
eq "scope: empty is unsaid" "unsaid" "$(so_norm_scope '')"
eq "scope: unsaid" "unsaid" "$(so_norm_scope 'unsaid')"
eq "scope: nonsense is unsaid" "unsaid" "$(so_norm_scope 'wherever')"
eq "scope: folder outside the project is refused" "unsaid" "$(so_norm_scope 'folder ../other')"
eq "scope: path, a protected file" "path History.md" "$(so_norm_scope 'path `History.md`')"
eq "scope: path, a protected folder" "path lib/router" "$(so_norm_scope 'path ./lib/router/')"
eq "scope: path outside the project is refused" "unsaid" "$(so_norm_scope 'path /etc/hosts')"
eq "scope: dir still means folder" "folder test" "$(so_norm_scope 'dir test')"

inf() { printf '%s' "$1" | so_infer_scope; }
eq "infer: nothing touched" "always" "$(inf '')"
eq "infer: one file" "folder examples/a" "$(inf 'examples/a/index.js')"
eq "infer: common folder" "folder lib" "$(inf "$(printf 'lib/view.js\nlib/router/index.js')")"
eq "infer: no common folder" "always" "$(inf "$(printf 'lib/view.js\ntest/app.js')")"
eq "infer: top-level file" "always" "$(inf 'README.md')"
eq "infer: duplicates" "folder lib/router" "$(inf "$(printf 'lib/router/a.js\nlib/router/a.js')")"
