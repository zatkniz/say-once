# JSON in and out with awk and sed only: bash 3.2 has no JSON, and jq is not on every machine
# (docs/platform-findings.md #4). One path everywhere, so the same input gives the same files.

# so_json_get KEY < JSON
# Prints the value of the first KEY in the document: a string decoded, or a literal (true, 12) as is.
# A key is a quoted name right after { or , : the same text inside a string has escaped quotes,
# so it never matches. Fails when the key is missing.
so_json_get() {
  LC_ALL=C awk -v k="$1" '
    function hexval(h,   i, c, v) {
      v = 0
      for (i = 1; i <= 4; i++) { c = index("0123456789abcdef", tolower(substr(h, i, 1))); if (!c) return -1; v = v * 16 + c - 1 }
      return v
    }
    { s = s (NR > 1 ? "\n" : "") $0 }
    END {
      pat = "\"" k "\""; n = length(s); from = 1
      while (1) {
        i = index(substr(s, from), pat); if (!i) exit 1
        p = from + i - 1; from = p + 1
        b = p - 1; while (b > 0 && substr(s, b, 1) ~ /[ \t\r\n]/) b--
        if (b < 1 || (substr(s, b, 1) != "{" && substr(s, b, 1) != ",")) continue
        q = p + length(pat); while (substr(s, q, 1) ~ /[ \t\r\n]/) q++
        if (substr(s, q, 1) != ":") continue
        q++; while (substr(s, q, 1) ~ /[ \t\r\n]/) q++
        if (substr(s, q, 1) != "\"") {                       # literal
          v = substr(s, q); if (match(v, /[,}\] \t\r\n]/)) v = substr(v, 1, RSTART - 1)
          printf "%s", v; exit 0
        }
        q++; out = ""
        while (q <= n) {
          rest = substr(s, q)
          if (!match(rest, /[\\"]/)) exit 1                  # unterminated string
          out = out substr(rest, 1, RSTART - 1); q += RSTART - 1
          if (substr(s, q, 1) == "\"") { printf "%s", out; exit 0 }
          d = substr(s, q + 1, 1)
          if (d == "n") out = out "\n"
          else if (d == "t") out = out "\t"
          else if (d == "r") out = out "\r"
          else if (d == "b" || d == "f") out = out
          else if (d == "u") {
            v = hexval(substr(s, q + 2, 4))
            if (v > 0 && v < 128) out = out sprintf("%c", v); else out = out "\\u" substr(s, q + 2, 4)
            q += 4
          }
          else out = out d
          q += 2
        }
        exit 1
      }
    }'
}

# so_json_str TEXT: TEXT as a JSON string, quotes included. Control characters other than tab and
# newline are dropped.
so_json_str() {
  printf '"'
  printf '%s' "$1" | LC_ALL=C tr -d '\000-\010\013-\037' |
    LC_ALL=C sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/	/\\t/g' |
    LC_ALL=C awk 'NR > 1 { printf "\\n" } { printf "%s", $0 }'
  printf '"'
}
