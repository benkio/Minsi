-- | Spec obligations for the "Generate draft" control (#190): form.autosub_enabled,
-- | form.autosub_within_cap, SubtitleRow.low_confidence, AutoSubDraftFilled ordering.
module Test.Model.AutoSubDraftSpec where

import Prelude

import Data.Maybe (Maybe(..))
import Data.Number (nan)
import Data.String (Pattern(..), contains)
import Data.Time.Duration (Milliseconds(..))
import Model.AutoSubDraft (DraftControl(..), draftControl, isLowConfidence, sortedDraftRows)
import Model.State.State (Color(..), DurationRange(..), Font(..), Position(..), Subtitle(..))
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual, shouldSatisfy)

ready :: { enabled :: Boolean, maxSeconds :: Int, hasSource :: Boolean, locked :: Boolean, busy :: Boolean, cutStartMs :: Number, cutEndMs :: Number }
ready = { enabled: true, maxSeconds: 25, hasSource: true, locked: false, busy: false, cutStartMs: 1000.0, cutEndMs: 11000.0 }

row :: Number -> Maybe Number -> { subtitle :: Subtitle, confidence :: Maybe Number }
row start confidence =
  { subtitle: Subtitle { videoPosition: DurationRange { start: Milliseconds start, end: Milliseconds (start + 500.0) }, value: "x", font: Impact, fontSize: 36, color: White, screenPosition: Bottom }
  , confidence
  }

spec :: Spec Unit
spec = describe "automatic subtitle draft control" do
  describe "draftControl" do
    it "derived.ClipForm.autosub_enabled: hidden while the provider is off" do
      draftControl ready { enabled = false } `shouldEqual` DraftHidden
    it "derived.ClipForm.autosub_within_cap: ready for an enabled provider, a source and a cut within the cap" do
      draftControl ready `shouldEqual` DraftReady
      draftControl ready { cutEndMs = 26000.0 } `shouldEqual` DraftReady
    it "rule-failure.AutoSubDraftRequested.2: disabled over the cap, naming the cap and the cut length" do
      case draftControl ready { cutEndMs = 33000.0 } of
        DraftDisabled why -> do
          why `shouldSatisfy` contains (Pattern "25 s")
          why `shouldSatisfy` contains (Pattern "32 s")
        other -> other `shouldEqual` DraftDisabled "an explanation"
    it "derived.ClipForm.autosub_within_cap: follows the configured cap" do
      draftControl ready { maxSeconds = 5 } `shouldEqual` DraftDisabled "Drafts are limited to clips of 5 s or less (this cut is 10 s). Shorten the cut to enable."
    it "rule-failure.AutoSubDraftRequested.1/3/4/5: disabled, with a reason, without a source, with a bad cut, while locked or generating" do
      draftControl ready { hasSource = false } `shouldEqual` DraftDisabled "Enter a video URL or choose a local file first"
      draftControl ready { cutEndMs = 1050.0 } `shouldEqual` DraftDisabled "End must be more than 100 ms after Start"
      draftControl ready { cutEndMs = nan } `shouldEqual` DraftDisabled "End must be more than 100 ms after Start"
      draftControl ready { locked = true } `shouldEqual` DraftDisabled "Wait for Apply to finish"
      draftControl ready { busy = true } `shouldEqual` DraftDisabled "Generating the draft…"

  describe "isLowConfidence" do
    it "derived.SubtitleRow.low_confidence: flags only a reported confidence below 0.5 (config-default.autosub_low_confidence)" do
      isLowConfidence (Just 0.49) `shouldEqual` true
      isLowConfidence (Just 0.5) `shouldEqual` false
      isLowConfidence (Just 0.9) `shouldEqual` false
      isLowConfidence Nothing `shouldEqual` false

  describe "sortedDraftRows" do
    it "rule-success.AutoSubDraftFilled: rows are listed latest start first and keep their confidence" do
      map _.confidence (sortedDraftRows [ row 0.0 (Just 0.9), row 2000.0 Nothing, row 1000.0 (Just 0.3) ])
        `shouldEqual` [ Nothing, Just 0.3, Just 0.9 ]

-- Not covered here (needs the browser): rule-failure.AutoSubDraftRequested.6 (the replace confirmation),
-- rule-success.AutoSubProviderChosen, rule-success.AutoSubDraftFailureReported, surface-exposure.Workbench.
