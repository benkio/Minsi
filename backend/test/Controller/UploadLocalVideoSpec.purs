-- | Spec obligations for UploadLocalVideo / UploadRejectedUnsafeFileName
-- | (specs/minsi.allium), exercised through the upload controller's decision
-- | functions (`isSafeFileName`, `extractBaseName`, `uploadAllowed`) and its
-- | storing step `saveUploadedFile`, against a temporary output folder.
module Test.Controller.UploadLocalVideoSpec where

import Prelude

import Controller.UploadController (saveUploadedFile, uploadAllowed)
import Conversion.Filename (extractBaseName, isSafeFileName)
import Data.Maybe (Maybe(..))
import Domain.ProcessStatus (ProcessStatus(..))
import Effect (Effect)
import Effect.Class (liftEffect)
import InMemoryDB (Store, beginCompute, finishCompute, initStore, lookupProcessStatus)
import Model.State.State (validateState)
import Node.Buffer (Buffer, fromString)
import Node.Encoding (Encoding(..))
import Node.FS.Sync (exists, readTextFile, readdir)
import Test.Spec (Spec, around, describe, it)
import Test.Spec.Assertions (shouldEqual)
import Test.Support.Fixtures (ComputeDecision(..), decide, jobCount, producedOf, requestOf, statusOf, validRequest)
import Test.Support.TempOutput (outputFile, withTempOutput)

name :: String
name = "xah_Clip"

bytes :: String -> Effect Buffer
bytes s = fromString s UTF8

-- | Upload as the controller does once the name is safe and the upload allowed.
upload :: Store -> String -> String -> Effect Unit
upload store fileName content = bytes content >>= saveUploadedFile store fileName

allowed :: String -> Store -> Effect Boolean
allowed fileName store = uploadAllowed <<< map _.processStatus <$> lookupProcessStatus (extractBaseName fileName) store

