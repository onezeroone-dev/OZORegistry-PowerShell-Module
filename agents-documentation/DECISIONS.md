# Decisions

Append-only. Newest at the bottom. To change a decision, add a new entry that
supersedes the old one, and note that in the old entry.

## D1: Work on branch `development` for onboarding (2026-12-04)

- **Decision:** onboarding work (agent documentation, then review, docs and
  tests) happens on the `development` branch.
- **Alternatives:** a dedicated agent branch per milestone.
- **Why:** decided by the human, 2026-12-04; the consultant checked the
  branch out before onboarding started.
- **Revisit if:** a milestone grows large enough to want its own branch.

## D2: Decide `-Type` handling after the characterisation tests (2026-12-07)

- **Decision:** whether `Write-OZORegistryKeyNameValue` honours `-Type` by
  default or only behind an opt-in switch is decided after Pshelly's
  characterisation tests and a search of how the OZO scripts call it.
- **Why:** the human, 2026-12-07. If any caller passes a `-Type` that
  doesn't match its value, honouring it by default would change what lands
  in their registry; decide with that evidence in hand.

## D3: Fix the bugs whose fix only turns broken into correct (2026-12-08)

- **Decision:** fix B1, B2, B3, B5, B6, B7, B8, B9, B10, B11, B12, B13,
  B14 and B16 (list and evidence in KNOWLEDGE.md, "Bugs found in 1.0.1"),
  and add a data-loss guard: `ProcessChanges()` removes nothing unless the
  key's names were read. Each fix has a test that fails on 1.0.1 (B10 only
  in Windows PowerShell 5.1); the suite was committed first, as a
  characterisation run (commit `1120150`).
- **Alternatives:** hold every behaviour change for the human.
- **Why:** consultant-approved under the human's "use good judgement",
  2026-12-08: each fix changes behaviour only from broken to correct
  (crashes, wrong results, data loss) that no working caller could depend
  on. Backwards compatibility kept: every 1.0.x name, parameter, class
  member, status string and the `MultString` type name still work;
  `Convert-OZORegistryString` became an alias.
- **Held for the human (behaviour unchanged, characterised by tests):**
  `-Type` ignored (D2), untyped arrays written as one REG_SZ string,
  elevation required for HKCU, "Unsupported" from `ReturnKeyNameType` for a
  missing name, Error-level log for a key that doesn't exist yet,
  `SupportsShouldProcess` on `Write-OZORegistryKeyNameValue`.
- **Revisit if:** a caller turns up that depends on any fixed behaviour.

## D4: Release the fixes as 1.1.0 (2026-12-08)

- **Decision:** version 1.1.0 (minor): backwards-compatible fixes plus the
  newly exported `Convert-OZORegistryPath`, pipeline input, `MultiString`
  in `-Type`'s ValidateSet, strict mode, `CompatiblePSEditions`, licence
  notices (copyright 2025-2026 per the sweep) and the manifest re-encoded
  as UTF-8 with BOM.
- **Why:** global release rules (minor for backwards-compatible changes);
  consultant-approved 2026-12-08.

## D2 note: caller search and recommendation (2026-12-08, Pshelly)

Not a decision; D2 stays open for the human.

- **Search:** every `.ps1`, `.psm1`, `.psd1` and `.md` under
  `~/Git/Orchestrator` (43 folders) outside this repo: **no code calls any
  OZORegistry function**; the name appears only in agent and global-project
  documents. Gallery users can't be searched.
- **Characterised (tests "Type inference (held ...)"):** `-Type` never
  changes what's written; the kind comes from the value's .NET type, and a
  string containing `%` becomes ExpandString.
- **Recommendation:** honour `-Type` **only when the caller passes it**
  (`$PSBoundParameters.ContainsKey('Type')`), converting the value to that
  kind and returning False (with an error logged) when it can't be
  converted. With no `-Type`, keep today's inference, so callers who never
  pass it see no change; callers who pass a matching `-Type` see no change
  either. Only callers who pass a `-Type` that contradicts their value
  would change, and they get what the help has always promised. An opt-in
  switch would protect that last group, at the cost of leaving the
  documented parameter broken by default. Since no in-repo caller exists,
  I'd take the bound-parameter route in a minor release (1.2.0), with a
  CHANGELOG line, and fix the untyped-array case (`@('a','b')` written as
  REG_SZ "a b") the same way: as MultString only when `-Type MultString`
  is passed.

## D5: Changes after PaulBlart's 1.1.0 review (2026-12-08)

- **Decision:** consultant-approved, still 1.1.0 (unreleased):
  - L2: `ProcessChanges()` adds, then updates, then removes, and removes
    nothing if any add or update failed.
  - I4: every catch logs `$_.Exception.Message` (never a value).
  - Test guard extended to Rename-, Copy-, Move- and Clear-ItemProperty,
    Copy-Item and Move-Item, checking every element of Path, LiteralPath
    and Destination; a sentinel test checks no value reaches the log.
