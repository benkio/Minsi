-- | Spec obligations for PlanClipPipeline (specs/minsi.allium) as a data-flow
-- | chain: the job store gives the compute controller the diff base
-- | (job.produced_request), `Compute.Pipeline.existingOutputs` reads which
-- | stage outputs exist in the (temporary) output folder, and
-- | `Compute.Plan.planStagesWithOutputs` combines both, exactly as
-- | `runComputePipeline` does before running any stage.
module Test.Compute.PlanningFlowSpec where

import Prelude

import Compute.Pipeline (existingOutputs)
import Compute.Plan (StagePlan, planStagesWithOutputs)
import Controller.ComputeController (ComputeResponse(..), computeResponse)
import Data.Either (Either(..))
import Data.Maybe (Maybe(..))
import Domain.ProcessStatus (ProcessStatus(..))
import Effect (Effect)
import Effect.Class (liftEffect)
import Effect.Exception (throw)
import InMemoryDB (Store, beginCompute, deleteFinished, finishCompute, initStore, insert, lookupProcessStatus)
import Model.State.State (State)
import Test.Spec (Spec, around, describe, it)
import Test.Spec.Assertions (shouldEqual)
import Test.Support.Fixtures (producedOf, requestJson, validRequest, withRequest)
import Test.Support.TempOutput (withTempOutput, writeOutputFile)

name :: String
name = "xah_Clip"

request :: State
request = validRequest name

-- | The plan the next accepted request for `next` gets, from the store and the files on disk.
planFor :: Store -> State -> Effect StagePlan
planFor store next = do
  response <- computeResponse store (Right next)
  case response of
    Success previous accepted -> do
      outputs <- existingOutputs name
      pure (planStagesWithOutputs outputs previous accepted)
    _ -> throw "request not accepted"

everything :: StagePlan
everything = { cutDownload: true, audioNormalization: true, loopbackSpeed: false, loop: false }

nothing :: StagePlan
nothing = { cutDownload: false, audioNormalization: false, loopbackSpeed: false, loop: false }

succeedWith :: Store -> State -> Effect Unit
succeedWith store s = beginCompute name s store *> finishCompute name Succeed (Just s) store

spec :: Spec Unit
spec = do
  describe "PlanClipPipeline (store + output files + plan)" do
    around withTempOutput do
      -- obligation: rule-success.PlanClipPipeline
      it "rule-success.PlanClipPipeline: stage_output_exists follows <name>.mp4 in the output folder" \output -> do
        before <- liftEffect $ existingOutputs name
        before `shouldEqual` { videoExtraction: false, audioNormalization: false, playbackSpeed: false, reverseLoop: false }
        liftEffect $ writeOutputFile output "xah_Clip.mp4" "clip"
        after <- liftEffect $ existingOutputs name
        after `shouldEqual` { videoExtraction: true, audioNormalization: true, playbackSpeed: true, reverseLoop: true }

      -- obligation: rule-entity-creation.PlanClipPipeline.1
      it "rule-entity-creation.PlanClipPipeline.1: a first run plans extraction and normalization, plus the switched-on optional stages" \_ -> do
        store <- liftEffect initStore
        (liftEffect $ planFor store request) >>= (_ `shouldEqual` everything)
        let fancy = withRequest name _ { loopbackSpeed = 2.0, reverseLoop = true }
        (liftEffect $ planFor store fancy) >>= (_ `shouldEqual` { cutDownload: true, audioNormalization: true, loopbackSpeed: true, loop: true })

      -- obligation: rule-success.PlanClipPipeline
      it "rule-success.PlanClipPipeline: an identical request after a success with its files present re-runs no optional stage" \output -> do
        store <- liftEffect initStore
        liftEffect $ succeedWith store request
        liftEffect $ writeOutputFile output "xah_Clip.mp4" "clip"
        (liftEffect $ planFor store request) >>= (_ `shouldEqual` nothing)

      -- obligation: rule-success.PlanClipPipeline
      it "rule-success.PlanClipPipeline: an identical request whose clip file is missing is recomputed from extraction" \_ -> do
        store <- liftEffect initStore
        liftEffect $ succeedWith store request
        (liftEffect $ planFor store request) >>= (_ `shouldEqual` everything)

      -- obligation: rule-success.PlanClipPipeline
      -- obligation: rule-success.ClipPipelineFails
      it "rule-success.PlanClipPipeline: after a failed run the next run starts from extraction even with files present" \output -> do
        store <- liftEffect initStore
        liftEffect $ succeedWith store request
        liftEffect $ writeOutputFile output "xah_Clip.mp4" "clip"
        let faster = withRequest name _ { loopbackSpeed = 2.0 }
        liftEffect $ beginCompute name faster store
        liftEffect $ finishCompute name (Failed "Loopback Speed: boom") Nothing store
        (liftEffect $ planFor store request) >>= (_ `shouldEqual` everything)

      -- obligation: rule-success.PlanClipPipeline
      it "rule-success.PlanClipPipeline: an accepted request that has not completed never becomes the diff base" \_ -> do
        store <- liftEffect initStore
        liftEffect $ succeedWith store request
        let faster = withRequest name _ { loopbackSpeed = 2.0 }
        liftEffect $ beginCompute name faster store
        liftEffect (producedOf name store) >>= (_ `shouldEqual` Just (Just (requestJson request)))
        latest <- liftEffect $ map (map requestJson <<< _.state) <$> lookupProcessStatus name store
        latest `shouldEqual` Just (Just (requestJson faster))

      -- obligation: rule-success.PlanClipPipeline
      it "rule-success.PlanClipPipeline: the run after an upload re-extracts from the new file" \output -> do
        store <- liftEffect initStore
        liftEffect $ succeedWith store request
        liftEffect $ writeOutputFile output "xah_Clip.mp4" "clip"
        liftEffect $ insert name Nothing (LocalFileUploaded "xah_Clip_uploaded.mp4") store
        (liftEffect $ planFor store request) >>= (_ `shouldEqual` everything)

      -- obligation: rule-success.PlanClipPipeline
      -- obligation: rule-success.OutputFileExpires
      it "rule-success.PlanClipPipeline: once expiry forgot the job the next request is a first run" \output -> do
        store <- liftEffect initStore
        liftEffect $ succeedWith store request
        liftEffect $ writeOutputFile output "xah_Clip.mp4" "clip"
        liftEffect $ deleteFinished name store
        (liftEffect $ planFor store request) >>= (_ `shouldEqual` everything)

      -- obligation: rule-success.PlanClipPipeline
      it "rule-success.PlanClipPipeline: a speed-only change re-extracts instead of compounding the speed" \output -> do
        store <- liftEffect initStore
        liftEffect $ succeedWith store request
        liftEffect $ writeOutputFile output "xah_Clip.mp4" "clip"
        let faster = withRequest name _ { loopbackSpeed = 2.0 }
        (liftEffect $ planFor store faster) >>= (_ `shouldEqual` { cutDownload: true, audioNormalization: true, loopbackSpeed: true, loop: false })
