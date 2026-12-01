# Allium alignment milestone: handoff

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

All backend known-divergence notes are gone. Eleven remain in
`specs/minsi-ui.allium` (the frontend work below).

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

## 5. Remaining work (also one GitHub issue each)

Code locations come from an earlier weed pass and may have moved: re-check them.

### A. Frontend: dialogs and timeouts
- Blocking (fatal) dialog must not auto-hide: `frontend/src/Handlers/Global/ErrorHandlers.purs` (~line 160, `showModal minsiBlockingModalId (Just 5000)` becomes `Nothing`).
- Loading dialog must not auto-hide after ~15 s: `Handlers/Buttons/ApplyButtonHandler.purs` (~line 61, `Just 15240` becomes `Nothing`); it already closes 1 s after the outcome.
- Status polling timeout of 150 s: `Endpoints/StatusPolling.purs` loops every 600 ms forever; add a `StatusTimeout` error (critical) in `MinsiErrors.purs`.
- Upload deadline of 150 s: new `UploadTimeout` error (critical); on expiry the run fails, the dialog closes, the file stays chosen and the upload flag stays set.
- Upload acknowledgement: the UI currently waits for the job status to become `local_file_uploaded`, which does not change when an earlier upload is replaced. Spec: the service acknowledges every accepted upload explicitly (`UploadAccepted`), the UI continues on that. Check what the upload response already returns (`received`) and use it.
- Spec rules: `BlockingDialog`, `ApplyStarted` guidance, `ApplyStatusPollingTimesOut`, `ApplyUploadTimesOut`, `ApplyUploadConfirmed`.

### B. Frontend: start-up checks and dependency error
- `Main.purs` chains `checkUpdates *> checkDependecies`; an outdated version skips the dependency check. Run both, update check first, report both problems.
- Missing dependencies: the backend answers 500 with the list; `Endpoints/CheckDependencies.purs` goes through `decodeJsonResponse`/`validateResponse` (`Endpoints/ResponseParser.purs`), which throws a generic error, so `MissingDependenciesError` is unreachable. Parse the body directly (or make the backend answer 200 with the list). Fatal dialog expected.
- Spec rules: `PageOpened`, `MissingDependenciesReported`.

### C. Frontend: form state and the upload flag
- Reverse loop toggle sets the upload flag (no listener today): add `Handlers/Inputs/ReverseLoopHandler.purs`, register in `Handlers/Handlers.purs`; it also updates `subtitles_panel_visible = results_visible and not enabled`.
- Cut points taken from the source preview (`Handlers/InputVideo/CutButtonsHandlers.purs`) must set the flag (inputs are set programmatically, no input event fires).
- Source mode as an effect: `LocalFileChosen` sets `source_kind = local_file`, `VideoUrlEntered` sets `web_url`; `ImportState` sets `source_kind` from the JSON and clears `local_file_chosen`, and sets `result_cut`/`result_playback_speed` from the imported form.
- Editing the cut End by hand clears `cut_end_is_automatic` (so a later URL does not overwrite it).
- Form is locked while a run is uploading/computing (non-closable loading dialog blocks edits, import, reset, downloads): verify this is true in the UI.
- Reset (`Handlers/Buttons/ResetButtonHandler.purs`): success feedback (toast or MINSI log entry) and mark a selected local file for re-upload on the next Apply.
- Spec rules: `ReverseLoopToggled`, `CutPointTakenFromPreview`, `LocalFileChosen`, `VideoUrlEntered`, `ImportState`, `CutRangeEdited`, `ResetConfirmed`, guarantees `UploadFlagTracksExtractionInputs` and `FormLockedWhileRunning`.

