---
name: tidy
description: Lists say-once's proposed edits to the project's instruction files and lessons, or applies or rejects one by number. Use when the person runs /say-once:tidy or asks what say-once proposes.
argument-hint: "[list | apply <n> [keep <line>]... | reject <n>...]"
allowed-tools: Bash(/bin/bash ${CLAUDE_PLUGIN_ROOT}/hooks/say-once-tidy *)
---

!`/bin/bash "${CLAUDE_PLUGIN_ROOT}/hooks/say-once-tidy" "${CLAUDE_PROJECT_DIR}" $ARGUMENTS`

Tell the person the result above in a line or two, in your own words. Change no file yourself: say-once already made the edit, or made none.
