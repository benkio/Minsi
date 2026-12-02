-- | Spec obligations for ResetEverything (specs/minsi.allium), exercised through
-- | the two effects the reset controller performs (`InMemoryDB.clearStore` and
-- | `ResetController.clearOutputFolder`) against a temporary output folder,
-- | followed by what a run still in flight would do afterwards.
module Test.Controller.ResetEverythingSpec where

import Prelude

import Controller.ResetController (clearOutputFolder)
import Data.Maybe (Maybe(..))
import Domain.ProcessStatus (ProcessStatus(..))
import Effect.Class (liftEffect)
import InMemoryDB (beginCompute, clearStore, finishCompute, initStore, insert, insertProcessStatus)
import Model.State.State (validateState)
import Node.FS.Sync (readdir, rm')
import Test.Spec (Spec, around, describe, it)
import Test.Spec.Assertions (shouldEqual)
import Test.Support.Fixtures (ComputeDecision(..), decide, jobCount, statusOf, validRequest)
import Test.Support.TempOutput (withTempOutput, writeOutputFile)

spec :: Spec Unit
spec = do
  describe "ResetEverything" do
    around withTempOutput do
      -- obligation: rule-success.ResetEverything
      it "rule-success.ResetEverything: wipes every job, pending ones included, and every output file" \output -> do
        store <- liftEffect initStore
        liftEffect $ beginCompute "xah_Running" (validRequest "xah_Running") store
        liftEffect $ insert "xah_Done" Nothing Succeed store
        liftEffect $ insert "xah_Uploaded" Nothing (LocalFileUploaded "x") store
        liftEffect $ insert "xah_Broken" Nothing (Failed "boom") store
        liftEffect do
          writeOutputFile output ".gitignore" "*"
          writeOutputFile output "xah_Done.mp4" "v"
          writeOutputFile output "xah_DoneGif.mp4" "g"
          writeOutputFile output "xah_Done.mp3" "a"
          writeOutputFile output "xah_Done.md" "t"
          writeOutputFile output "xah_Uploaded_uploaded.mp4" "u"
          writeOutputFile output "xah_Running_temp.mp4" "partial"
        liftEffect $ clearStore store
        liftEffect clearOutputFolder
        liftEffect (jobCount store) >>= (_ `shouldEqual` 0)
        liftEffect (readdir output) >>= (_ `shouldEqual` [ ".gitignore" ])

      -- obligation: rule-success.ResetEverything
      it "rule-success.ResetEverything: never fails when the output folder is missing" \output -> do
        store <- liftEffect initStore
        liftEffect $ insert "xah_Done" Nothing Succeed store
        liftEffect $ rm' output { force: true, recursive: true, maxRetries: 0, retryDelay: 100 }
        liftEffect $ clearStore store
        liftEffect clearOutputFolder
        liftEffect (jobCount store) >>= (_ `shouldEqual` 0)

  describe "ResetEverything with a run in flight" do
    -- obligation: rule-success.ResetEverything
    -- obligation: rule-failure.ClipPipelineEntersStage.1
    -- obligation: rule-failure.ClipPipelineSucceeds.1
    -- obligation: rule-failure.ClipPipelineFails.1
    it "rule-success.ResetEverything: a run still in flight finds no job and does not bring it back" do
      store <- liftEffect initStore
      liftEffect $ beginCompute "xah_A" (validRequest "xah_A") store
      liftEffect $ beginCompute "xah_B" (validRequest "xah_B") store
      liftEffect $ clearStore store
      liftEffect $ insertProcessStatus "xah_A" (Pending "Gif Creation") store
      liftEffect $ finishCompute "xah_A" Succeed (Just (validRequest "xah_A")) store
      liftEffect $ finishCompute "xah_B" (Failed "boom") Nothing store
      liftEffect (statusOf "xah_A" store) >>= (_ `shouldEqual` Nothing)
      liftEffect (statusOf "xah_B" store) >>= (_ `shouldEqual` Nothing)

    -- obligation: rule-success.ResetEverything
    it "rule-success.ResetEverything: the next request after a reset is planned as a first run" do
      store <- liftEffect initStore
      let request = validRequest "xah_A"
      liftEffect $ beginCompute "xah_A" request store
      liftEffect $ finishCompute "xah_A" Succeed (Just request) store
      liftEffect $ clearStore store
      liftEffect (decide store (validateState request)) >>= (_ `shouldEqual` Accepted Nothing)
