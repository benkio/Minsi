module Test.Endpoints.OutputSpec where

import Prelude

import Effect.Class (liftEffect)
import Effect.Aff (Aff, try)
import Data.Either (Either(..))
import Endpoints.Output (OutputKind(..), allOutputKinds, missingOutputMessage, outputCheckUrl, outputKindFileType, outputKindSegment)
import Endpoints.ResponseParser (errorTextFromBody)
import Endpoints.Transcript (isTranscriptRejection)
import MinsiErrors (ErrorSeverity(..), MinsiError(..), getErrorSeverity, throwMinsiError)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

isStandard :: ErrorSeverity -> Boolean
isStandard = case _ of
  Standard -> true
  _ -> false

severityOf :: MinsiError -> Aff Boolean
severityOf err = do
  r <- try (liftEffect (throwMinsiError err :: _ Unit))
  pure case r of
    Left e -> isStandard (getErrorSeverity e)
    Right _ -> false

spec :: Spec Unit
spec = do
  describe "output kinds" do
    it "lists the four downloadable kinds with the service's path segments" do
      map outputKindSegment allOutputKinds `shouldEqual` [ "video", "gif", "audio", "transcript" ]
    it "maps each kind to the download file type" do
      map outputKindFileType allOutputKinds `shouldEqual` [ "mp4", "gif", "mp3", "md" ]
    it "builds the existence-check URL" do
      outputCheckUrl "pino_Clip" Gif `shouldEqual` "http://localhost:8080/output/pino_Clip/gif"
  describe "missingOutputMessage" do
    it "names the missing file and output" do
      missingOutputMessage "pino_Clip" Gif `shouldEqual` "Output not found: pino_ClipGif.mp4 (gif of pino_Clip)"
      missingOutputMessage "pino_Clip" Transcript `shouldEqual` "Output not found: pino_Clip.md (transcript of pino_Clip)"
  describe "error severities" do
    it "reports a missing output as a standard error" do
      severityOf (OutputMissing "x") >>= (_ `shouldEqual` true)
    it "reports transcript failures as standard errors" do
      severityOf (TranscriptUnavailable "x") >>= (_ `shouldEqual` true)
      severityOf (TranscriptCopyFailed "x") >>= (_ `shouldEqual` true)
    it "keeps clipboard-unavailable critical (modal copy button)" do
      severityOf (ClipboardUnavailable "x") >>= (_ `shouldEqual` false)
  describe "isTranscriptRejection" do
    it "treats 400 and 404 as an unavailable transcript" do
      map isTranscriptRejection [ 400, 404 ] `shouldEqual` [ true, true ]
    it "leaves other statuses to the generic response handling" do
      map isTranscriptRejection [ 200, 500, 502 ] `shouldEqual` [ false, false, false ]
  describe "errorTextFromBody" do
    it "extracts the service's error text" do
      errorTextFromBody "{\"error\":\"Transcript markdown file not found.\"}" `shouldEqual` "Transcript markdown file not found."
    it "falls back to the raw body" do
      errorTextFromBody "Not Found" `shouldEqual` "Not Found"
