# AGENTS.md
**vexos-ai** — Install-only Nix flake (NixOS module + packaged shell CLI + Rust assistant panel and usage service + GNOME Shell extension + agent skills shipped here and linked by the consumer + managed agent safety policy), consumed as a flake input by vexos-nix. Languages: Nix, Bash (shellchecked), Rust, GJS (extension), Markdown (skills and docs); Bats for tests. Frameworks: NixOS module system (`nixosModules.default`, option set `programs.vexos-ai`), nixpkgs `writeShellApplication` and `buildRustPackage`, GTK4/libadwaita, Claude Code managed settings. Package manager(s): Nix flakes (`flake.nix` + `flake.lock`, sole input `nixpkgs` at `github:NixOS/nixpkgs/nixos-26.05`) and Cargo (`Cargo.lock`, built through Nix).

## Commands

All `nix` commands need Nix with flakes on Linux or WSL.

Build:
- `nix build` (builds `packages.<system>.default`; `writeShellApplication` runs shellcheck at build time, so this is the lint gate)
- `nix eval .#nixosModules.default --apply 'm: builtins.typeOf m'` (confirms the NixOS module evaluates; mirrors CI)

Test (one check at a time; use `x86_64-linux` unless you have an aarch64 builder):
- `nix build .#checks.x86_64-linux.policy` (the safety policy in `nix/policy.nix`: never apply, always ask)
- `nix build .#checks.x86_64-linux.contract` (the bats suite in `tests/contract/` against the CLI under stubs; verifies `docs/contract.md`)
- `nix build .#checks.x86_64-linux.core` (ACP core and view-model tests, plus clippy)
- `nix build .#checks.x86_64-linux.helper` (the D-Bus helper: its rules, and its tests on a private `dbus-daemon`, plus clippy)
- `nix build .#checks.x86_64-linux.usage` (the usage service, plus clippy)
- `nix build .#checks.x86_64-linux.panel` (the GTK panel builds and passes clippy)
- `nix build .#checks.x86_64-linux.module` (the NixOS module's assertions)
- `nix build .#checks.x86_64-linux.skills` (`programs.vexos-ai.skills` names exactly `vexos` and `vexos-diagnose`, each with a SKILL.md; and every `just` recipe and `/etc/nixos` side-file the skills name exists in `tests/fixtures/vexos-nix.json`)
- `nix build .#checks.x86_64-linux.extension` (the GNOME Shell extension as built, and the tests in `tests/extension/`)
- `nix develop -c cargo fmt --all --check`

Preflight (final gate): `scripts/preflight.sh` (package build, the checks above, module eval, rustfmt)
Fast verify (also run by the Stop hook): `scripts/preflight.sh`

## Repository

- Key directories:
  - `bin/` — `vexos-ai.sh`, the launcher and helpers; embedded into the package by `nix/package.nix`
  - `nix/` — `package.nix` (shellchecked CLI + desktop entry), `module.nix` (`programs.vexos-ai`), `policy.nix` (managed agent safety policy), `panel.nix`, `extension.nix`, `usage.nix`
  - `crates/` — Rust workspace: `vexos-ai-core` (ACP client), `vexos-ai-viewmodel` (panel rules, no GTK), `vexos-ai-helper` (headless D-Bus helper: who may call it, what a call may carry, and the session behind it), `vexos-ai-usage` (usage service behind the quick panel's plan limits), `vexos-ai-panel` (GTK4 window)
  - `extension/` — the GNOME Shell extension
  - `skills/` — agent skills (`vexos`, `vexos-diagnose`), shipped here and exposed as `programs.vexos-ai.skills`; vexos-nix links them into `~/.claude/skills` and `~/.agents/skills`, this repo links nothing
  - `docs/` — `contract.md` (argv, exit codes and `status --json` for callers such as VexPortal) and `spec.md` (roadmap and decisions)
  - `tests/contract/` — Bats suite plus PATH stubs (`stubs/`)
  - `tests/fixtures/` — `vexos-nix.json`: vexos-nix's public recipes and side-files, which `checks.skills` compares the skills against
  - `scripts/` — `preflight.sh`, `verify-host.sh` (read-only post-rebuild host check), `update-fixture.sh` (regenerates the fixture), `check-skill-drift.sh` (the skills-vs-fixture scan)
- Architecture: Install-only Nix flake: package + NixOS module + overlay + devShell, with the CLI machine contract (`docs/contract.md`) and the agent safety policy (`nix/policy.nix`) each enforced by a flake check
- Constraints:
  - CI: GitHub Actions. `ci.yml` (`ubuntu-latest`, `DeterminateSystems/nix-installer-action`) runs `nix build`, `nix flake check` and a module `nix eval` on push to `main` and on pull requests; `windows-portable.yml` builds the portable crates on Windows and is non-blocking on purpose
  - OS: Linux only — the flake exposes only `x86_64-linux` and `aarch64-linux`; `nix` commands cannot run on native Windows or macOS. The shipped CLI also needs a Linux desktop session at runtime (systemd user services, zenity, libnotify, xdg-terminal-exec), but tests stub these out
  - Build layout: `checks.<system>.<name>` is the way to run one check
  - Disk: builds fill `/nix/store`; `nix build` also creates `./result` symlinks (gitignored)
  - Lock file: `nix flake update` or any `flake.lock` change must be a deliberate, user-visible change. vexos-nix pins the same `nixos-26.05` revision, so bumping the lock here must be followed by a lock bump in vexos-nix

### Project-specific rules

- The feature toggle (`vexos.features.ai.enable`), role gating and the `pkgs.unstable` package choice live in vexos-nix `modules/ai.nix`, not here
- `skills/` describe vexos-nix's justfile and `/etc/nixos` side-files. When those change in vexos-nix, run `scripts/update-fixture.sh ../vexos-nix` (it rewrites `tests/fixtures/vexos-nix.json`; `checks.skills` fails if a skill names a recipe or file the fixture lacks), update the skills here and bump the lock there
- `nix/policy.nix` is the assistant's safety policy, asserted by `checks.policy`: agents must never be able to apply a configuration (`nixos-rebuild switch|boot|test`, `just rebuild|switch|update|update-all`) or run `nix flake check`, and must always ask before acting (no Claude auto or bypass mode). Any change to `nix/policy.nix` must keep `checks.policy` in `flake.nix` in step with it
- Validate with `nix build` here and `dry-build` in vexos-nix; never `nixos-rebuild switch|boot` from automation
- `docs/contract.md` is a public contract for callers (VexPortal, the GNOME panel, tests); `tests/contract/*.bats` must keep passing unchanged against `bin/vexos-ai.sh` and its planned Rust replacement. A change to argv, exit codes or `status --json` is a contract change and needs `docs/contract.md` and the Bats suite updated together
- Which check covers which change: `nix build` for `bin/vexos-ai.sh` or `nix/package.nix`; the module `nix eval` for `nix/module.nix` or `flake.nix`; `checks.skills` for `skills/`, the option, `tests/fixtures/` or the two skill-drift scripts; `checks.policy` for `nix/policy.nix` or the `policy` check; `checks.contract` for `bin/vexos-ai.sh`, `docs/contract.md` or `tests/contract/`; `checks.core`/`checks.helper`/`checks.usage`/`checks.panel` for `crates/`; `checks.extension` for `extension/` or `tests/extension/`
- Context7 documents libraries, not nixpkgs or NixOS options; for nixpkgs packages and NixOS options use the `nixos` MCP server (`mcp__nixos__nix`) as the authoritative source

## Forbidden commands

Never run these. Settings block them where possible.

- `nixos-rebuild switch`, `nixos-rebuild boot`, `nixos-rebuild test` (also with a `sudo ` or `pkexec ` prefix) — reason: applies a system configuration; destructive to the running system. This repo's `nix/policy.nix` denies these to the assistant it ships, and `checks.policy` asserts it. Use instead: `nix build` here, `dry-build` in vexos-nix
- `just rebuild`, `just switch`, `just update`, `just update-all` (also with a `sudo ` or `pkexec ` prefix) — reason: vexos-nix justfile recipes that apply or update the system; the user runs these. Use instead: none — ask the user
- `nix flake check` (also with a `sudo ` or `pkexec ` prefix) — reason: evaluates and builds every flake output for every system at once; the safety policy forbids agents from running it. CI runs it. Use instead: `scripts/preflight.sh` or `nix build .#checks.x86_64-linux.<name>`
- `nix-collect-garbage`, `nix store gc` — reason: deletes store paths shared with the rest of the machine. Use instead: none — ask the user

## How to work

State the task's tier in one line before starting. If it fits two, use the larger.

- **Tier 1 — ask or explore** (questions, reading code, anything that changes no files): just answer.
- **Tier 2 — standard change** (bug fix, small feature, config or docs change, tests; a few files, no new dependency, no change to a public interface, schema, or build/CI config).
- **Tier 3 — major change** (new dependency; many files or modules; public interface, schema, or migration; security-sensitive code; build, CI, or deploy config; hard to reverse): plan mode, and **wait for approval** before editing.

For Tier 2 and 3, and whenever a workflow skill runs, load the `land` skill before the first edit: it holds the steps, the git and GitHub rules, review, merging, and commit text. If it is not installed, say so and stop at an open pull request. The user can ask for more or less process ("just do it", "full process"); forbidden commands, verification, review, and the merge rules still apply.

The git guard hook is for accidents: add no rules or parsing to it for contrived bypasses.

Merge policy: ask before merging, then merge when the `land` skill's merge rules hold. To make a human click merge instead, change this line to "Merge policy: stop at an open pull request."

## Agent skills

### Issue tracker

Issues live in GitHub Issues on VictoryTek/vexos-ai, via the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

The five default label names: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `GLOSSARY.md` and `docs/adr/` at the repo root. See `docs/agents/domain.md`.
