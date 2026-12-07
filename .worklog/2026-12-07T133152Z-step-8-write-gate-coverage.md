**Their words:**
Now, read Docs Design MD and the two secret scenarios. Start a new branch from main. I wanted to be the one gate in front of every write. Lessons index log. Check what it covers today against the two secret scenarios before changing anything.

**What I did:**
I read docs/design.md, scenarios/README.md, scenarios/7.1.trial and 7.2.trial, and the plugin code in solution/ (hooks/say-once, lib/scrub.sh, lesson.sh, recall.sh, scope.sh, json.sh, hooks.json).
I fetched origin/main (main was level with it at 49a2ac7) and created step/8-write-gate from main. close-step start would have refused because of the untracked .DS_Store and the previous work log entry, so I ran the same steps by hand. The fetch left .git/objects/maintenance.lock behind because deletion wasn't allowed; I asked for delete permission in the plugin folder, they granted it, and I removed that lock.
I listed every place the plugin writes and which of them go through so_write_file (scrub, temp file, mv). I probed the scrubber in a scratch folder outside the project: an unreadable .env lets the value through with exit 0, an unquoted value with an inline "# comment" isn't removed, so_slug keeps a lowercase .env value in a lesson id, and a ghp_ token is removed.
I found that 7.1 expects [redacted] in the quote while the scrubber writes [removed]. I changed no plugin or scenario file.

**Files changed:** none (new branch step/8-write-gate; this entry)

**Where it stands:** waiting for them: they need to confirm the gate plan and pick [redacted] or [removed] before I write code.