- Each L2 and I4 change has a test that fails on `665695c`.
- **Not done:** `New-Item -Path` to `-LiteralPath` (requested for :405).
  `New-Item` has no `-LiteralPath` in 5.1 or 7 (checked with Get-Command);
  its `-Path` is already literal for keys with `[ ]` (test "creates a new
  key whose path contains wildcard characters (B14)").
- **Held for the human:** M1 (TOCTOU), L1 (value literally named
  `(default)`), L3 (handle-based writes): one design in
  [plans/ozoregistry-powershell-module-pending-changes-plan-1.md](plans/ozoregistry-powershell-module-pending-changes-plan-1.md).
  L4 (HKCU elevation): PaulBlart recommends dropping the check for HKCU.

## D6: Fixes from Contesta's audit at 5247644 (2026-12-08)

- **F1 (regression, consultant-approved):** `ProcessChanges()` removes only
  names that were in the key when it was read (`readNames` snapshot, and
  only if still present), restoring 1.0.1's behaviour of keeping values
  another process added after the read.
- **F2 (consultant-approved):** values whose data .NET can't read
  (`GetValue` returns `$null`: REG_LINK, REG_RESOURCE_LIST and kinds 9, 10)
  are listed with type `Unknown` and no value, rather than read as Binary
  (no bytes are available without P/Invoke, and a Binary label would invite
  a write that changes the kind) or skipped (skipping makes the name count
  mismatch, so the whole key would read as "Could not read key names").
  They are never written; `UpdateKeyName` refuses them; they're removed
  only when the caller removes the name.
- **M27 (found by the new test, 5.1 only):** `ReadKey()` treats a `$null`
  result from `Get-Item -LiteralPath` as a missing key.
- Each has a test that fails on `5247644` (M27 in 5.1 only).
- **F3 (consultant-approved, 2026-12-08, after Contesta's rerun at
  `198ddc0`):** `ProcessChanges()` skips type `Unknown` names in both the
  new-key and the add loops, so an Unknown-kind value that another process
  removed (or whose key it deleted) is never re-created as an empty REG_SZ.
  Two tests fail on `198ddc0`. Tests N03 and N04 kill Contesta's two
  surviving mutants (`readNames.Clear()` removed; the
  `-And $valueNames -Contains $Property` guard removed).

## D7: Pending-changes plan approved, option (b) (2026-12-21, the human)

- **Decision:** approve
  [plans/ozoregistry-powershell-module-pending-changes-plan-1.md](plans/ozoregistry-powershell-module-pending-changes-plan-1.md)
  items 1 to 5, with compatibility option (b) and the conflict check.
- **Option (b):** `ProcessChanges()` keeps 1.1.0's documented "make the key
  match Names" sync by default; "apply only pending changes" (with the
  conflict check) is the opt-in. Pshelly recommended (a); the consultant
  recommended (b) under the house backwards-compatibility rule (keep default
  behaviour, new behaviour behind an opt-in), since Gallery callers can't be
  searched.
- **Cost, accepted:** the M1 hazard (reverting or re-creating values that
  another process changed) stays on by default; only callers who opt in are
  protected. The README should say so and point to the opt-in.
- **Not decided here:** L4 (HKCU elevation), D2 (`-Type`) and the other open
  questions in STATUS.md.

## D8: Way forward A: the default path stays on the provider cmdlets (2026-12-21, the human)

- **Context:** the first 1.2.0 build run stopped at its checkpoint after
  probing (pwsh 7.6.11 and Windows PowerShell 5.1.26100): .NET
  `SetValue`/`DeleteValue`/`CreateSubKey` ignore `-WhatIf`, which the
  provider cmdlets honour; the error text differs ("Cannot find path ..."
  versus "Illegal operation attempted on a registry key that has been
  marked for deletion."); and `CreateSubKey` creates missing parent keys,
  where `New-Item` fails. Moving the default to a handle would be an
  observable change.
- **Decision:** way forward A. The default `ProcessChanges()` is untouched:
  the provider cmdlets, return values, log lines and errors stay as in
  1.1.0, and L1 stays on that path. The opt-in is
  `Get-OZORegistryKey -PendingChangesOnly`, the constructor overload
  `OZORegistryKey(String, Boolean, Boolean)`, the public property
  `PendingChangesOnly` and `SetPendingChangesOnly(Boolean)` (it mirrors
  `SetDisplay`). The pending names are recorded whatever the mode. The
  opt-in applies only the pending changes through one `RegistryKey` handle
  with the conflict check (plan items 1 to 5), fixing L1 and L3 there.
  Every .NET write goes through a private `SupportsShouldProcess` wrapper,
  which is also the guard mocks' seam; a missing parent key fails as with
  `New-Item`.
- **Alternatives:** move the default to the handle too (observable change;
  rejected under the backwards-compatibility rule).
- **Built:** Pshelly, 2026-12-21, version 1.2.0 (uncommitted). Details in
  KNOWLEDGE.md, "PendingChangesOnly (1.2.0)".
- **Open for the human:** under `-WhatIf`, the opt-in returns True for a key
  that doesn't exist yet, where the default returns False (its
  `New-ItemProperty` can't find the key that `-WhatIf` didn't create). A
  change skipped by the conflict check stays pending, so later calls keep
  returning False until the caller gets the key again. (Both settled in D9.)

