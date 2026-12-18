# Edge for Linux Implementation Plan

**Spec:** `docs/superpowers/specs/2026-12-19-edge-linux-design.md`

## Review Focus
- Upstream `magnitude-desktop` already installed: the installer says so and changes nothing (test in Task 2).
- Download does not match the release checksum: nothing is installed (Task 2).
- Latest release has no package for this machine: clear failure (Task 2).
- Machine without GPU drivers: the app starts and uses the CPU (Task 3 runs on such a machine).
- Unsupported distribution or CPU: clear failure (Task 2).

## Tasks
- [ ] 1. Rename the Linux package to `edge-local` and brand it Edge (release, daemon-management, cli, launcher).
      Check: `packages/release`, `packages/daemon-management`, `packages/launcher`, `cli` tests.
- [ ] 2. `linux/install.sh` (install and update) with `linux/install.test.sh` against a stub release.
- [ ] 3. `scripts/build-edge-linux.ts` and `.github/workflows/edge-linux.yml`: x64 and arm64, engine, `.deb`, `.rpm`,
      install on the runner, launch under Xvfb, screenshot.
- [ ] 4. Compare the screenshots with the design and fix differences.
- [ ] 5. README: Linux install.
