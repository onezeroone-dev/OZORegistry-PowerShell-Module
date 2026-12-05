# Status: resume here

Last handoff: 2026-12-04

The project is in **onboarding**. Agents had not worked on it before
2026-12-04. Pshelly read the module, manifest and docs, ran
PSScriptAnalyzer, and probed it on a throwaway HKCU key (removed
afterwards) with the administrator check and event log faked. Several
serious bugs are confirmed, including a documented function that isn't
exported, a registry type name Windows rejects, and `Get-OZORegistryKey`
throwing on any key that has a default value plus named values (see
[KNOWLEDGE.md](KNOWLEDGE.md#pitfalls-and-fixes)). The repo has **no
automated tests**. No code or project docs have been changed.

## Blocker

None.

## Next steps

1. Read the onboarding plan,
   [plans/ozoregistry-powershell-module-onboarding-plan-1.md](plans/ozoregistry-powershell-module-onboarding-plan-1.md),
   and confirm its scope and order with the human (tests before fixes is
   recommended: this module writes to the registry).
2. Do milestone M4 (Pester suite on `TestRegistry:`), plan section D,
   starting with characterisation tests of the verified bugs. CRITICAL.
3. Do milestone M2 (initial code review), plan section B; agree the fix
   list with the human before changing code.
4. Do milestone M3 with Commela, plan section C.

## Done but unverified

- Nothing. No code changed.

## Open questions

- `ProcessChanges()` refuses to run unless the session is elevated, even for
  `HKCU:` keys. Is that intended? Relaxing it for HKCU would be an opt-in
  change.
- `Write-OZORegistryKeyNameValue -Type` is ignored today (the type is
  inferred from the value). Should the fix honour `-Type` by default (a
  behaviour change) or only when a new switch is given?
