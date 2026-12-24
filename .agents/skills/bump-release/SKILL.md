---
name: bump-release
description: Bumps the version, runs the tests, commits and pushes to the default branch, and publishes a GitHub release with make release. Use when asked to bump the version, cut or publish a release, or /bump-release.
---

# Bump and release

`make bump-release` does the whole release through `scripts/bump-release.sh`. The user asking for a release is the go-ahead for its commit and push to the default branch.

1. **Pick the bump.** Patch unless the user names `minor`, `major` or a version.
2. **Check the tools.** The script looks for `gox`, `github-release` and `GITHUB_TOKEN`, which is all `make release` needs; `make deps` installs the first two.
3. **Release.** Run it in the background, since the builds are slow:

   ```bash
   make bump-release              # patch
   make bump-release BUMP=minor   # or major, or v1.2.3
   make bump-release DRY_RUN=1    # checks and tests only, on any branch
   ```

   Done when it prints `Released <version>`. The script refuses a dirty tree, any branch but the default one, and failing tests; report the refusal and let the user decide.
4. **Verify.** Two workflows start; watch their runs for the new tag at the same time. Done when all of these hold, or you have reported what failed:
   - `Docker` succeeded (the tag starts it; it publishes the image to `ghcr.io`).
   - `Deploy` succeeded, and its log ends with `deployed <version>` (it installs the release on the VPS, see `docs/deploy-vps.md`).
   - `gh release view <version>` lists the archives.

**If `make release` fails**, the version commit is already pushed. Fix the cause and run `make release` alone; `make bump-release` again would skip a version.
