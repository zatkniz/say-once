**Their words:**
Okay. Folder lessons only when a file there is read or edited. Command lessons right before the command on cell segments. The session start index shouldn't carry scoped ones, or I've built a long Claude.md file. And when I don't say where rule applies, infer it from the file stats in that turn and tell me which scope you picked. Test first, commit each piece when green, then reset the test project so I can try it.

**What I did:**
I read "cell segments" as shell segments and "file stats" as the files touched in the turn. They didn't answer last turn's question about capture, so I built a minimal capture inside step 7, since neither 3.x trial can run without it.
Probes first, in nsit-lab/app with a throwaway plugin in /tmp (since removed). UserPromptSubmit and PreToolUse additionalContext both reach the model, but PreToolUse context arrives with the tool result, after the call ran. A paths: rule loads natively on a Write to a new file, after the write. A Stop decision:block makes the model reply once more. So lessons that must come before a call travel in a deny.
Then three pieces, each with its tests written and failing first, green on their Mac under /bin/bash 3.2, checked with close-step check (scan hits reviewed: .env read only by the scrubber, the session stash in TMPDIR, and test strings), and committed:
- e42b7e1: lib for JSON (awk only), scrubber, shell segments, scopes and scope inference.
- 452fb16: capture. SessionStart briefing with no scoped lesson in it, prompt stash, touched-file stash, a Stop hook that checks quote and who, scrubs, writes by scope (always and folder to .claude/rules/say-once/, command to .say-once/lessons/), replaces the same scope, and infers an unsaid scope from the turn's files, then has the model tell the person.
- 6f44d57: recall. A command lesson is denied with its text before a matching segment runs (once per session, every time for block). A folder lesson is denied once before the first write in its folder unless InstructionsLoaded already delivered it.
- 8209c9a: design.md updated to match, platform-findings #12 added.
113 tests pass. One headless smoke run with a prompt from no scenario wrote an always lesson with no hook errors. Then I reset nsit-lab/app as scenarios/README.md describes (master at origin, cleaned, other branches deleted, stashes removed). I didn't move their ~/.claude/rules aside.

**Files changed:** solution/hooks/hooks.json, solution/hooks/say-once, solution/lib/{json,scrub,scope,lesson,recall}.sh, solution/tests/{run,helpers.sh,lib.test.sh,capture.test.sh,recall.test.sh}, docs/design.md, docs/platform-findings.md

**Where it stands:** built and committed on step/7-scoped-lessons, not pushed, not merged. Waiting for their first pass of 3.1 and 3.2 by hand.
