# Allium alignment milestone: handoff

## RESUME HERE (state at the end of the session of 2026-12-02)

Issues #146 to #153 are implemented, each in its own PR, **stacked** (each PR's
base is the previous PR's branch). Nothing of the stack is merged yet except
what the owner merges by hand. The witness (#153) returned **PASS** at commit
`54f0502` (record: `specs/witness/minsi-alignment.witness.json`, ledger:
`specs/witness/minsi-alignment.ledger.json`).

| Issue | PR | Branch | Base |
| --- | --- | --- | --- |
| #146 dialogs, timeouts, upload acknowledgement | #155 | `fix/frontend-dialogs-timeouts` | `main` (automerge enabled by the owner, who also pushed Docker/CI commits here) |
| #147 start-up checks, dependency error | #156 | `fix/frontend-startup-checks` | `fix/frontend-dialogs-timeouts` |
| #148 form state, upload flag, reset, keyboard lock | #157 | `fix/frontend-form-state` | `fix/frontend-startup-checks` |
| #149 Download All, transcript errors (+ backend output-route fix) | #158 | `fix/frontend-downloads` | `fix/frontend-form-state` |
| #150 result trimming, empty-subtitle shortcuts | #159 | `fix/frontend-result-trimming` | `fix/frontend-downloads` |
| #151 second weed pass and fixes | #160 | `fix/allium-second-weed` | `fix/frontend-result-trimming` |
| #152 tests from the specs (+ InMemoryDB fix) | #161 | `fix/allium-propagate-tests` | `fix/allium-second-weed` |
| #153 witness (+ three more weed fix rounds, this file) | #162 | `fix/allium-witness` | `fix/allium-propagate-tests` |
| #154 small follow-ups + review fixes | **done locally, NOT pushed, no PR** (see below) | `fix/review-fixes-and-followups` | on top of `fix/allium-witness` (#162's branch) |

**Local, unpushed branch `fix/review-fixes-and-followups`** (2026-12-03). The
owner asked for no PRs and as few pushes as possible, because CI runs on every
push including the Docker/yt-dlp job and hits a 429. This one branch condenses
all local work, on top of the head of the stack (`fix/allium-witness`, #162):

- #154: README "Specs" section; uploads with an empty base name (`.hidden.mp4`)
  are rejected; output names ending in `Gif` are rejected by the shared name
  pattern; the spec uses one `video_file_exists` and documents `Subtitle`
  equality as style-equivalence (owner decisions, no `allium plan` id changed).
- CodeRabbit on #157: `needsUploadAfterReset` no longer depends on the source
  mode (a chosen local file is re-uploaded after a reset in web mode too);
  `ResetConfirmed` in the UI spec and `FormRulesSpec` follow.
- Owner review findings on #158: `GET /output/:name/:kind` no longer streams
  the file (it answers `200 {exists, output}` or the named 404; files are
  downloaded from the static folder), which removed `OutputController.js`,
  `_onResponseClosed`, `sendFile` plumbing and `isMissingFileError` (and its two
  tests); `clipboardFailureReason` and `isTranscriptRejection` were inlined. The
  generated test `UiErrorReportingSpec` lost its one assertion on
  `isTranscriptRejection` (it lost its seam); the ledger hash baseline in
  `specs/witness/minsi-alignment.ledger.json` was updated and an `amendments`
  entry records it.

It is **not** re-weeded or re-witnessed. When the Docker limit allows: push it
once, open one PR (`Close #154`), run the CodeRabbit loop, re-run the full weed
and the witness. Local branch policy: every unpushed change lives in this one branch (the
four earlier local #154 branches were folded into it and deleted), and each
open PR keeps a local copy of its branch (`fix/frontend-form-state`,
`fix/frontend-downloads`, `fix/frontend-result-trimming`,
`fix/allium-second-weed`, `fix/allium-propagate-tests`, `fix/allium-witness`)
so a real non-Docker CI failure can be fixed in the branch that owns it. Safety copies of the uncommitted fixes are in `git stash list`
(`pr158-uncommitted-condensed`, `fixes-PR157`) and `/tmp/minsi-backup/*.patch`.
The branches of #157 to #162 do not contain these fixes: if they are merged one
by one first, this branch must be rebased on `main` afterwards (expect small
conflicts near `DownloadOutput` in `specs/minsi.allium`).

What a new session should do, in order:

1. `gh pr list --repo benkio/Minsi` and check which PRs of the table were
   merged. GitHub retargets a stacked PR to `main` when its base branch is
   merged and deleted. If the owner changed a base branch, rebase the later
   branches bottom-up with `git rebase --onto <new base> <old base tip> <branch>`
   and `git push --force-with-lease` (a rebase was done once already; the
   owner asked for it). Never force-push without that ask.
2. **CodeRabbit has only been monitored on #155.** #156 to #162 have not been
   watched: for each open PR run the monitoring loop of section 4 (fix valid
   comments with minimal edits, push, repeat until CodeRabbit reports no
   further findings and only the Docker jobs are left; say when done). Do the
   PRs bottom-up: a fix on a lower branch needs the branches above it to be
   merged or rebased, so prefer merging the owner's way first.
3. Every PR body starts with `Close #<issue>`. GitHub closes the issue only
   when the PR reaches the default branch.
4. Then do **#154 (section 5.I)**, branching from the top of the stack (or
   from `main` once the stack is merged).
5. Re-run `allium:weed` (full, check mode) once the stack is merged: the
   witness passed on compositional evidence (full passes 8, 4, 3 divergences,
   then scoped passes 1 and 0) and **a full fresh weed that returns 0
   divergences has never been done**. Then re-run `allium:witness` (the ledger
   is `specs/witness/minsi-alignment.ledger.json`; copy it to
   `.allium-loop/minsi-alignment.json`, which is git-ignored, to resume).
6. Behaviour was **never checked in a running browser**: before the stack is
   called done, open the app and check the items listed in section 5.


Context file for an agent (or person) picking up the remaining work to align the
Minsi code with its Allium specs. Written after PRs #140 to #143 were merged and
while PR #144 was green except Docker. **Assumes #144 is merged. Verify first:**
`gh pr view 144 --json state`. If it is still open, wait for the merge (or merge
state) before branching.

Tracking: GitHub milestone "Allium alignment" on `benkio/Minsi` (one issue per
work item below). Issue #136 ("Add an Allium spec to the project") was closed as
superseded by this milestone.

## 1. What this is

Minsi is a clip extractor (YouTube URL or uploaded local video to video, MP3,
GIF, transcript). Layout:

- `backend/` PureScript service (Express): `src/controller`, `src/Compute`,
  `src/Command` (ffmpeg, yt-dlp, id3), `src/InMemoryDB.purs`, `src/Job`.
- `shared/` PureScript code used by both: `Model/State/State.purs`
  (`validateState`), `Validations/ClipValidation.purs` (the shared checks).
- `frontend/` PureScript web UI (handlers under `src/Handlers`).
- `specs/minsi.allium` backend spec, `specs/minsi-ui.allium` UI spec
  (imports the backend one as `core`). **These are the source of truth for
  intended behaviour.** Where the code still differs, the spec carries a
  `-- known divergence:` comment (grep for it).

Allium tooling: the `allium` CLI is installed (`allium check`, `allium analyse`)
and the `allium` plugin skills exist: `allium:weed` (spec vs code drift),
`allium:tend` (edit specs), `allium:propagate` (tests from specs),
`allium:witness` (independent convergence attestation), `allium:distill`.
Always validate both specs together:

```
allium check specs/minsi.allium specs/minsi-ui.allium
allium analyse specs/minsi.allium specs/minsi-ui.allium
```

## 2. History

| PR | What |
| --- | --- |
| #140 (+#141) | The two specs, distilled from the code and refined with product decisions and CodeRabbit reviews |
| #142 | Backend group 1: unsafe upload names rejected, stage exceptions become failed jobs, in-place stages discard partial output, planning from `producedState` plus output-file existence, mtime retention, reset no longer re-creates a job |
| #143 | Backend group 3: speed-only change re-extracts, upload rejected while pending, transcript capitalisation after emphasis markers, expiry forgets the job (and skips pending ones), `GET /output/:name/:kind` route, `outputSuffixes` in `Constants` |
| #144 | Shared validation group: `ClipValidation` (name, speed, range) defined once and used by `validateState`, the backend and the frontend validators; Apply runs `validateState`; cut-summary warning text |
| #155 to #162 | The frontend groups A to E, the second weed pass, the propagated tests and the witness, stacked (see "Resume here") |

No `known divergence` comment is left in either spec (the eleven frontend ones
were removed by PRs #155 to #159).

## 3. Product decisions already taken (do not re-ask)

- Same output name means the same run: no run identity. A later request for the
  same name overwrites files; reset removes jobs and files, does not stop a
  running pipeline, and files left by an in-flight run are overwritten by the
  next run (no job means no produced request, so everything is recomputed).
- Reset is unconditional (wipes pending jobs too); a finishing run must not
  re-create its job (done).
- Planning: each stage runs if the request diff needs it, an earlier stage
  reran, or its output file is missing. After a failed run the next run starts
  from extraction (`produced_request` is cleared).
- Uploads: file name need not equal the output name but must be a plain safe
  name (no `/`, `\`, `..`, control characters). Uploading while that name's job is pending is rejected.
- Fatal dialogs (outdated version, missing dependencies) never auto-hide and
  have no dismissal. The loading dialog stays until the run succeeds or fails.
- Status polling and upload each have a generous 150 s timeout, then the run
  fails with an error.
- Both start-up checks (update, then dependencies) always run.
- Download All checks that outputs exist (via the backend route) and reports a
  missing output as a standard error (MINSI log entry, toast, error sound).
  Errors from Download All go through the global error handler.
- Import revealing the result panels even with no outputs is intended. Reset
  leaving result panels visible is intended. Loading sound on every modal is
  intended. Choosing a known artist replacing the output name with its prefix
  is intended.
- The "upload local file" flag is set by: choosing a file, cut start/end edits,
  cut points taken from either preview, output-name changes, audio shift,
  playback speed and reverse-loop toggles (extra re-uploads are accepted).
  Artist, title, subtitle edits and URL changes do not set it.
- Reverse loop with subtitle rows makes the form invalid; Apply reports it as a
  standard `invalid_input` error (never silently drops subtitles).
- Any version difference counts as "update available". MP3 5 s and GIF 60 s
  limits are deliberate.
- Transcript dialog shows only after a successful clipboard write; clipboard or
  fetch failures are standard errors and show no dialog.

Decisions taken in the session of 2026-12-02:

- Output names with an unknown prefix are valid: the UI normaliser keeps the
  prefix and capitalises the part after the first underscore (`foo_bar`
  becomes `foo_Bar`); known prefixes work as before.
- Download All, Copy Transcript, Export State and Download Full all run the
  shared `validateState` (`ValidatedState`), so the reverse-loop-with-subtitles
  conflict is an `invalid_input` everywhere, not only on Apply.
- Import leaves the "upload local file" flag alone.
- The clip video (`<name>.mp4`) is refreshed on success only when the run's own
  plan wrote it; a rerun that skips every optional stage can see the video
  expire while the other outputs are fresh (accepted; Download All then
  reports it missing). The uploaded source (`<name>_uploaded.mp4`) expires 1 to
  2 h after the upload and the job is forgotten while the upload flag stays
  false, so a later Apply can fail with `compute_failed` (accepted; the user
  chooses the file again).
- Reset is a last-resort wipe of the in-memory state. There is deliberately no
  run identity: an earlier in-flight run that finishes after a reset and a new
  run for the same name lands on the new pending job and records its own
  request and plan (accepted). **Owner idea, not decided, not built:** let
  reset also stop server-side computation (e.g. kill the running processes).
- The shortcuts `=`, `-`, `/` and `\` stay active inside subtitle text cells
  (typing them there triggers the shortcut).
- The upload/polling timeouts live in `frontend/src/Endpoints/Timeout.purs`
  (`withTimeout` races `try action` against the timer).

## 4. Workflow that worked (keep it)

1. `git checkout main && git pull`, branch `fix/<topic>` from main.
2. Read the relevant spec rules and their known-divergence comments.
3. Implement (an agent can do it; give it the spec rules, the code locations and
   "never weaken a test; say which tests you changed and why").
4. Verify yourself, in each touched project:
   `cd <project> && spago build && spago test && npm run format:purs`
   (`backend`, `shared`, `frontend`; see `ValidateAll.sh`). Frontend bundling and
   the full `ValidateAll.sh` were not run in earlier groups: run them.
5. Remove the matching `-- known divergence:` comment from the spec once fixed;
   re-run both `allium` commands.
6. Commit with the trailer
   `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`, push, open a PR
   whose body ends with `🤖 Generated with [Claude Code](https://claude.com/claude-code)`.
7. Watch CodeRabbit: fix valid comments with minimal edits (a typical round is
   2 to 4 comments, mostly real), push, repeat. Never resolve threads or merge;
   the owner does. Announce with `say` when only the Docker jobs are left.
   Design questions go to the owner, not into code.

Gotchas: `Node.FS.Stats` has `modifiedTimeMs` (no `mtimeMs`); the express
binding's `sendFile` callback only fires on error; CodeRabbit may report
"skipping" for a push (re-review later); Docker CI jobs are slow.

Gotchas learned in the session of 2026-12-02:

- Git tracks some directories in lowercase (`backend/src/controller`,
  `frontend/src/model`, `frontend/src/model/state`) while the macOS filesystem
  is case-insensitive: a new file under `Controller/` or `Model/` shows up as
  untracked under the wrong case and breaks Linux CI. Stage new files under the
  path git already tracks (`git ls-files | grep -i <name>`).
- After switching branches, stale gitignored `frontend/output` / `backend/output`
  modules can crash `spago test`: `rm -rf output` in that project.
- Subagents work in the one shared working tree: never switch branches or
  rebase while one runs.
- `Control.Parallel.parOneOf` (ParAff `<|>`) takes the first **success** and
  ignores a failing branch: wrap the action in `try` and make the timer branch
  succeed (see `Endpoints.Timeout`).
- The frontend test discovery pattern in `frontend/test/Main.purs` now covers
  `Components|Conversion|Endpoints|Handlers|Model|Validations`.
- The generated tests name their obligation ids (`rule-failure.X.1`,
  `transition-edge.Job.a.b`...); `allium plan` ids must not change under the
  generated tests: diff `allium plan` before/after every spec edit.
- Stacked PRs: create the branch from the previous branch, `gh pr create --base
  <previous branch>`; verify the whole stack builds on the top branch.

## 5. Remaining work

### Done (see "Resume here"): A to H

A to E (frontend), F (weed), G (propagate: 252 obligations, 156 covered, 96
uncovered with reasons in `specs/witness/minsi-alignment.ledger.json` and the
git-ignored `.allium-loop/minsi-alignment.coverage.json`), H (witness PASS).
Both specs have no `known divergence` comments and no open question
declarations; `allium check` and `allium analyse` are clean.

### Owner decisions and checks still open

- DECIDED (relaxed spec): `instance Eq Subtitle` (`shared/src/Model/State/State.purs`)
  compares only font, colour and screen position (the transcript grouping key).
  The owner kept the instance; `value Subtitle` in the spec now documents its
  equality as style-equivalence used to group transcript lines. The plan id
  `value-equality.Subtitle` is unchanged (still uncovered in the ledger).
- Behaviour never checked in a running browser (the issues' "done when"):
  fatal dialog with an outdated version and missing tools together; loading
  dialog stays; upload/polling timeouts; Download All (also: it starts the
  downloads after async fetches, so a browser may show a "multiple downloads"
  prompt); transcript failure paths; result trimming with speed != 1; form lock
  incl. keyboard; reset toast and re-upload.
- `AddSubtitleRow` deep-clones the top row including the textarea; verify in a
  browser that the new row's text is empty (the spec says it is).
- Download All checks existence with `HEAD /output/:name/:kind`, so the 404 has
  no body and the `OutputMissing` message is built client-side; use GET if the
  service's text is wanted. The route sends no CORS header (it is not wrapped in
  `controllerLogic`), so the HEAD check only works same-origin
  (`http://localhost:8080`).
- Test gap: no test exercises an earlier run finishing on a new pending job
  after a reset (accepted behaviour, see section 3).
- 96 uncovered obligations are infrastructure gaps (no HTTP harness for Express
  handlers, fetch-based clients without an injectable client, inline timer
  literals, Bootstrap/clipboard/YouTube-player behaviour) or UI constructs with
  no code data type. Adding seams (injectable fetch client, exported timer
  constants) would let more be covered; not required.

### I. Small follow-ups (issue #154, not started)
- `UniqueArtistPrefix`: its property test exists now
  (`shared/test/Model/SpecValueTypesSpec.purs`); close that item.
- DONE: `isSafeFileName` now rejects names with an empty base name (`.hidden.mp4`); spec and tests updated.
- DONE: output names ending in `Gif` are forbidden in the shared `isValidOutputName` (owner decision; they collided with the GIF of the shorter name, `fooGif.mp4`); cleanup ownership logic left unchanged for legacy files; spec, messages, docs and tests updated.
- DONE: `stage_output_exists(name, stage)` replaced in the spec by a single `video_file_exists(name)` (all four optional stages rewrite the same `<name>.mp4`); behaviour and plan ids unchanged.
- README: document the specs (where they are, how to read, update and validate them); this was the scope of the closed issue #136. Also mention `ValidateAll.sh` and the witness record.
- Optional hardening: result videos have sparse keyframes (one per ~8.6 s) and no `-movflags +faststart`; add `-movflags +faststart` and a denser keyframe interval to the encode stages if it shows up again.
- Not exercised: stage failure paths and non-mp4 uploads with real ffmpeg; the backend 400 path for invalid requests (no controller test harness); the output route is now verified with curl (missing 404, existing 200 incl. a 3 MB file, HEAD, unknown kind 400).
- Owner idea: reset also stops server-side computation (see section 3).

## 6. Definition of done

Both specs have zero `known divergence` comments and zero open questions
(**true today**), `allium check` and `allium analyse` are clean (**true**), all
projects build and pass their tests (**true at `54f0502`**: shared 171, backend
239, frontend 140), `ValidateAll.sh` passes, generated tests exist for the spec
obligations (**true**, 156 of 252), a witness pass attests convergence
(**PASS at `54f0502`**), the whole stack of PRs #155 to #162 is reviewed
(CodeRabbit clean) and merged by the owner, a full fresh weed returns 0
divergences, and #154 is done.
