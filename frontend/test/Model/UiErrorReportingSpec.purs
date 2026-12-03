-- | Spec obligations of specs/minsi-ui.allium about the errors the page raises:
-- | the ErrorKind set, the severity table of RaisedError, and the kind and
-- | message of each RaisedError.created in the rules. Exercised through
-- | `MinsiErrors` (the error the page throws and the severity the global error
-- | handler dispatches on) and the endpoint helpers that build those errors.
module Test.Model.UiErrorReportingSpec where

import Prelude

import Data.Array (nub, length)
import Data.Either (Either(..))
import Data.String (Pattern(..), contains)
import Data.Traversable (traverse)
import Effect.Aff (Aff, try)
import Effect.Class (liftEffect)
import Effect.Exception (message, name)
import Endpoints.Output (OutputKind(..), missingOutputMessage)
import Endpoints.ResponseParser (errorTextFromBody)
import Endpoints.Transcript (isTranscriptRejection)
import MinsiErrors (ErrorSeverity(..), MinsiError(..), getErrorSeverity, throwMinsiError)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

severityName :: ErrorSeverity -> String
severityName = case _ of
  Fatal -> "fatal"
  Critical -> "critical"
  Standard -> "standard"

-- | What the global error handler sees for a raised error: name, message, severity.
raised :: MinsiError -> Aff { kind :: String, message :: String, severity :: String }
raised err = do
  r <- try (liftEffect (throwMinsiError err :: _ Unit))
  pure case r of
    Left e -> { kind: name e, message: message e, severity: severityName (getErrorSeverity e) }
    Right _ -> { kind: "none", message: "", severity: "none" }

severityOf :: MinsiError -> Aff String
severityOf = map _.severity <<< raised

