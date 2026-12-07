**Their words:** Perfect just three things before merging, add a short section on how each job is done with the files that does it, add requirements hot to uninstall and know limits and finally the unit tests also pass on my mac under bash 3.2 all of them sa say that, then merge it and i will push

**What I did:** I added README sections: how each job is done with the files that do it, requirements (the Claude Code version 2.1.327 is from the trial stream), uninstall (command checked against the Claude Code plugin docs, plus which project files to delete), and known limits. I changed the test line to say all unit tests pass under macOS /bin/bash 3.2 (their result) and bash 5.1 here. ./check: 1 FAIL (claude plugin validate, can't run here), 0 WARN. I committed on docs/readme-results and merged it into main with a merge commit. I didn't push.

**Files changed:** README.md

**Where it stands:** done; waiting for them to push main. claude plugin validate is still unconfirmed from here.
