# Signing the Windows release (SignPath)

The Windows installer is built on GitHub (`.github/workflows/release-windows.yml`) when a version tag is pushed, and can be
signed by SignPath (SignPath Foundation, free for open source). **Status: drafted, not yet used.** Until a SignPath project
exists the workflow builds an unsigned installer.

## How a release goes

1. `tools/release.sh --ci-windows` builds the Linux packages and checks the Android APKs here, pushes the tag `vX.Y.Z` and
   creates the GitHub release with the .debs and APKs.
2. The tag starts the workflow *Windows release*: it builds `mkbible.exe`, `mkbiblehelper.exe` and the command line tools
   with 64 bit Lazarus on a GitHub runner, **signs them** (SignPath request 1, configuration `programs`), builds the
   installer from the signed programs with Inno Setup, **signs the installer** (request 2, configuration `installer`) and
   attaches `mkbible-X.Y.Z-setup.exe` to the release. The workflow waits up to ten minutes for the release to exist.
3. Each signing request has to be approved by hand on signpath.io (once per request: two per release).

Without `--ci-windows` the old way still works: the installer is cross-built here under wine, unsigned, and attached by
`tools/release.sh`. A manual run of the workflow (Actions, *Windows release*, Run workflow) is a test: it builds, signs if
set up, keeps the installer as a build artifact for 30 days and attaches nothing.

## One-time setup once SignPath has approved the project

In SignPath: a project with the repository `https://github.com/mythicalkingdom/mkbible`, GitHub as its trusted build
system, two artifact configurations with the slugs `programs` and `installer` (the files in
`.signpath/artifact-configurations/` show what they hold; paste them into SignPath if it does not read them from the
repository), and a signing policy that verifies the origin and allows the branch/tags releases are made from.

In GitHub (Settings, Secrets and variables, Actions):

| kind | name | value |
|---|---|---|
| variable | `SIGNPATH_ORGANIZATION_ID` | the organization id (setting it switches signing on) |
| variable | `SIGNPATH_PROJECT_SLUG` | the project's slug |
| variable | `SIGNPATH_SIGNING_POLICY_SLUG` | the signing policy's slug (for example `release-signing`) |
| secret | `SIGNPATH_API_TOKEN` | the token of a SignPath user who may submit requests |

Also install the SignPath GitHub App on the repository if SignPath asks for it.

## Things to check on the first signed run

- SignPath may require version information (product name and version) in every signed .exe. The programs have none yet
  (no version resource in the Lazarus projects), and the installer's is Inno Setup's default. If a request is rejected for
  this, add `VersionInfoProductName`, `VersionInfoVersion` and so on to `installer/mkbible.iss`, and a version resource
  to `gui/mkbible.lpi`, `gui/mkbiblehelper.lpi` and the tools.
- The pinned actions (`@<commit>  # v4`) should be bumped now and then.
- Inno Setup comes from chocolatey unpinned; pin it (`--version`) once a build is known good.

## Code signing policy (for the project home page; add it once the application is approved)

> Free code signing provided by [SignPath.io](https://about.signpath.io), certificate by
> [SignPath Foundation](https://signpath.org).
>
> **Roles.** Author, reviewer and approver: the maintainer, markmay76. Contributions from others are reviewed by the
> maintainer before they are merged. Every signing request is approved by hand.
>
> **Privacy.** This program will not transfer any information to other networked systems unless specifically requested by
> the user or the person installing or operating it. (MKBible downloads Bible modules only when you ask it to.)
>
> **Build.** Signed files are built from the public source in this repository by GitHub Actions on GitHub's own runners.
> Uninstall like any program: Settings, Apps, MKBible. The uninstaller leaves your settings and modules alone.