## D9: The human's answers to the open questions (2026-12-21)

- **1.2.0:**
  - `-PendingChangesOnly` keeps returning True under `-WhatIf` for a key
    that doesn't exist yet (what a real run would do); the default path
    stays as it is. Commela notes the difference in the help.
  - A change skipped by the conflict check stays staged; the help and
    README say to get the key again after a False, with an example.
    (Discarding it would let a retry report success with nothing written;
    re-reading but keeping it would overwrite the other program's change.)
  - Licence switches to GPL-3.0-only in 1.2.0 (house rule: next release,
    shared modules first). Commela edits LICENSE, README, headers, `.NOTES`
    and CHANGELOG; Lawra checks.
  - L4: drop the elevation check for HKCU only (PaulBlart: no security
    loss; it also stops over-the-shoulder elevation writing to the wrong
    profile). Pshelly, with a test; Contesta reruns.
- **1.3.0 (its own cycle, with a CHANGELOG section on behaviour changes):**
  - D2: honour `-Type` only when passed, as Pshelly recommended (D2 note),
    including the untyped-array case.
  - `ReturnKeyNameType` returns "Name not found in Key" for a missing name
    (add the missing `Else`, as in `ReturnKeyNameValue`).
  - A key that doesn't exist yet logs at Information; a key that exists
    but can't be read stays Error. Pshelly first checks `ReadKey()` can
    tell them apart on 5.1 and 7.
  - `Write-OZORegistryKeyNameValue` gains `SupportsShouldProcess`; the
    function itself asks `ShouldProcess` and skips the write, with a test
    proving `-WhatIf` writes nothing (1.2.0 probes showed `-WhatIf` doesn't
    always reach the class's writes).
- **Why:** the human, 2026-12-21, each on the consultant's recommendation.
- **Amended by D10** (the `-WhatIf` answer, after Contesta's probe P5).

## D10: `-WhatIf` keeps staged changes; the conflict check compares kind (2026-12-21)

- **Context:** Contesta's 1.2.0 audit (probe P5) found that under
  `-WhatIf` the opt-in returns True **and clears the staged changes**, so a
  following real `ProcessChanges()` on the same object returns True and
  writes nothing. D9's reasoning ("what a real run would do") hadn't
  accounted for that. The default path already clears them for an existing
  key (pre-1.2.0 behaviour).
- **Decision (opt-in path only, in 1.2.0):**
  - Under `-WhatIf`, `-PendingChangesOnly` still returns True but leaves
    the object unchanged: staged changes stay, so a later real run writes
    them. Existing and missing keys alike. The default path is unchanged.
  - The conflict check's "already done" and `None` comparisons compare the
    kind as well as the value (Contesta's P1, C4, N4): REG_SZ "5" where
    DWORD 5 was staged is a conflict (skipped, Warning, False), not done.
    The default path is unchanged.
- **Why:** the human, 2026-12-21, on the consultant's recommendation: a
  dry run mustn't change what the real run does, and a value of the wrong
  kind can break the program that reads it (as with `-Type`, D2).
- **Added later the same day (the human, after Pshelly's build):** a No at
  a `-Confirm` prompt on the opt-in path behaves like `-WhatIf` (staged
  change kept, True). And a bug to fix in 1.2.0: under `-Confirm`, No to
  creating a missing key then Yes to a value calls `SetValue` on a null
  handle ("Failed to add", False, nothing written); skip the value writes
  when key creation was declined, with a test.

## D11: 1.2.0 review fixes and the human's answers (2026-12-21)

- **Deleted key stays refused (bug fix, Commela found it):** after the opt-in "deleted" False, a failed or declined run no longer sets `keyExists` False (`psm1:847`); only a successful run rereads it. Before, a second `ProcessChanges()` re-created the key. Not a decision so much as a fix of D9's promise.
- **N1, keep, pin, reword (the human):** after a removal-only run on a key another process deleted succeeds (it rereads the key), a later add creates the key. Alternatives: refuse in 1.2.0, or in 1.3.0. Why: the successful run is equivalent to getting the key again. Docs now say "since the object last read the key".
- **L2, refuse "/" on the opt-in path (the human, PaulBlart's finding):** Error, False, nothing written; reads and the default path unchanged. Alternatives: treat "/" as "\" (reads would disagree), or defer. Revisit in 1.3.0 for the default path.
- **`LicenseUri` stays on `blob/main/LICENSE` (the human):** Lawra offered pinning it to the release tag so old Gallery pages keep showing GPL-2. Why: low exposure (each package ships its own LICENSE; README explains the history) and a cross-repo convention.
- **Revisit:** 1.3.0 (default-path "/", caller `-WhatIf` reaching `ProcessChanges()`).
