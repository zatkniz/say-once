**Their words:**
The unit is a lesson, something I corrected or we agreed. One small markdown file per lesson. Inside the project, readable without any tool, because at the end, a model reads what we kept and checks why, where it came from, and where it applies. So each one has the rule, the reason, who said it, when, my words quoted, the scope, when it ends, and the level note, warn or block, plus a short index and an append only log.

**What I did:**
I checked this first design piece against docs/platform-findings.md and the README. I found no direct contradiction, and listed where it depends on choices or unmeasured behaviour: where the lesson files live (inside .claude/rules or not), only `paths` being honoured natively, new unscoped rules missing the current session, ending a loaded rule (deletion unmeasured), warn delivery (additionalContext unmeasured), bash 3.2 parsing of the frontmatter, and quoted words carrying secrets. I wrote nothing besides this entry.

**Files changed:** none (this log entry only)

**Where it stands:** waiting for their next piece and their answer on where lessons live.
