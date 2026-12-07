**Their words:**
That's great. Let's write now the docs/design.md from all that. I believe it's not ideally not that huge file, around 150 lines, where files lift and why, the lessons format with one example, what each hook does, which interpreter, and why. Then docs/scenarios.md, two scenarios per job from the README, plus two for secrets, each with the exact sentences I type, what I do between sessions, and what must be true after. They run on the nsit-lab/app, so use real paths and commands, commit as docs, design and scenarios, and push.

**What I did:**
I checked facts in nsit-lab/app first: master is the branch, package-lock.json is gitignored, `npm ci` fails with EUSAGE because there is no lockfile, `node test/req.query.js` fails while `npx mocha test/req.query.js` passes, and lib/utils.js has compileETag. I wrote docs/design.md (166 lines): principles, where files live and why, lesson format with one example, capture, recall, adoption, enforcement, hooks table, interpreter, scrubber, and an Open list of unmeasured items. Where the person hadn't decided (lesson folder split, retirement threshold of 20, .env length floor of 8, pairing failures within the same turn) I wrote my choice and marked the folder split as unconfirmed. I wrote docs/scenarios.md (255 lines): a reset block, two scenarios per job and two for secrets with typed sentences, between-session commands and checks, marking those that depend on unmeasured behaviour. No literal secret is in either file. ./check shows only the 2 expected FAILs. I committed both docs and eight work log entries as "docs: design and scenarios" (e604051) and pushed to origin main.

**Files changed:** docs/design.md, docs/scenarios.md

**Where it stands:** done; this entry goes in with the next commit.
