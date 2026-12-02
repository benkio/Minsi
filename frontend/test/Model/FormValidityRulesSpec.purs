-- | Spec obligations of specs/minsi-ui.allium about form validity
-- | (ClipForm.output_name_valid / reverse_loop_conflict / is_valid,
-- | SubtitleRow.timing_valid) and the rules guarded by it (Apply, Download All,
-- | Download Full, Copy Transcript, Export). Every one of those handlers reads
-- | the form through `getValidatedState <controlId>`, i.e. through
-- | `validateFormState`, which is what is exercised here.
module Test.Model.FormValidityRulesSpec where

import Prelude

import Data.Either (Either(..), isRight)
import Data.Maybe (fromJust)
import Data.String (Pattern(..), contains)
import Data.Time.Duration (Milliseconds(..))
import Data.URL (fromString)
import Effect.Aff (Aff, try)
import Effect.Class (liftEffect)
import Effect.Exception (message, name)
import Conversion.OutputFilename (normalizeOutputFilename)
import MinsiErrors (ErrorSeverity(..), getErrorSeverity, throwMinsiError)
import Model.State.State (Color(..), DurationRange(..), Font(..), Position(..), Source(..), State(..), Subtitle(..), WURL(..))
import Model.State.ValidatedState (validateFormState)
import Partial.Unsafe (unsafePartial)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

row :: Number -> Number -> Subtitle
row s e = Subtitle
  { videoPosition: DurationRange { start: Milliseconds s, end: Milliseconds e }
  , value: "ciao"
  , font: Impact
  , fontSize: 24
  , color: White
  , screenPosition: Bottom
  }

form :: { name :: String, reverseLoop :: Boolean, rows :: Array Subtitle } -> State
form { name, reverseLoop, rows } = State
  { cutVideo: DurationRange { start: Milliseconds 0.0, end: Milliseconds 1000.0 }
  , source: WebURL (WURL (unsafePartial fromJust (fromString "https://www.youtube.com/watch?v=dQw4w9WgXcQ")))
  , filename: name
  , reverseLoop
  , loopbackSpeed: 1.0
  , uploadLocalFile: false
  , artist: "Pino Scotto"
  , title: "Title"
  , subtitles: rows
  , shiftVideoSync: Milliseconds 0.0
  }

valid :: State
valid = form { name: "pino_Clip", reverseLoop: false, rows: [] }

-- | What a handler raises for a rejected form: error name, severity, message.
rejection :: String -> State -> Aff String
rejection controlId s = case validateFormState controlId s of
  Right _ -> pure "accepted"
  Left err -> do
    r <- try (liftEffect (throwMinsiError err :: _ Unit))
    pure case r of
      Left e -> name e <> " " <> sev (getErrorSeverity e) <> " " <> message e
      Right _ -> "accepted"
  where
  sev = case _ of
    Standard -> "standard"
    Critical -> "critical"
    Fatal -> "fatal"