spec :: Spec Unit
spec = do
  describe "ErrorKind and RaisedError.severity" do
    -- obligation: enum-comparable.ErrorKind
    it "enum-comparable.ErrorKind: every error kind is a distinct, comparable name" do
      kinds <- traverseKinds
      length (nub kinds) `shouldEqual` length kinds

    -- obligation: entity-fields.RaisedError
    it "RaisedError.severity: fatal, critical and standard kinds follow the spec table" do
      fatal <- traverse' [ MissingDependenciesError [ "ffmpeg" ], OutOfDateError "4.5" "4.6" ]
      fatal `shouldEqual` [ "fatal", "fatal" ]
      critical <- traverse'
        [ HTMLElementNotFound "x", ClipboardUnavailable "x", JSONParsingError "x", ErrorResponse 500 "x", ComputeFailed "x", StatusTimeout, UploadTimeout ]
      critical `shouldEqual` [ "critical", "critical", "critical", "critical", "critical", "critical", "critical" ]
      standard <- traverse' [ InvalidInput "id" "x", OutputMissing "x", TranscriptCopyFailed "x", TranscriptUnavailable "x" ]
      standard `shouldEqual` [ "standard", "standard", "standard", "standard" ]

  describe "errors created by the rules" do
    -- obligation: rule-entity-creation.OutdatedVersionReported.1
    it "rule-entity-creation.OutdatedVersionReported.1: out_of_date is fatal and names both versions" do
      e <- raised (OutOfDateError "4.5" "4.6")
      e.kind `shouldEqual` "OutOfDateError"
      e.severity `shouldEqual` "fatal"
      [ contains (Pattern "4.5") e.message, contains (Pattern "4.6") e.message ] `shouldEqual` [ true, true ]

    -- obligation: rule-entity-creation.MissingDependenciesReported.1
    it "rule-entity-creation.MissingDependenciesReported.1: missing_dependencies is fatal and lists every missing tool" do
      e <- raised (MissingDependenciesError [ "ffmpeg", "yt-dlp" ])
      e.severity `shouldEqual` "fatal"
      [ contains (Pattern "ffmpeg") e.message, contains (Pattern "yt-dlp") e.message ] `shouldEqual` [ true, true ]

    -- obligation: rule-entity-creation.ApplyFailed.1
    it "rule-entity-creation.ApplyFailed.1: compute_failed is critical and carries the job's failure reason" do
      e <- raised (ComputeFailed "Gif Creation: timeout")
      e.severity `shouldEqual` "critical"
      contains (Pattern "Gif Creation: timeout") e.message `shouldEqual` true

    -- obligation: rule-entity-creation.ApplyStatusPollingTimesOut.1
    it "rule-entity-creation.ApplyStatusPollingTimesOut.1: status_timeout is critical with the spec message" do
      e <- raised StatusTimeout
      { kind: e.kind, message: e.message, severity: e.severity }
        `shouldEqual` { kind: "StatusTimeout", message: "Processing did not finish in time", severity: "critical" }

    -- obligation: rule-entity-creation.ApplyUploadTimesOut.1
    it "rule-entity-creation.ApplyUploadTimesOut.1: upload_timeout is critical with the spec message" do
      e <- raised UploadTimeout
      { kind: e.kind, message: e.message, severity: e.severity }
        `shouldEqual` { kind: "UploadTimeout", message: "Uploading the local file did not finish in time", severity: "critical" }

    -- obligation: rule-entity-creation.ApplyRejectedByService.1
    it "rule-entity-creation.ApplyRejectedByService.1: error_response is critical and carries the service's message" do
      e <- raised (ErrorResponse 500 "{\"error\":\"Pending Computation\"}")
      e.severity `shouldEqual` "critical"
      contains (Pattern "Pending Computation") e.message `shouldEqual` true

    -- obligation: rule-entity-creation.ClipboardWriteFails.1
    it "rule-entity-creation.ClipboardWriteFails.1: clipboard_unavailable is critical and carries the reason" do
      e <- raised (ClipboardUnavailable "permission denied")
      e.severity `shouldEqual` "critical"
      contains (Pattern "permission denied") e.message `shouldEqual` true

    -- obligation: rule-entity-creation.ImportStateMalformed.1
    it "rule-entity-creation.ImportStateMalformed.1: json_parsing is critical and carries the parse problem" do
      e <- raised (JSONParsingError "{not json")
      e.severity `shouldEqual` "critical"
      contains (Pattern "{not json") e.message `shouldEqual` true

    -- obligation: rule-success.TranscriptCopyFailed
    -- obligation: rule-entity-creation.TranscriptCopyFailed.1
    it "rule-entity-creation.TranscriptCopyFailed.1: transcript_copy_failed is a standard error carrying the reason" do
      e <- raised (TranscriptCopyFailed "Document is not focused.")
      e.kind `shouldEqual` "TranscriptCopyFailed"
      e.severity `shouldEqual` "standard"
      contains (Pattern "Document is not focused.") e.message `shouldEqual` true

    -- obligation: rule-success.TranscriptFetchRejected
    -- obligation: rule-entity-creation.TranscriptFetchRejected.1
    it "rule-entity-creation.TranscriptFetchRejected.1: a 400 or 404 transcript fetch is transcript_unavailable, standard, with the service's text" do
      map isTranscriptRejection [ 400, 404, 500, 200 ] `shouldEqual` [ true, true, false, false ]
      e <- raised (TranscriptUnavailable (errorTextFromBody "{\"error\":\"Transcript markdown file not found.\"}"))
      e.kind `shouldEqual` "TranscriptUnavailable"
      e.severity `shouldEqual` "standard"
      contains (Pattern "Transcript markdown file not found.") e.message `shouldEqual` true
      e400 <- raised (TranscriptUnavailable (errorTextFromBody "{\"error\":\"Bad Request: invalid filename.\"}"))
      contains (Pattern "Bad Request: invalid filename.") e400.message `shouldEqual` true

    -- obligation: rule-success.DownloadOutputMissing
    -- obligation: rule-entity-creation.DownloadOutputMissing.1
    it "rule-entity-creation.DownloadOutputMissing.1: output_missing is a standard error whose message names the missing output" do
      e <- raised (OutputMissing (missingOutputMessage "pino_Clip" Video))
      { kind: e.kind, message: e.message, severity: e.severity }
        `shouldEqual` { kind: "OutputMissing", message: "Output not found: pino_Clip.mp4 (video of pino_Clip)", severity: "standard" }
  where
  traverse' = traverse severityOf
  traverseKinds = traverse (map _.kind <<< raised)
    [ HTMLElementNotFound "x"
    , ClipboardUnavailable "x"
    , MissingDependenciesError []
    , OutOfDateError "a" "b"
    , InvalidInput "id" "x"
    , JSONParsingError "x"
    , ErrorResponse 500 "x"
    , ComputeFailed "x"
    , StatusTimeout
    , UploadTimeout
    , OutputMissing "x"
    , TranscriptCopyFailed "x"
    , TranscriptUnavailable "x"
    ]
