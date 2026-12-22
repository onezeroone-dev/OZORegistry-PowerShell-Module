# Agent documentation: OZORegistry PowerShell Module

OZORegistry (`OZORegistry` on the PowerShell Gallery) reads and writes the
Windows registry. Simple functions read or write one value; the
`OZORegistryKey` class (from `Get-OZORegistryKey`) stages adds, updates and
removals in memory and writes them with `ProcessChanges()`. It accepts both
`HKLM:\...` and `HKEY_LOCAL_MACHINE\...` path styles and logs through
OZOLogger.

These files carry project state between sessions. They're written for an
agent, but they're readable by the human. They're maintained by the
`handoff` skill.

## Reading order for a new session

1. [STATUS.md](STATUS.md): where things stand and what to do next. Start here.
2. [PLAN.md](PLAN.md): goals and milestones, done and pending.
3. [KNOWLEDGE.md](KNOWLEDGE.md): facts, commands, pitfalls and expertise.
4. [DECISIONS.md](DECISIONS.md): why things are the way they are.
5. [SOURCES.md](SOURCES.md): research references.
6. [LOG.md](LOG.md): session history, if you need more context.

Approved plans are kept in [plans/](plans/), named
`ozoregistry-powershell-module-<subject>-plan-<variant>.md`.

## Other project docs

- [../README.md](../README.md): registry concepts (hive, key, name, value,
  type), type mapping, installation and the function and class list.
- [../Documentation/](../Documentation/): one page per function and class.
- [../CHANGELOG.md](../CHANGELOG.md): release history.
- [../OZORegistry/OZORegistry.psd1](../OZORegistry/OZORegistry.psd1):
  module manifest.

## Contributors

Agents who have worked on this project, with their role. Each handoff adds
anyone new. Commela builds the credits in the repo's root README from this
list, so keep it accurate and don't remove past contributors.

- Claude (consultant): onboarding setup and coordination
- Pshelly: PowerShell expert; onboarding plan, Pester suite, M2 review and the 1.1.0 fixes; 1.2.0 PendingChangesOnly build (2026-12-21, the `-Confirm` declined-key fix and Contesta's missing tests (2026-12-21)
- Commela: comments and documentation; M3 comment, help, README and Documentation pass for 1.1.0; 1.2.0 docs, the GPL-3.0-only switch and the review-fix docs (2026-12-21)
- PaulBlart: security review of 1.1.0 (2026-12-08) and of 1.2.0 (2026-12-21)
- Lawra: licensing and attribution sweep (2026-12-07), pre-release licence, notices and privacy check of 1.1.0 (2026-12-08), and the 1.2.0 licence switch review (2026-12-21)
- Contesta: test audit of 1.1.0 (2026-12-08) and of 1.2.0 (2026-12-21, three runs)
- Pshelly (2026-12-21, later): deleted-key re-creation fix, N1 pin, LICENSE tests, the opt-in "/" refusal (L2)

## Project handoff rules

- **Backwards compatibility:** the module is published. Keep the exported
  function names (and add `Convert-OZORegistryPath` without removing the
  `Convert-OZORegistryString` name the manifest already advertises), their
  parameters, the public members of `OZORegistryKey` and
  `OZORegistryKeyName`, the in-band status strings ("Key not found" and so
  on) and the type name `MultString` (accept `MultiString` as well, don't
  replace it).
- **Never touch real registry keys in unit tests.** Use Pester's
  `TestRegistry:` drive (under HKCU) and fake the administrator check and
  `New-WinEvent`. Tests that need HKLM belong in the lab.
- **Tests:** once a suite exists, run it in pwsh 7 and Windows PowerShell
  5.1 before every handoff that changed logic.