### D. Frontend: Download All, Download Full, transcript
- Download All (`Handlers/Buttons/DownloadAllButtonHandler.purs`): `getCurrentState` runs outside the error handler; wrap the whole listener in `genericErrorsHandler` (invalid form reported as `invalid_input`).
- Check outputs exist before each download using the backend route `GET /output/:name/:kind` (kinds video, gif, audio, transcript; JSON 404 naming the missing output) and report a missing one as new standard error `OutputMissing`. The route is merged but unused (and only unit-tested: exercise it against a running server, port 8080).
- Download All, Copy Transcript and Download Full use the normalised output name (the one Apply publishes). Download Full reports an invalid form as `invalid_input`.
- Transcript: dialog only after a successful clipboard write; `transcript_copy_failed` and `transcript_unavailable` (400/404 from the fetch) are standard errors (`Handlers/Buttons/CopyTranscriptButtonHandler.purs`).
- Spec rules: `DownloadAllRejectedInvalidForm`, `DownloadAllOutputs`, `DownloadOutputMissing`, `DownloadFullRejectedInvalidForm`, `CopyTranscript`, `TranscriptArrived`, `TranscriptCopied`, `TranscriptCopyFailed`, `TranscriptFetchRejected`.

### E. Frontend: result trimming and subtitle shortcuts
- Trim Start/End from the result must map through the cut and speed the displayed result was rendered with (`result_cut`, `result_playback_speed`, recorded on Apply success and on import), rounded to whole milliseconds, not through the (possibly edited) form (`Handlers/ResultMedia/CutButtonsHandlers.purs`). Repeating a trim at the same frame must give the same value.
- Top-row subtitle shortcuts (`-`, `/`, `\`) must do nothing on an empty table: `getFirstRow` in `Components/HTMLTableElement.purs` throws `HTMLElementNotFound` (`Handlers/Subtitles/SubtitleTimeButtonsHandler.purs`).
- Spec rules: `TrimStartFromResult`, `TrimEndFromResult`, `SetTopSubtitleTime`, `RemoveTopSubtitleRow`.

### F. Allium: second weed pass (check mode), then fix what it finds
Run after A to E. Several spec rules were added after the first weed pass and
were never compared with the code (everything above, plus the backend side of
the `produced_request` planning). Use `allium:weed` in check mode on both specs,
classify each divergence, fix code bugs with the workflow above, update the spec
for spec bugs. Goal: no `known divergence` comments left and a clean report.

### G. Allium: tests from the specs (`allium:propagate`)
Generate tests from the spec obligations (`allium plan`), especially rules with
no coverage today: upload while pending, expiry deferral, reset, planning with
file existence, transcript failures, upload/polling timeouts, form lock. Never
weaken a generated test; fix the spec and re-propagate instead.

### H. Allium: witness gate (`allium:witness`)
Independent attestation that tests really pass, no generated test was weakened
and no blocking question was silently parked. Do last.

### I. Small follow-ups
- `UniqueArtistPrefix` invariant has no test (`shared/src/Model/ArtistPrefix.purs`): add a property test.
- `isSafeFileName` accepts names like `.hidden.mp4`, which give an empty output name: decide (owner) whether to reject.
- Output names ending in `Gif` are ambiguous with the GIF of the shorter name (`fooGif.mp4`); cleanup handles it, validation still allows it: decide whether to forbid.
- `stage_output_exists` is per stage in the spec, but all four optional stages rewrite the same `<name>.mp4`, so the existence check is effectively one file. Fine as is, or model it honestly in the spec.
- README: document the specs (where they are, how to read, update and validate them); this was the scope of the closed issue #136.
- Optional hardening: result videos have sparse keyframes (one per ~8.6 s) and no `-movflags +faststart`; one browser showed a frozen picture until the last seconds while the file and server were fine. Adding `-movflags +faststart` and a denser keyframe interval to the encode stages is cheap if it shows up again.
- Not exercised so far: stage failure paths and non-mp4 uploads with real ffmpeg; the output route end to end; the backend 400 path for invalid requests (no controller test harness).

## 6. Definition of done

Both specs have zero `known divergence` comments and zero open questions,
`allium check` and `allium analyse` are clean, all projects build and pass their
tests, `ValidateAll.sh` passes, generated tests exist for the spec obligations,
and a witness pass attests convergence.
