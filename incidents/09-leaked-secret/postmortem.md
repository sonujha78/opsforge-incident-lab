# Incident 09: Credentials committed by mistake

## Summary
A file containing cloud credentials was committed to a branch and pushed. This was a simulated incident in my lab: I generated random, fake values in the format of an AWS access key ID and secret access key (they belong to no account), put them in `app/settings_old.py`, committed on a test branch and pushed. GitHub rejected the push, so the secrets never reached the remote repository.

## Impact
None. The push was declined with error `GH013` (push protection), and afterwards I confirmed that the remote had no such branch (`git ls-remote` returned zero matches). The commit existed only in my local repository until I deleted the branch. With real credentials, the response would have been the same plus immediate revocation and rotation.

## Detection
GitHub push protection detected two secrets in commit `6a520ca` during the push itself: an Amazon AWS access key ID (`app/settings_old.py`, line 2) and an Amazon AWS secret access key (line 3). Detection happened before any CI run, so my own CI secret scan (Trivy, on pull requests) was not exercised and I cannot say whether it would have caught this. I did not time the detection; it was part of the push response.

## Investigation
1. Read the rejection message: it names the type of each secret, the commit, the file and the line.
2. Checked the current branch and deleted the local branch that held the commit.
3. Verified the remote: no such branch, so nothing to clean up there.

## Root cause
Nothing on my machine stopped a file with credentials from being committed. The only protection was on the provider side at push time.

## Fix
Deleted the local branch containing the commit. For real credentials the order matters: first revoke and rotate them (they must be treated as compromised the moment they leave the machine, even if removed later), then clean the history if needed.

What I did not test: I planned to check whether a commit stays reachable on GitHub after its branch is deleted. Because the push was rejected, the commit never arrived and that question could not be tested in this run, so I make no claim about it.

## Prevention
1. Added a local `pre-commit` hook (`.githooks/pre-commit`) that blocks a commit when the added lines match four patterns: AWS access key ID, AWS secret access key assignment, private key header and GitHub personal access token.
2. Tested it before relying on it: a fake AWS pair was blocked (exit 1), a fake private-key header was blocked (exit 1), and a normal commit passed (exit 0).
3. My first version had a bug: the private-key pattern starts with dashes, so `grep` treated it as an option, printed `unrecognized option`, and that pattern never matched. My first test only used AWS values, so it passed anyway. I found the error message in the output, fixed it with `grep -e`, and added a test for that pattern. Lesson: test every rule of a detector, not just one.

Limits I want to be upfront about:
- The hook knows only four patterns. A secret in any other format (for example a custom password) passes.
- It can be bypassed with `git commit --no-verify`, and the hooks path is a local setting that every clone must enable (`git config core.hooksPath .githooks`).
- GitHub push protection only covers known provider formats, and I do not know whether my CI scan would have caught this.
- Nothing scans history that was committed before these checks existed.

## Interview answer (60 seconds)
In my lab I simulated committing fake cloud credentials and pushing them. GitHub's push protection rejected the push and named the exact commit, file and lines, so nothing reached the remote and I verified that. I deleted the local branch. If the keys had been real, I would first revoke and rotate them, because a secret is compromised once it leaves the machine, and only then clean history. I also added a local pre-commit hook for the most common secret formats. When I tested it I found a bug in my own work: one pattern started with dashes and grep read it as an option, so it silently never matched, and my first test did not cover it. I fixed it and tested each pattern. I would also say plainly that regex hooks and provider scanning catch known formats only, so rotation and least-privilege credentials matter more than detection.
