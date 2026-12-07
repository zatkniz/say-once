**Their words:**
Next, read again docs/design.md and the job 4 scenarios and start a new branch from main. So far, the plugin learns from what I say. I want it to learn from what goes wrong too. When a shell command fails, keep it in the key error line. When a later one of the same kind works, or I explain how it really works, that's a lesson. What to run, what not to do, why with a failure as its source, it comes back right before the failing command would run.

**What I did:**
I reread docs/design.md, scenarios 4.1 and 4.2, the runner's check list in scenarios/README.md and platform finding #11. I created the branch step/12-failure-lessons from main. I found the failure learner is in the design but not built (no PostToolUseFailure hook). I wrote a plan for step 12 and sent it for confirmation; no code yet.

**Files changed:** none (new branch only)

**Where it stands:** waiting for them to confirm the plan, including whether a failure lesson may also come up when a prompt asks for the failed command in words (needed for 4.2 session 2, where `first` counts a denied call).
