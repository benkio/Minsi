-- | Spec obligations for the Job lifecycle (specs/minsi.allium: SubmitClipRequest,
-- | ClipPipelineEntersStage, ClipPipelineSucceeds, ClipPipelineFails,
-- | QueryJobStatus, JobStatusView), exercised at the domain boundary the
-- | compute controller uses: `ComputeController.computeResponse` for the
-- | acceptance decision and the `InMemoryDB` operations the controller and the
-- | pipeline call (`beginCompute`, `insertProcessStatus`, `finishCompute`).
module Test.Job.JobLifecycleSpec where

import Prelude

import Data.Either (Either(..))
import Data.Maybe (Maybe(..), fromJust)
import Data.Time.Duration (Milliseconds(..))
import Domain.ProcessStatus (ProcessStatus(..), isFinished)
import Effect.Aff (Aff)
import Effect.Class (liftEffect)
import InMemoryDB (beginCompute, clearStore, finishCompute, initStore, insert, insertProcessStatus)
import Model.State.State (DurationRange(..), Source(..), State, WURL(..), validateState)
import Data.URL (fromString)
import Partial.Unsafe (unsafePartial)
import Response.StatusResponse (buildResponse)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)
import Test.Support.Fixtures (ComputeDecision(..), decide, producedOf, requestJson, requestOf, statusOf, subtitle, validRequest, withRequest)

name :: String
name = "xah_Clip"

request :: State
request = validRequest name

-- | A request rejected by validation must be answered as invalid and leave no job behind.
rejectedAsInvalid :: State -> Aff Unit
rejectedAsInvalid bad = do
  store <- liftEffect initStore
  decision <- liftEffect $ decide store (validateState bad)
  decision `shouldEqual` Invalid
  liftEffect (statusOf name store) >>= (_ `shouldEqual` Nothing)

