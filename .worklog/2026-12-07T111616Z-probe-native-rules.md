**Their words:**
Okay. Second thing, I'm thinking of .claude/rules with a path from matter, sorry, for folder rules. Since it loads natively, does it loads with these flags only when matching file is read? And if a rule file is created mid-session, is it picked up in the session? If not, I'll deliver scoped rules through hook instead.

**What I did:**
I read the Claude Code memory and hooks docs on rules and the InstructionsLoaded event. I extended the throwaway probe to log InstructionsLoaded (file, load reason, trigger file) and to create or edit rule files from a PostToolUse hook, and added a runner script with the exact try-plugin flags. I ran four headless sessions in nsit-lab/app with probe rules in its .claude/rules:
1. A paths-scoped rule loaded only when lib/express.js was read, not at start and not on Readme.md; the unscoped rule loaded at session start.
2. A scoped rule created by a hook mid-session loaded on the next matching read; an unscoped rule created mid-session never loaded.
3. An edit made in the PostToolUse hook of the triggering read was injected in its edited form.
4. An edit made after the rule had loaded did not re-fire InstructionsLoaded, but the transcript shows Claude Code injected a "changed on disk" reminder with the new content.
The logs also showed every rule in the user-level rules folder loading (common at start, typescript on the lib read) despite --setting-sources project,local. I removed the probe .claude and .say-once-probe folders from the lab app afterwards.

**Files changed:** solution/hooks/hooks.json, solution/probe/probe.sh, solution/probe/run.sh (all throwaway, not committed)

**Where it stands:** done; deleting a loaded rule mid-session and interactive mode are not probed.