spec :: Spec Unit
spec = do
  describe "UploadLocalVideo" do
    around withTempOutput do
      -- obligation: rule-success.UploadLocalVideo
      it "rule-success.UploadLocalVideo: stores the upload as <name>_uploaded.mp4 and creates a local_file_uploaded job" \output -> do
        store <- liftEffect initStore
        isSafeFileName "xah_Clip.mov" `shouldEqual` true
        liftEffect (allowed "xah_Clip.mov" store) >>= (_ `shouldEqual` true)
        liftEffect $ upload store "xah_Clip.mov" "video-bytes"
        let stored = outputFile output "xah_Clip_uploaded.mp4"
        liftEffect (exists stored) >>= (_ `shouldEqual` true)
        liftEffect (readTextFile UTF8 stored) >>= (_ `shouldEqual` "video-bytes")
        status <- liftEffect $ statusOf name store
        ( map
            ( \s -> case s of
                LocalFileUploaded _ -> true
                _ -> false
            )
            status
        ) `shouldEqual` Just true
        liftEffect (requestOf name store) >>= (_ `shouldEqual` Just Nothing)
        liftEffect (producedOf name store) >>= (_ `shouldEqual` Just Nothing)

      -- obligation: rule-success.UploadLocalVideo
      it "rule-success.UploadLocalVideo: a replacement upload overwrites the one uploaded source of that name" \output -> do
        store <- liftEffect initStore
        liftEffect $ upload store "xah_Clip.mov" "first"
        liftEffect (allowed "xah_Clip.mkv" store) >>= (_ `shouldEqual` true)
        liftEffect $ upload store "xah_Clip.mkv" "second"
        liftEffect (readTextFile UTF8 (outputFile output "xah_Clip_uploaded.mp4")) >>= (_ `shouldEqual` "second")
        liftEffect (readdir output) >>= (_ `shouldEqual` [ "xah_Clip_uploaded.mp4" ])

      -- obligation: transition-edge.Job.succeeded.local_file_uploaded
      it "transition-edge.Job.succeeded.local_file_uploaded: an upload after a success clears the request and what the files were produced for" \_ -> do
        store <- liftEffect initStore
        let request = validRequest name
        liftEffect $ beginCompute name request store
        liftEffect $ finishCompute name Succeed (Just request) store
        liftEffect (allowed "xah_Clip.mp4" store) >>= (_ `shouldEqual` true)
        liftEffect $ upload store "xah_Clip.mp4" "new source"
        liftEffect (requestOf name store) >>= (_ `shouldEqual` Just Nothing)
        liftEffect (producedOf name store) >>= (_ `shouldEqual` Just Nothing)
        -- the run after an upload always re-extracts from the new file
        liftEffect (decide store (validateState request)) >>= (_ `shouldEqual` Accepted Nothing)

      -- obligation: transition-edge.Job.failed.local_file_uploaded
      it "transition-edge.Job.failed.local_file_uploaded: an upload after a failure replaces the failed job" \_ -> do
        store <- liftEffect initStore
        let request = validRequest name
        liftEffect $ beginCompute name request store
        liftEffect $ finishCompute name (Failed "Video Download / Extraction: missing") Nothing store
        liftEffect (allowed "xah_Clip.mp4" store) >>= (_ `shouldEqual` true)
        liftEffect $ upload store "xah_Clip.mp4" "new source"
        status <- liftEffect $ statusOf name store
        ( map
            ( \s -> case s of
                LocalFileUploaded _ -> true
                _ -> false
            )
            status
        ) `shouldEqual` Just true

      -- obligation: invariant.OneJobPerOutputName
      it "invariant.OneJobPerOutputName: the upload and the clip request for one output name address the same single job" \_ -> do
        store <- liftEffect initStore
        let request = validRequest name
        liftEffect $ upload store "xah_Clip.final.mov" "src"
        liftEffect (jobCount store) >>= (_ `shouldEqual` 1)
        liftEffect (decide store (validateState request)) >>= (_ `shouldEqual` Accepted Nothing)
        liftEffect $ beginCompute name request store
        liftEffect (jobCount store) >>= (_ `shouldEqual` 1)
        liftEffect $ finishCompute name Succeed (Just request) store
        liftEffect $ upload store "xah_Clip.mov" "src again"
        liftEffect (jobCount store) >>= (_ `shouldEqual` 1)

  describe "UploadLocalVideo preconditions" do
    -- obligation: rule-failure.UploadLocalVideo.2
    -- obligation: transition-rejected.Job.status
    it "rule-failure.UploadLocalVideo.2: an upload is rejected while that name's job is pending" do
      store <- liftEffect initStore
      liftEffect $ beginCompute name (validRequest name) store
      liftEffect (allowed "xah_Clip.mov" store) >>= (_ `shouldEqual` false)
      -- once the run has ended the upload is accepted again
      liftEffect $ finishCompute name Succeed (Just (validRequest name)) store
      liftEffect (allowed "xah_Clip.mov" store) >>= (_ `shouldEqual` true)

    -- obligation: rule-failure.UploadLocalVideo.1
    -- obligation: rule-success.UploadRejectedUnsafeFileName
    it "rule-success.UploadRejectedUnsafeFileName: names with separators, traversal or control characters are rejected" do
      map isSafeFileName [ "../xah_Clip.mov", "dir/xah_Clip.mov", "dir\\xah_Clip.mov", "xah_\x1b_Clip.mov", "xah_\nClip.mov", "..", "" ]
        `shouldEqual` [ false, false, false, false, false, false, false ]

    -- obligation: rule-success.UploadRejectedUnsafeFileName
    it "rule-success.UploadRejectedUnsafeFileName: a name with an empty base name is rejected" do
      map isSafeFileName [ ".hidden.mp4", ".mp4" ] `shouldEqual` [ false, false ]

    -- obligation: rule-failure.UploadRejectedUnsafeFileName.1
    it "rule-failure.UploadRejectedUnsafeFileName.1: a plain file name, even one different from the output name, is not rejected" do
      map isSafeFileName [ "xah_Clip.mov", "holiday video.MP4", "xah_Clip" ] `shouldEqual` [ true, true, true ]