spec :: Spec Unit
spec = do
  describe "SubmitClipRequest (compute controller decision + beginCompute)" do
    -- obligation: rule-success.SubmitClipRequest
    -- obligation: entity-fields.Job
    -- obligation: entity-optional.Job.request
    -- obligation: entity-optional.Job.produced_request
    -- obligation: when-presence.Job.stage
    it "rule-success.SubmitClipRequest: a valid request for an unknown name is a first run, recorded pending at stage starting" do
      store <- liftEffect initStore
      decision <- liftEffect $ decide store (validateState request)
      decision `shouldEqual` Accepted Nothing
      liftEffect $ beginCompute name request store
      liftEffect (statusOf name store) >>= (_ `shouldEqual` Just (Pending "Starting Computing"))
      liftEffect (requestOf name store) >>= (_ `shouldEqual` Just (Just (requestJson request)))
      liftEffect (producedOf name store) >>= (_ `shouldEqual` Just Nothing)

    -- obligation: rule-failure.SubmitClipRequest.1
    it "rule-failure.SubmitClipRequest.1: rejects a cut range whose end is not more than 100 ms after the start" do
      rejectedAsInvalid (withRequest name _ { cutVideo = DurationRange { start: Milliseconds 0.0, end: Milliseconds 100.0 } })

    -- obligation: rule-failure.SubmitClipRequest.2
    it "rule-failure.SubmitClipRequest.2: rejects a subtitle with an invalid range or more than 30 characters" do
      rejectedAsInvalid (withRequest name _ { subtitles = [ subtitle 0.0 100.0 "ciao" ] })
      rejectedAsInvalid (withRequest name _ { subtitles = [ subtitle 0.0 500.0 "1234567890123456789012345678901" ] })

    -- obligation: rule-failure.SubmitClipRequest.3
    it "rule-failure.SubmitClipRequest.3: rejects reverse loop combined with subtitles" do
      rejectedAsInvalid (withRequest name _ { reverseLoop = true, subtitles = [ subtitle 0.0 500.0 "ciao" ] })

    -- obligation: rule-failure.SubmitClipRequest.4
    it "rule-failure.SubmitClipRequest.4: rejects an output name that is not prefix_Name" do
      rejectedAsInvalid (withRequest name _ { filename = "noPrefix" })
      rejectedAsInvalid (withRequest name _ { filename = "xah_../Clip" })

    -- obligation: rule-failure.SubmitClipRequest.5
    it "rule-failure.SubmitClipRequest.5: rejects a playback speed outside 0.25 to 4" do
      rejectedAsInvalid (withRequest name _ { loopbackSpeed = 0.2 })
      rejectedAsInvalid (withRequest name _ { loopbackSpeed = 4.5 })

    -- obligation: rule-failure.SubmitClipRequest.6
    it "rule-failure.SubmitClipRequest.6: rejects a web source that is not a supported video URL" do
      rejectedAsInvalid (withRequest name _ { source = WebURL (WURL (unsafePartial fromJust (fromString "https://example.com/watch?v=abc"))) })

    -- obligation: rule-failure.SubmitClipRequest.7
    it "rule-failure.SubmitClipRequest.7: rejects a blank or non-latin artist" do
      rejectedAsInvalid (withRequest name _ { artist = "   " })
      rejectedAsInvalid (withRequest name _ { artist = "Ξ Artist" })

    -- obligation: rule-failure.SubmitClipRequest.8
    it "rule-failure.SubmitClipRequest.8: rejects a blank or non-latin title" do
      rejectedAsInvalid (withRequest name _ { title = "" })
      rejectedAsInvalid (withRequest name _ { title = "Ξ title" })

    -- obligation: rule-failure.SubmitClipRequest.9
    -- obligation: transition-rejected.Job.status
    it "rule-failure.SubmitClipRequest.9: rejects a request while the job for that name is pending, leaving the run untouched" do
      store <- liftEffect initStore
      liftEffect $ beginCompute name request store
      let other = withRequest name _ { loopbackSpeed = 2.0 }
      decision <- liftEffect $ decide store (validateState other)
      decision `shouldEqual` Busy
      liftEffect (requestOf name store) >>= (_ `shouldEqual` Just (Just (requestJson request)))

  describe "Job transitions back to pending (SubmitClipRequest on a finished job)" do
    -- obligation: transition-edge.Job.succeeded.pending
    it "transition-edge.Job.succeeded.pending: a succeeded job accepts a new request and diffs against what was produced" do
      store <- liftEffect initStore
      liftEffect $ beginCompute name request store
      liftEffect $ finishCompute name Succeed (Just request) store
      let next = withRequest name _ { loopbackSpeed = 2.0 }
      decision <- liftEffect $ decide store (validateState next)
      decision `shouldEqual` Accepted (Just (requestJson request))
      liftEffect $ beginCompute name next store
      liftEffect (statusOf name store) >>= (_ `shouldEqual` Just (Pending "Starting Computing"))

    -- obligation: transition-edge.Job.failed.pending
    it "transition-edge.Job.failed.pending: a failed job accepts a new request as a run from scratch and drops the failure reason" do
      store <- liftEffect initStore
      liftEffect $ beginCompute name request store
      liftEffect $ finishCompute name (Failed "boom") Nothing store
      decision <- liftEffect $ decide store (validateState request)
      decision `shouldEqual` Accepted Nothing
      liftEffect $ beginCompute name request store
      liftEffect (statusOf name store) >>= (_ `shouldEqual` Just (Pending "Starting Computing"))

    -- obligation: transition-edge.Job.local_file_uploaded.pending
    it "transition-edge.Job.local_file_uploaded.pending: a job holding only an upload accepts a request as a first run" do
      store <- liftEffect initStore
      liftEffect $ insert name Nothing (LocalFileUploaded "/out/xah_Clip_uploaded.mp4") store
      decision <- liftEffect $ decide store (validateState request)
      decision `shouldEqual` Accepted Nothing
      liftEffect $ beginCompute name request store
      liftEffect (statusOf name store) >>= (_ `shouldEqual` Just (Pending "Starting Computing"))
      liftEffect (requestOf name store) >>= (_ `shouldEqual` Just (Just (requestJson request)))

  describe "Pipeline progress and outcome (as reported by the pipeline and the compute controller)" do
    -- obligation: rule-success.ClipPipelineEntersStage
    it "rule-success.ClipPipelineEntersStage: a pending job reports the stage the pipeline entered" do
      store <- liftEffect initStore
      liftEffect $ beginCompute name request store
      liftEffect $ insertProcessStatus name (Pending "Gif Creation") store
      liftEffect (statusOf name store) >>= (_ `shouldEqual` Just (Pending "Gif Creation"))

    -- obligation: rule-success.ClipPipelineSucceeds
    -- obligation: transition-edge.Job.pending.succeeded
    -- obligation: when-clear.ClipPipelineSucceeds.Job.stage
    it "rule-success.ClipPipelineSucceeds: success records the request the files were produced for and drops the stage" do
      store <- liftEffect initStore
      liftEffect $ beginCompute name request store
      liftEffect $ insertProcessStatus name (Pending "Transcription Creation") store
      liftEffect $ finishCompute name Succeed (Just request) store
      liftEffect (statusOf name store) >>= (_ `shouldEqual` Just Succeed)
      liftEffect (producedOf name store) >>= (_ `shouldEqual` Just (Just (requestJson request)))
      liftEffect (map buildResponse <$> statusOf name store) >>= (_ `shouldEqual` Just { status: "Succeed", description: "" })

    -- obligation: rule-success.ClipPipelineFails
    -- obligation: transition-edge.Job.pending.failed
    -- obligation: when-clear.ClipPipelineFails.Job.stage
    -- obligation: when-set.ClipPipelineFails.Job.failure_reason
    it "rule-success.ClipPipelineFails: failure records the reason and clears the produced request of an earlier success" do
      store <- liftEffect initStore
      liftEffect $ beginCompute name request store
      liftEffect $ finishCompute name Succeed (Just request) store
      let next = withRequest name _ { loopbackSpeed = 2.0 }
      liftEffect $ beginCompute name next store
      liftEffect (producedOf name store) >>= (_ `shouldEqual` Just (Just (requestJson request)))
      liftEffect $ finishCompute name (Failed "Loopback Speed: ffmpeg exited 1") Nothing store
      liftEffect (statusOf name store) >>= (_ `shouldEqual` Just (Failed "Loopback Speed: ffmpeg exited 1"))
      liftEffect (producedOf name store) >>= (_ `shouldEqual` Just Nothing)
      liftEffect (map buildResponse <$> statusOf name store)
        >>= (_ `shouldEqual` Just { status: "Failed", description: "Loopback Speed: ffmpeg exited 1" })

    -- A run still in flight when its job stopped being pending (reset, then an
    -- upload for the same name) must not change that job: the stage, completion
    -- and failure rules all require job.status = pending.
    -- obligation: rule-failure.ClipPipelineEntersStage.1
    it "rule-failure.ClipPipelineEntersStage.1: a stale run entering a stage does not touch a job that is not pending" do
      store <- liftEffect initStore
      liftEffect $ beginCompute name request store
      liftEffect $ clearStore store
      liftEffect $ insert name Nothing (LocalFileUploaded "/out/xah_Clip_uploaded.mp4") store
      liftEffect $ insertProcessStatus name (Pending "MP3 extraction") store
      liftEffect (statusOf name store) >>= (_ `shouldEqual` Just (LocalFileUploaded "/out/xah_Clip_uploaded.mp4"))

    -- obligation: rule-failure.ClipPipelineSucceeds.1
    it "rule-failure.ClipPipelineSucceeds.1: a stale run completing does not mark a job that is not pending as succeeded" do
      store <- liftEffect initStore
      liftEffect $ beginCompute name request store
      liftEffect $ clearStore store
      liftEffect $ insert name Nothing (LocalFileUploaded "/out/xah_Clip_uploaded.mp4") store
      liftEffect $ finishCompute name Succeed (Just request) store
      liftEffect (statusOf name store) >>= (_ `shouldEqual` Just (LocalFileUploaded "/out/xah_Clip_uploaded.mp4"))
      liftEffect (producedOf name store) >>= (_ `shouldEqual` Just Nothing)

    -- obligation: rule-failure.ClipPipelineFails.1
    it "rule-failure.ClipPipelineFails.1: a stale run failing does not mark a job that is not pending as failed" do
      store <- liftEffect initStore
      liftEffect $ beginCompute name request store
      liftEffect $ clearStore store
      liftEffect $ insert name Nothing (LocalFileUploaded "/out/xah_Clip_uploaded.mp4") store
      liftEffect $ finishCompute name (Failed "boom") Nothing store
      liftEffect (statusOf name store) >>= (_ `shouldEqual` Just (LocalFileUploaded "/out/xah_Clip_uploaded.mp4"))

  describe "Job status view (QueryJobStatus / JobStatusView)" do
    -- obligation: rule-success.QueryJobStatus
    -- obligation: surface-exposure.JobStatusView
    -- obligation: when-presence.Job.failure_reason
    it "surface-exposure.JobStatusView: exposes the stage only while pending and the failure reason only when failed" do
      buildResponse (Pending "Audio Normalization") `shouldEqual` { status: "Pending", description: "Audio Normalization" }
      buildResponse (Failed "Gif Creation: timeout") `shouldEqual` { status: "Failed", description: "Gif Creation: timeout" }
      buildResponse Succeed `shouldEqual` { status: "Succeed", description: "" }
      buildResponse (LocalFileUploaded "/out/xah_Clip_uploaded.mp4")
        `shouldEqual` { status: "LocalFileUploaded", description: "/out/xah_Clip_uploaded.mp4" }

    -- obligation: rule-success.QueryJobStatus
    it "rule-success.QueryJobStatus: the reported status follows the stored job through a run" do
      store <- liftEffect initStore
      liftEffect $ beginCompute name request store
      liftEffect (map buildResponse <$> statusOf name store) >>= (_ `shouldEqual` Just { status: "Pending", description: "Starting Computing" })
      liftEffect $ finishCompute name Succeed (Just request) store
      liftEffect (map buildResponse <$> statusOf name store) >>= (_ `shouldEqual` Just { status: "Succeed", description: "" })

  describe "Job.is_finished" do
    -- obligation: derived.Job.is_finished
    it "derived.Job.is_finished: every status except pending is finished" do
      map isFinished [ Pending "x", Succeed, Failed "x", LocalFileUploaded "x" ] `shouldEqual` [ false, true, true, true ]

  describe "Job transitions rejected while pending" do
    -- obligation: transition-rejected.Job.status
    it "transition-rejected.Job.status: a pending job cannot be replaced by a new request" do
      store <- liftEffect initStore
      liftEffect $ beginCompute name request store
      decision <- liftEffect $ decide store (Right request)
      decision `shouldEqual` Busy
