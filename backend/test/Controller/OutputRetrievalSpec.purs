-- | Spec obligations for FetchTranscript, DownloadOutput /
-- | DownloadInvalidRequestRejected and StreamFullVideo (specs/minsi.allium),
-- | exercised through the controllers' non-HTTP functions:
-- | `TranscriptController.readTranscriptMarkdown` (against a temporary output
-- | folder), the output route's request predicates and
-- | `DownloadController.runDownloadJob`'s validation (no download is started).
module Test.Controller.OutputRetrievalSpec where

import Prelude

import Controller.DownloadController (runDownloadJob)
import Controller.OutputController (OutputKind(..), outputFilePath, parseOutputKind)
import Controller.TranscriptController (TranscriptReadError(..), isValidTranscriptFilename, readTranscriptMarkdown)
import Data.Either (Either(..))
import Data.Maybe (Maybe(..), isJust)
import Data.String (Pattern(..), contains)
import Data.Traversable (traverse)
import Effect.Class (liftEffect)
import Node.FS.Sync (realpath)
import Node.Path (basename, dirname)
import Test.Spec (Spec, around, describe, it)
import Test.Spec.Assertions (shouldEqual)
import Test.Support.TempOutput (withTempOutput, writeOutputFile)

-- | 200 / 400 / 404 / 500 as the transcript controller answers.
transcriptAnswer :: Either TranscriptReadError String -> String
transcriptAnswer = case _ of
  Right markdown -> "200 " <> markdown
  Left InvalidTranscriptIdentifier -> "400"
  Left TranscriptFileNotFound -> "404"
  Left (TranscriptReadFailure _) -> "500"

spec :: Spec Unit
spec = do
  describe "FetchTranscript" do
    around withTempOutput do
      -- obligation: rule-success.FetchTranscript
      it "rule-success.FetchTranscript: returns the Markdown of <name>.md" \output -> do
        liftEffect $ writeOutputFile output "xah_Clip.md" "_Ciao a tutti_"
        answer <- liftEffect $ transcriptAnswer <$> readTranscriptMarkdown "xah_Clip"
        answer `shouldEqual` "200 _Ciao a tutti_"

      -- obligation: rule-failure.FetchTranscript.1
      it "rule-failure.FetchTranscript.1: an invalid output name is a bad request, even if a matching file exists" \output -> do
        liftEffect $ writeOutputFile output "notAnOutputName.md" "x"
        answers <- liftEffect $ traverse (map transcriptAnswer <<< readTranscriptMarkdown) [ "notAnOutputName", "../xah_Clip", "xah_Clip.md" ]
        answers `shouldEqual` [ "400", "400", "400" ]

      -- obligation: rule-failure.FetchTranscript.2
      it "rule-failure.FetchTranscript.2: no transcript file is not found, even when other outputs exist" \output -> do
        liftEffect $ writeOutputFile output "xah_Clip.mp4" "v"
        liftEffect $ writeOutputFile output "xah_Clip.mp3" "a"
        answer <- liftEffect $ transcriptAnswer <$> readTranscriptMarkdown "xah_Clip"
        answer `shouldEqual` "404"

  describe "DownloadOutput request validation (GET /output/:name/:kind)" do
    -- obligation: rule-success.DownloadInvalidRequestRejected
    -- obligation: rule-failure.DownloadOutput.1
    -- obligation: rule-failure.DownloadMissingOutputRejected.1
    it "rule-success.DownloadInvalidRequestRejected: an invalid output name is rejected before any lookup" do
      map isValidTranscriptFilename [ "../xah_Clip", "xah_Clip/x", "XAH_Clip", "xah_clip" ] `shouldEqual` [ false, false, false, false ]

    -- obligation: rule-success.DownloadInvalidRequestRejected
    -- obligation: rule-failure.DownloadOutput.2
    -- obligation: rule-failure.DownloadMissingOutputRejected.2
    it "rule-failure.DownloadOutput.2: only video, gif, audio and transcript are downloadable (not the uploaded source)" do
      map (isJust <<< parseOutputKind) [ "video", "gif", "audio", "transcript", "uploaded_source", "uploaded", "srt" ]
        `shouldEqual` [ true, true, true, true, false, false, false ]

    -- obligation: rule-failure.DownloadInvalidRequestRejected.1
    it "rule-failure.DownloadInvalidRequestRejected.1: a valid name with a known kind is not rejected as invalid" do
      isValidTranscriptFilename "xah_Clip" `shouldEqual` true
      parseOutputKind "gif" `shouldEqual` Just Gif

  describe "OutputKind" do
    -- obligation: enum-comparable.OutputKind
    it "enum-comparable.OutputKind: downloadable output kinds compare by value" do
      [ Video == Video, Gif == Gif, Video == Gif, Audio == Transcript ] `shouldEqual` [ true, true, false, false ]
      map parseOutputKind [ "audio", "transcript" ] `shouldEqual` [ Just Audio, Just Transcript ]

  describe "Outputs are addressable by name" do
    around withTempOutput do
      it "guarantee ProcessingApi.OutputsAreAddressableByName: each kind is looked up as its published file in the output folder" \output -> do
        paths <- liftEffect $ traverse (\k -> outputFilePath k "xah_Clip") [ Video, Gif, Audio, Transcript ]
        map basename paths `shouldEqual` [ "xah_Clip.mp4", "xah_ClipGif.mp4", "xah_Clip.mp3", "xah_Clip.md" ]
        realOutput <- liftEffect $ realpath output
        realDirs <- liftEffect $ traverse (realpath <<< dirname) paths
        realDirs `shouldEqual` [ realOutput, realOutput, realOutput, realOutput ]

  describe "StreamFullVideo" do
    -- obligation: rule-failure.StreamFullVideo.1
    it "rule-failure.StreamFullVideo.1: a video id that does not form a supported URL is rejected without downloading" do
      results <- traverse runDownloadJob [ "../../etc/passwd", "not an id" ]
      map
        ( case _ of
            Left e -> contains (Pattern "Bad Request") e
            Right _ -> false
        )
        results `shouldEqual` [ true, true ]
