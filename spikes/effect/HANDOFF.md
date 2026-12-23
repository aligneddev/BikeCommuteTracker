# Handoff: Effect lessons (lesson 5 next)

Written 2026-12-23 16:40 -0600. Every claim was true then but may have moved on: check branches, PRs and files before acting.

## References
- Approved plan: `/home/agent/.claude/plans/fluffy-whistling-beacon.md` (don't adopt Effect in the app; learn it in a spike; lesson list)
- Refactor: commit `c0d2f1f`. Spec kit update: merged PR https://github.com/aligneddev/BikeCommuteTracker/pull/116

## State
- Current branch `kl/learning-effectjs` (the user made it; contains `c0d2f1f`). `spikes/effect/` lessons 01-03, `package.json` and lockfile are **staged** by the user, not committed; `04-retry.ts` is untracked. The plan said leave the spike uncommitted unless the user wants it kept; the staging suggests they may, so follow their lead.
- `c0d2f1f` (session refactor) is not pushed under `kl/shared-api-session` and has no PR. User asked only to commit. Checks at commit time: 303 unit tests, lint, build pass; e2e 71/72, the weather-load test passed 3 reruns (flaky). `tsc -b` errors in the untouched `vite.config.ts`.

## Teaching
- Delivered lessons 1-4 (Effect 4.2.x). User solved 1 and 2; worked on 3 with help. Lesson 4 exercises (move timeout below retry; retry only `NetworkError` via `while`) are open.
- Next: lesson 5, services and layers (explains the third type parameter `Requirements`).
- Format: one small runnable file per lesson, run it before presenting (`node NN-name.ts`, Node strips types), short explanation, two or three "Try this" exercises. Frame in actions/calculations/data. Don't edit the user's exercise files unasked; give snippets.
- Lesson 3 file may still have `describeBikes` mismatched with the `{ bikes: [...] }` schema and `good.bikeCode: ""`; fix was suggested.
- effect.website is blocked (403) from the sandbox; verify APIs by running them.

## Gotchas
- Frontend `node_modules` is from the host: test in a scratch copy with its own `npm ci --cache <scratch>/npm-cache`.
- E2E needs scratch `HOME`, `DOTNET_CLI_HOME`, `NUGET_PACKAGES` (`~/.nuget` is root-owned), `DOTNET_CLI_USE_MSBUILD_SERVER=0`. Run `git` with the normal `HOME`, or status shows false modifications.
- `.git/index.lock` appears briefly; retry, don't delete.
- Host `sbx` commands need `--app-name personal`; the user's host shell is cmd.exe (no `$(...)`).

## Suggested skills
- `ponytail:ponytail` (session default)
- `superpowers:verification-before-completion`
- `mattpocock-skills:pr` if a PR is requested
