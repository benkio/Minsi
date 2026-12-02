-- | Spec obligations for OutputFileExpires and OutputFile.is_expired
-- | (specs/minsi.allium), exercised through the whole retention sweep
-- | `CleanupOutput.cleanupOutputFolder` over a temporary output folder.
-- | Ageing is done by setting file modification times to the epoch, so no
-- | waiting is involved; "fresh" files are the ones just written.
module Test.Job.OutputExpirySpec where

import Prelude

import Data.Array (sort)
import Data.Maybe (Maybe(..))
import Data.Time.Duration (Milliseconds(..))
import Data.Traversable (for_)
import Domain.ProcessStatus (ProcessStatus(..))
import Effect.Class (liftEffect)
import InMemoryDB (beginCompute, finishCompute, initStore, insert)
import Job.CleanupOutput (cleanupOutputFolder)
import Model.State.State (validateState)
import Node.FS.Sync (readdir)
import Test.Spec (Spec, around, describe, it)
import Test.Spec.Assertions (shouldEqual)
import Test.Support.Fixtures (ComputeDecision(..), decide, statusOf, validRequest)
import Test.Support.TempOutput (ageFile, outputFile, withTempOutput, writeOutputFile)

name :: String
name = "xah_Clip"

retention :: Milliseconds
retention = Milliseconds 3600000.0

published :: Array String
published = [ "xah_Clip.mp4", "xah_ClipGif.mp4", "xah_Clip.mp3", "xah_Clip.md" ]

spec :: Spec Unit
spec = do
  describe "OutputFileExpires (retention sweep)" do
    around withTempOutput do
      -- obligation: rule-success.OutputFileExpires
      -- obligation: derived.OutputFile.is_expired
      -- obligation: entity-fields.OutputFile
      it "rule-success.OutputFileExpires: files past retention are deleted and the finished job is forgotten" \output -> do
        store <- liftEffect initStore
        liftEffect $ insert name Nothing Succeed store
        liftEffect $ for_ published \f -> writeOutputFile output f "x" *> ageFile (outputFile output f)
        cleanupOutputFolder store retention
        liftEffect (readdir output) >>= (_ `shouldEqual` [])
        liftEffect (statusOf name store) >>= (_ `shouldEqual` Nothing)

      -- obligation: derived.OutputFile.is_expired
      it "derived.OutputFile.is_expired: files within retention are kept, and so is their job" \output -> do
        store <- liftEffect initStore
        liftEffect $ insert name Nothing Succeed store
        liftEffect $ for_ published \f -> writeOutputFile output f "x"
        cleanupOutputFolder store retention
        liftEffect (sort <$> readdir output) >>= (_ `shouldEqual` sort published)
        liftEffect (statusOf name store) >>= (_ `shouldEqual` Just Succeed)

      -- obligation: derived.OutputFile.is_expired
      -- obligation: rule-success.OutputFileExpires
      it "derived.OutputFile.is_expired: expiry is deferred while the job is pending and retried after the run ends" \output -> do
        store <- liftEffect initStore
        let request = validRequest name
        liftEffect $ beginCompute name request store
        liftEffect $ for_ published \f -> writeOutputFile output f "x" *> ageFile (outputFile output f)
        cleanupOutputFolder store retention
        liftEffect (sort <$> readdir output) >>= (_ `shouldEqual` sort published)
        liftEffect (statusOf name store) >>= (_ `shouldEqual` Just (Pending "Starting Computing"))
        -- the run ends without rewriting these files: the next sweep expires them
        liftEffect $ finishCompute name Succeed (Just request) store
        cleanupOutputFolder store retention
        liftEffect (readdir output) >>= (_ `shouldEqual` [])
        liftEffect (statusOf name store) >>= (_ `shouldEqual` Nothing)

      -- obligation: rule-success.OutputFileExpires
      it "rule-success.OutputFileExpires: a stale clip video expires on its own while fresh outputs stay, and the job is forgotten" \output -> do
        store <- liftEffect initStore
        liftEffect $ insert name Nothing Succeed store
        liftEffect $ for_ published \f -> writeOutputFile output f "x"
        liftEffect $ ageFile (outputFile output "xah_Clip.mp4")
        cleanupOutputFolder store retention
        liftEffect (sort <$> readdir output) >>= (_ `shouldEqual` sort [ "xah_ClipGif.mp4", "xah_Clip.mp3", "xah_Clip.md" ])
        liftEffect (statusOf name store) >>= (_ `shouldEqual` Nothing)

      -- Backend half of the Workbench.UploadedSourceMayExpire guarantee.
      -- obligation: rule-success.OutputFileExpires
      it "rule-success.OutputFileExpires: an expired uploaded source forgets the upload job, so the next request is a first run" \output -> do
        store <- liftEffect initStore
        liftEffect $ insert name Nothing (LocalFileUploaded "xah_Clip_uploaded.mp4") store
        liftEffect $ writeOutputFile output "xah_Clip_uploaded.mp4" "src"
        liftEffect $ ageFile (outputFile output "xah_Clip_uploaded.mp4")
        cleanupOutputFolder store retention
        liftEffect (readdir output) >>= (_ `shouldEqual` [])
        liftEffect (statusOf name store) >>= (_ `shouldEqual` Nothing)
        liftEffect (decide store (validateState (validRequest name))) >>= (_ `shouldEqual` Accepted Nothing)

      -- obligation: rule-success.OutputFileExpires
      it "rule-success.OutputFileExpires: the folder's .gitignore never expires" \output -> do
        store <- liftEffect initStore
        liftEffect $ writeOutputFile output ".gitignore" "*"
        liftEffect $ ageFile (outputFile output ".gitignore")
        cleanupOutputFolder store retention
        liftEffect (readdir output) >>= (_ `shouldEqual` [ ".gitignore" ])