spec :: Spec Unit
spec = do
  describe "ClipForm validity" do
    -- obligation: derived.ClipForm.output_name_valid
    it "derived.ClipForm.output_name_valid: the form is invalid exactly when the output name is not prefix_Name" do
      isRight (validateFormState "applyButton" (form { name: "pino_Clip", reverseLoop: false, rows: [] })) `shouldEqual` true
      isRight (validateFormState "applyButton" (form { name: "pino_clip", reverseLoop: false, rows: [] })) `shouldEqual` false
      isRight (validateFormState "applyButton" (form { name: "pino_", reverseLoop: false, rows: [] })) `shouldEqual` false

    -- obligation: derived.ClipForm.reverse_loop_conflict
    it "derived.ClipForm.reverse_loop_conflict: reverse loop with at least one subtitle row makes the form invalid" do
      map (isRight <<< validateFormState "applyButton")
        [ form { name: "pino_Clip", reverseLoop: true, rows: [ row 0.0 500.0 ] }
        , form { name: "pino_Clip", reverseLoop: true, rows: [] }
        , form { name: "pino_Clip", reverseLoop: false, rows: [ row 0.0 500.0 ] }
        ]
        `shouldEqual` [ false, true, true ]

    -- obligation: derived.SubtitleRow.timing_valid
    it "derived.SubtitleRow.timing_valid: a row whose end is not more than 100 ms after its start makes the form invalid" do
      map (isRight <<< validateFormState "applyButton")
        [ form { name: "pino_Clip", reverseLoop: false, rows: [ row 0.0 100.0 ] }
        , form { name: "pino_Clip", reverseLoop: false, rows: [ row 0.0 101.0 ] }
        ]
        `shouldEqual` [ false, true ]

    -- obligation: derived.ClipForm.is_valid
    it "derived.ClipForm.is_valid: the form validity is the shared request validation (artist, title, speed, cut)" do
      let State r = valid
      map (isRight <<< validateFormState "applyButton")
        [ valid
        , State r { artist = " " }
        , State r { title = "" }
        , State r { loopbackSpeed = 5.0 }
        , State r { cutVideo = DurationRange { start: Milliseconds 0.0, end: Milliseconds 50.0 } }
        ]
        `shouldEqual` [ true, false, false, false, false ]

  describe "rules rejecting an invalid form (standard invalid_input for the control)" do
    -- obligation: rule-success.ApplyRejectedInvalidForm
    -- obligation: rule-entity-creation.ApplyRejectedInvalidForm.1
    -- obligation: rule-failure.ApplyStarted.1
    it "rule-entity-creation.ApplyRejectedInvalidForm.1: Apply with reverse loop and subtitles raises invalid_input, never drops the rows" do
      r <- rejection "applyButton" (form { name: "pino_Clip", reverseLoop: true, rows: [ row 0.0 500.0 ] })
      r `shouldEqual` "InvalidInput standard [applyButton] Invalid Input: ReverseLoop and subtitles not supported"

    -- obligation: rule-failure.ApplyRejectedInvalidForm.1
    it "rule-failure.ApplyRejectedInvalidForm.1: a valid form is not rejected" do
      r <- rejection "applyButton" valid
      r `shouldEqual` "accepted"

    -- obligation: rule-success.DownloadAllRejectedInvalidForm
    -- obligation: rule-entity-creation.DownloadAllRejectedInvalidForm.1
    -- obligation: rule-failure.DownloadAllOutputs.1
    -- obligation: rule-failure.DownloadAllRejectedInvalidForm.1
    it "rule-entity-creation.DownloadAllRejectedInvalidForm.1: Download All of an invalid form raises a standard invalid_input" do
      r <- rejection "downloadAllButton" (form { name: "pino_clip", reverseLoop: false, rows: [] })
      contains (Pattern "InvalidInput standard [downloadAllButton] Invalid Input: State Validation: filename must match prefix_Name") r `shouldEqual` true
      r' <- rejection "downloadAllButton" valid
      r' `shouldEqual` "accepted"

    -- obligation: rule-success.DownloadFullRejectedInvalidForm
    -- obligation: rule-entity-creation.DownloadFullRejectedInvalidForm.1
    -- obligation: rule-failure.DownloadFullVideo.1
    -- obligation: rule-failure.DownloadFullRejectedInvalidForm.1
    it "rule-entity-creation.DownloadFullRejectedInvalidForm.1: Download Full of an invalid form raises a standard invalid_input" do
      r <- rejection "downloadFullButton" (form { name: "pino_Clip", reverseLoop: true, rows: [ row 0.0 500.0 ] })
      r `shouldEqual` "InvalidInput standard [downloadFullButton] Invalid Input: ReverseLoop and subtitles not supported"
      r' <- rejection "downloadFullButton" valid
      r' `shouldEqual` "accepted"

    -- obligation: rule-failure.CopyTranscript.1
    -- obligation: rule-failure.ExportState.1
    it "rule-failure.CopyTranscript.1: Copy Transcript and Export reject an invalid form as invalid_input" do
      rc <- rejection "copyTranscriptButton" (form { name: "pino_Clip", reverseLoop: true, rows: [ row 0.0 500.0 ] })
      rc `shouldEqual` "InvalidInput standard [copyTranscriptButton] Invalid Input: ReverseLoop and subtitles not supported"
      re <- rejection "exportStateButton" (form { name: "pino_Clip", reverseLoop: true, rows: [ row 0.0 500.0 ] })
      re `shouldEqual` "InvalidInput standard [exportStateButton] Invalid Input: ReverseLoop and subtitles not supported"

  describe "normalize_output_name" do
    -- obligation: rule-success.CopyTranscript
    it "rule-success.CopyTranscript: the transcript is requested under the normalised name Apply publishes" do
      map normalizeOutputFilename [ "pino_clip", "xah_hello", "unknown" ] `shouldEqual` [ "pino_Clip", "xah_Hello", "Unknown" ]
