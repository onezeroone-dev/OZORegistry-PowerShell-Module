# OZORegistry: apply only pending changes (variant 1)

Status: **Done** 2026-12-21. Released in v1.2.0 and published to the Gallery. Way forward A (D8).

Written by Pshelly, 2026-12-08, from PaulBlart's 1.1.0 review. Covers M1, L1
and L3 together, because one design fixes all three. Target: 1.2.0 (minor; see
"Compatibility").

## The problems (all characterised by tests titled "held")

- **M1, time-of-check to time-of-use (PaulBlart: MEDIUM).**
  `ProcessChanges()` compares the in-memory `Names` list with the key *as it
  is when ProcessChanges runs* (the `RegistryKey` handle is live) for adds
  and updates. So it puts back values another process changed (1.0.1 did
  too), re-creates values another process removed (1.0.1 threw), re-creates
  a key another process deleted, and returns True. Values another process
  added are kept: since 2026-12-08 (Contesta F1) removals use the names
  read at read time, as 1.0.1 did; `5247644` had removed them. Tests:
  "keeps a value that another process added...", "reverts another
  process's change...", "re-creates a value another process removed...",
  "re-creates the whole key...".
- **L1, a value literally named `(default)`.** `GetValueNames()` returns it
  as a real name, but the registry provider maps `-Name '(default)'` to the
  unnamed default value, so update, add and remove act on the wrong value.
  Test: "updates the unnamed default value, not a value literally named
  (default)".
- **L3, provider round trips.** Each change is a separate provider call by
  path (`New-ItemProperty`, `Set-ItemProperty`, `Remove-ItemProperty`),
  which is where the path, wildcard and `(default)` mapping problems came
  from.

## Proposal

1. **Record intent, not just desired state.** `AddKeyName`, `UpdateKeyName`
   and `RemoveKeyName` also append to a hidden pending-change list:
   `Add(Name, Value, Kind)`, `Update(Name, Value, Kind, ValueAtRead)`,
   `Remove(Name, ValueAtRead)`. `Names` stays as it is (display and the
   Return* methods keep working).
2. **`ProcessChanges()` applies only the pending list**, in the order add,
   update, remove (as 1.1.0 already does), through **one writable
   `Microsoft.Win32.RegistryKey`** opened with
   `[Microsoft.Win32.Registry]::<Hive>.OpenSubKey(path, $true)` (or
   `CreateSubKey` for a new key), using `SetValue(name, value, kind)` and
   `DeleteValue(name, $false)`. Names are passed as exact strings, so `*`,
   `[`, and a literal `(default)` mean what they say (fixes L1 and L3). The
   unnamed default is never touched, because the module never passes `""`.
3. **Values nobody asked about are never written or removed.** A value
   that's in the key but not in the pending list is left alone, whoever
   added, changed or removed it and whenever (fixes the rest of M1).
4. **Conflict check (optional, recommended):** before an update or remove,
   compare the live value with `ValueAtRead`; if another process changed
   it, skip that change, log a Warning, and return False. This makes "two
   writers" visible instead of silently last-writer-wins.
5. **After success**, clear the pending list and re-read (as 1.1.0 does).
   After a failure, keep the failed entries pending.
6. **Elevation (L4) is separate**; see the open question in STATUS.md.
   PaulBlart's view: drop the check for `HKEY_CURRENT_USER` (no security
   loss; an elevated session's HKCU is the elevated account's hive, and
   SYSTEM's is `HKU\S-1-5-18`). Not part of this plan unless the human says
   so.

## Compatibility

- Public names, parameters, class members, status strings and `MultString`
  stay.
- **Behaviour change:** callers who relied on `ProcessChanges()` deleting
  values they never mentioned (the "make the key match Names" sync) would
  lose that. 1.1.0's README documents the sync, so this is a real change to
  documented behaviour. Two ways to keep it:
  - (a) **recommended:** the new default is "pending changes only"; add an
    opt-in `ProcessChanges($true)` overload (or a `SyncAll` switch) that
    keeps 1.1.0's "make the key match Names" behaviour, still writing via
    one handle and never touching the unnamed default;
  - (b) keep the sync as the default and make "pending changes only" the
    opt-in. Safer for unknown Gallery callers, but leaves the M1 hazard on
    by default.
- No in-repo caller uses the module (searched 2026-12-08), so (a) has no
  known victims; Gallery users can't be searched. Either way it's a minor
  release with a CHANGELOG line, or major if the human prefers to signal it.

## Tests

- Flip the four "held" tests to the new expectations; each must fail on
  1.1.0.
- Add: conflict check (changed and removed under us), literal `(default)`
  add, update and remove, `SyncAll` keeps 1.1.0 behaviour, the handle is
  disposed on every path (mock-free: re-open the key afterwards), and the
  write guard covers the .NET path (tests open the handle only under
  `TestRegistry:`; wrap handle opening in a one-line function so tests can
  mock it, per the "static .NET call" pitfall).

## Decision (the human, 2026-12-21)

1. The pending-change design (items 1 to 5) is approved.
2. Compatibility option **(b)**: 1.1.0's "make the key match Names" sync
   stays the default; "pending changes only" is the opt-in. This follows
   the house backwards-compatibility rule; the cost is that the M1 hazard
   stays on by default for callers who don't opt in.
3. The conflict check (item 4) is included.

## Way forward A (the human, 2026-12-21; D8) and how it was built

A first build run found that moving the default path to a `RegistryKey`
handle would be observable (`-WhatIf` ignored by .NET calls, different
error text, `CreateSubKey` creating missing parents). The human chose way
forward A: the default `ProcessChanges()` is untouched; the opt-in
(`Get-OZORegistryKey -PendingChangesOnly`, `OZORegistryKey(String, Boolean,
Boolean)`, `PendingChangesOnly`, `SetPendingChangesOnly()`) applies only the
pending changes through one handle with the conflict check. Built by Pshelly
2026-12-21 (1.2.0, uncommitted); details in DECISIONS.md D8 and KNOWLEDGE.md.
