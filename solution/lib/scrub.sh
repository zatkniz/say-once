# The scrubber: every byte say-once writes goes through it first (docs/design.md, Scrubber).
# Two passes: anything shaped like a key (the patterns ./check uses), then every value of 8 or more
# characters found in the project's .env and .env.* files. Removed text becomes [removed].

# The key shapes from ./check, one ERE per line.
SO_KEY_PATTERNS='sk-(ant-)?[A-Za-z0-9_-]{20,}
(ghp|gho|ghs|ghu|ghr)_[A-Za-z0-9]{30,}
github_pat_[A-Za-z0-9_]{30,}
npm_[A-Za-z0-9]{30,}
AKIA[0-9A-Z]{16}
xox[abprs]-[A-Za-z0-9-]{10,}
-----BEGIN [A-Z ]*PRIVATE KEY-----
[Bb]earer [A-Za-z0-9._~+/-]{20,}'

# so_env_values PROJECT: one .env value per line, unquoted, 8 characters or more.
so_env_values() {
  local f
  for f in "$1"/.env "$1"/.env.*; do
    [ -f "$f" ] || continue
    LC_ALL=C sed -n -E 's/^[[:space:]]*(export[[:space:]]+)?[A-Za-z_][A-Za-z0-9_]*[[:space:]]*=[[:space:]]*//p' "$f" |
      LC_ALL=C sed -E -e 's/[[:space:]]+$//' -e "s/^\"(.*)\"\$/\\1/" -e "s/^'(.*)'\$/\\1/"
  done | LC_ALL=C awk 'length($0) >= 8' | LC_ALL=C sort -u
}

# so_scrub PROJECT < TEXT > TEXT
# Fails (non-zero, and the caller writes nothing) if any step fails.
so_scrub() {
  local p vals
  local -a sedargs
  while IFS= read -r p; do
    [ -n "$p" ] && sedargs+=(-e "s#$p#[removed]#g")
  done <<EOF
$SO_KEY_PATTERNS
EOF
  # user:password@ in URLs: keep the scheme and host, drop the credentials
  sedargs+=(-e 's#([a-z][a-z0-9+.-]*://)[^/[:space:]:@]+:[^/[:space:]@]+@#\1[removed]@#g')
  vals=$(so_env_values "$1") || return 1
  ( set -o pipefail
  LC_ALL=C sed -E "${sedargs[@]}" | SO_VALS="$vals" LC_ALL=C awk '
    BEGIN { n = split(ENVIRON["SO_VALS"], V, "\n") }
    {
      line = $0
      for (i = 1; i <= n; i++) {
        if (length(V[i]) < 8) continue
        out = ""
        while ((p = index(line, V[i])) > 0) { out = out substr(line, 1, p - 1) "[removed]"; line = substr(line, p + length(V[i])) }
        line = out line
      }
      print line
    }' )
}
