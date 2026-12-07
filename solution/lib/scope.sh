# Scopes: where a lesson applies. Canonical forms, one per line:
#   always              the whole project
#   folder <path>       a folder, relative to the project, no trailing slash
#   command <words>     a shell command: its first word and any fixed arguments
#   unsaid              the person didn't say; say-once infers it (so_infer_scope)

# so_segments < COMMAND
# One line per simple command, split on ; && || | & and newlines outside quotes, quotes removed,
# words separated by one space, leading VAR=value words dropped. Redirections become their own
# words, so "npm test>out" starts with "npm test" too.
so_segments() { so_shell_split segments; }

# so_words < COMMAND
# Every word of every segment, one per line, prefixed "U " when it had no quotes and "Q " when it
# had some. Folder recall uses it to see paths a shell command reads or writes.
so_words() { so_shell_split words; }

so_shell_split() {
  LC_ALL=C awk -v mode="$1" '
    function endtok() {
      if (tok != "") { toks[++nt] = tok; if (mode == "words") print (tq ? "Q " : "U ") tok }
      tok = ""; tq = 0
    }
    function endseg(   i, j, line) {
      endtok()
      if (mode == "segments") {
        for (i = 1; i <= nt && toks[i] ~ /^[A-Za-z_][A-Za-z0-9_]*=/; i++) ;
        line = ""
        for (j = i; j <= nt; j++) line = line (line == "" ? "" : " ") toks[j]
        if (line != "") print line
      }
      nt = 0
    }
    { s = s (NR > 1 ? "\n" : "") $0 }
    END {
      n = length(s); sq = 0; dq = 0; tok = ""; nt = 0
      for (i = 1; i <= n; i++) {
        c = substr(s, i, 1)
        if (sq) { if (c == "\047") sq = 0; else tok = tok c; continue }
        if (dq) {
          if (c == "\\" && i < n) { i++; tok = tok substr(s, i, 1); continue }
          if (c == "\"") dq = 0; else tok = tok c
          continue
        }
        if (c == "\\" && i < n) { i++; d = substr(s, i, 1); if (d != "\n") tok = tok d; continue }
        if (c == "\047") { sq = 1; tq = 1; continue }
        if (c == "\"") { dq = 1; tq = 1; continue }
        if (c == " " || c == "\t" || c == "(" || c == ")") { endtok(); continue }
        if (c == "\n" || c == ";") { endseg(); continue }
        if (c == "|") { endseg(); if (substr(s, i + 1, 1) == "|" || substr(s, i + 1, 1) == "&") i++; continue }
        if (c == "&") {
          if (substr(s, i + 1, 1) == "&") { endseg(); i++; continue }
          if (tok ~ /[<>]$/ || substr(s, i + 1, 1) == ">") { tok = tok c; continue }   # >&1, &>file
          endseg(); continue                                                        # background
        }
        if (c == ">" || c == "<") { if (tok != "" && tok !~ /[<>&]$/) endtok(); tok = tok c; continue }
        tok = tok c
      }
      endseg()
    }'
}

# so_cmd_match SCOPE_WORDS SEGMENT: true when the segment is that command, with or without more
# arguments. "npm" never matches "pnpm", "npm test" never matches "npm testing".
so_cmd_match() {
  [ "$2" = "$1" ] && return 0
  case "$2" in "$1 "*) return 0 ;; esac
  return 1
}

# so_slug TEXT: lowercase ASCII words joined by dashes, 50 characters at most; "lesson" if nothing is left.
so_slug() {
  local s
  s=$(printf '%s' "$1" | LC_ALL=C tr 'A-Z' 'a-z' | LC_ALL=C sed -E -e 's/[^a-z0-9]+/-/g' -e 's/^-+//' |
    cut -c1-50 | sed -E 's/-+$//')
  [ -n "$s" ] || s=lesson
  printf '%s' "$s"
}

# so_rule_id TEXT: the short part of an always lesson's id: the rule's first 4 words, small words
# (the, to, in...) left out, 30 characters at most, cut at a word. "lesson" if nothing is left.
so_rule_id() {
  local s
  s=$(so_slug "$1" | tr '-' '\n' |
    LC_ALL=C grep -vxE 'a|an|the|to|of|in|on|at|for|and|or|with|that|this|it|its|is|are|be|by|as|from' |
    head -4 | paste -sd- -)
  while [ ${#s} -gt 30 ]; do
    case "$s" in *-*) s=${s%-*} ;; *) s=$(printf '%s' "$s" | cut -c1-30) ;; esac
  done
  [ -n "$s" ] || s=lesson
  printf '%s' "$s"
}

# so_norm_scope TEXT: the scope a <say-once> block gave, in canonical form.
so_norm_scope() {
  local s kind rest
  s=$(printf '%s' "$1" | tr '\t`"' '   ' | sed -E -e "s/'//g" -e 's/[[:space:]]+/ /g' -e 's/^ //' -e 's/ $//')
  kind=$(printf '%s' "${s%% *}" | LC_ALL=C tr 'A-Z' 'a-z')
  rest=""; case "$s" in *" "*) rest=${s#* } ;; esac
  case "$kind" in
    always|project|global) echo always ;;
    folder|dir|directory|path)
      rest=$(printf '%s' "$rest" | sed -E -e 's#^(\./)+##' -e 's#/\*\*?$##' -e 's#/+$##')
      case "$rest" in ''|/*|..|../*|*/..|*/../*|*' '*) echo unsaid ;; *) [ "$kind" = path ] && echo "path $rest" || echo "folder $rest" ;; esac ;;
    command|cmd) if [ -n "$rest" ]; then echo "command $rest"; else echo unsaid; fi ;;
    *) echo unsaid ;;
  esac
}

# so_infer_scope < PATHS: for a lesson whose scope the person didn't say. PATHS are the files touched
# in the turn, relative to the project. Their deepest common folder, or always when there is none.
so_infer_scope() {
  LC_ALL=C awk '
    NF == 0 { next }
    {
      d = $0; sub(/\/[^\/]*$/, "", d); if (d == $0) d = ""
      if (!seen++) { common = d; next }
      nc = split(common, A, "/"); nd = split(d, B, "/"); common = ""
      for (i = 1; i <= nc && i <= nd && A[i] == B[i]; i++) common = common (common == "" ? "" : "/") A[i]
    }
    END { if (common == "") print "always"; else print "folder " common }'
}
