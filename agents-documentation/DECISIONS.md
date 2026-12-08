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
