module Test.Compute.PlanSpec where

import Prelude

import Compute.Plan (audioNormalizationRequired, cutDownloadRequired, loopRequired, loopbackSpeedChanged, loopbackSpeedRequired, planStagesWithOutputs, reverseLoopChanged, shiftVideoSyncChanged, videoNormalizationRequired, planStages)
import Data.Maybe (Maybe(..), fromJust)
import Data.Newtype (unwrap)
import Data.Time.Duration (Milliseconds(..))
import Model.State.State (DurationRange(..), Source(..), State(..), WURL(..))
import Partial.Unsafe (unsafePartial)
import Data.URL (fromString)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

mkWURL :: String -> WURL
mkWURL s = WURL (unsafePartial fromJust $ fromString s)

mkState :: Source -> DurationRange -> State
mkState source cutVideo = State
  { source
  , cutVideo
  , filename: "test.mp4"
  , reverseLoop: false
  , loopbackSpeed: 1.0
  , uploadLocalFile: false
  , artist: "artist"
  , title: "title"
  , subtitles: []
  , shiftVideoSync: Milliseconds 0.0
  }

source1 :: Source
source1 = WebURL (mkWURL "https://www.youtube.com/watch?v=abc123")

source2 :: Source
source2 = WebURL (mkWURL "https://www.youtube.com/watch?v=def456")

cut1 :: DurationRange
cut1 = DurationRange { start: Milliseconds 0.0, end: Milliseconds 1000.0 }

cut2 :: DurationRange
cut2 = DurationRange { start: Milliseconds 500.0, end: Milliseconds 2000.0 }

spec :: Spec Unit
spec = do
  describe "cutDownloadRequired" do
    it "returns true when there is no old state" $
      cutDownloadRequired Nothing (mkState source1 cut1) `shouldEqual` true

    it "returns false when source and cut range are the same" $
      cutDownloadRequired (Just (mkState source1 cut1)) (mkState source1 cut1) `shouldEqual` false

    it "returns true when only the source changes" $
      cutDownloadRequired (Just (mkState source1 cut1)) (mkState source2 cut1) `shouldEqual` true

    it "returns true when only the cut range changes" $
      cutDownloadRequired (Just (mkState source1 cut1)) (mkState source1 cut2) `shouldEqual` true

    it "returns true when both source and cut range change" $
      cutDownloadRequired (Just (mkState source1 cut1)) (mkState source2 cut2) `shouldEqual` true

    it "returns true when only shiftVideoSync changes" $
      cutDownloadRequired
        (Just (mkState source1 cut1))
        (State $ (unwrap $ mkState source1 cut1) { shiftVideoSync = Milliseconds 500.0 })
        `shouldEqual` true

    it "returns true when only reverseLoop changes" $
      cutDownloadRequired
        (Just (mkState source1 cut1))
        (State $ (unwrap $ mkState source1 cut1) { reverseLoop = true })
        `shouldEqual` true

    it "returns true when only loopbackSpeed changes (speed never compounds)" $
      cutDownloadRequired
        (Just (mkState source1 cut1))
        (State $ (unwrap $ mkState source1 cut1) { loopbackSpeed = 2.0 })
        `shouldEqual` true

  describe "shiftVideoSyncChanged" do
    it "returns false when there is no old state" $
      shiftVideoSyncChanged Nothing (mkState source1 cut1) `shouldEqual` false

    it "returns false when shiftVideoSync is unchanged" $
      shiftVideoSyncChanged (Just (mkState source1 cut1)) (mkState source1 cut1) `shouldEqual` false

    it "returns true when shiftVideoSync changes" $
      shiftVideoSyncChanged
        (Just (mkState source1 cut1))
        (State $ (unwrap $ mkState source1 cut1) { shiftVideoSync = Milliseconds 500.0 })
        `shouldEqual` true

  describe "reverseLoopChanged" do
    it "returns false when there is no old state" $
      reverseLoopChanged Nothing (mkState source1 cut1) `shouldEqual` false

    it "returns false when reverseLoop is unchanged" $
      reverseLoopChanged (Just (mkState source1 cut1)) (mkState source1 cut1) `shouldEqual` false

    it "returns true when reverseLoop changes" $
      reverseLoopChanged
        (Just (mkState source1 cut1))
        (State $ (unwrap $ mkState source1 cut1) { reverseLoop = true })
        `shouldEqual` true

  describe "loopbackSpeedChanged" do
    it "returns false when there is no old state" $
      loopbackSpeedChanged Nothing (mkState source1 cut1) `shouldEqual` false

    it "returns false when loopbackSpeed is unchanged" $
      loopbackSpeedChanged (Just (mkState source1 cut1)) (mkState source1 cut1) `shouldEqual` false

    it "returns true when loopbackSpeed changes" $
      loopbackSpeedChanged
        (Just (mkState source1 cut1))
        (State $ (unwrap $ mkState source1 cut1) { loopbackSpeed = 2.0 })
        `shouldEqual` true

  describe "videoNormalizationRequired" do
    it "returns true when there is no old state" $
      videoNormalizationRequired Nothing (mkState source1 cut1) `shouldEqual` true

    it "returns false when source, cut range and shiftVideoSync are unchanged" $
      videoNormalizationRequired (Just (mkState source1 cut1)) (mkState source1 cut1) `shouldEqual` false

    it "returns true when source changes" $
      videoNormalizationRequired (Just (mkState source1 cut1)) (mkState source2 cut1) `shouldEqual` true

    it "returns true when cut range changes" $
      videoNormalizationRequired (Just (mkState source1 cut1)) (mkState source1 cut2) `shouldEqual` true

    it "returns true when shiftVideoSync changes but source and cut range do not" $
      videoNormalizationRequired
        (Just (mkState source1 cut1))
        (State $ (unwrap $ mkState source1 cut1) { shiftVideoSync = Milliseconds 500.0 })
        `shouldEqual` true

    it "returns true when reverseLoop changes but source, cut range and shiftVideoSync do not" $
      videoNormalizationRequired
        (Just (mkState source1 cut1))
        (State $ (unwrap $ mkState source1 cut1) { reverseLoop = true })
        `shouldEqual` true

    it "returns true when loopbackSpeed changes but source, cut range and shiftVideoSync do not" $
      videoNormalizationRequired
        (Just (mkState source1 cut1))
        (State $ (unwrap $ mkState source1 cut1) { loopbackSpeed = 2.0 })
        `shouldEqual` true

  describe "audioNormalizationRequired" do
    it "tracks videoNormalizationRequired behavior" $
      audioNormalizationRequired
        (Just (mkState source1 cut1))
        (State $ (unwrap $ mkState source1 cut1) { shiftVideoSync = Milliseconds 250.0 })
        `shouldEqual` true

  describe "loopbackSpeedRequired" do
    it "returns false when normalization is not required" $
      loopbackSpeedRequired (Just (mkState source1 cut1)) (mkState source1 cut1) `shouldEqual` false

    it "returns false when speed is 1 even if normalization is required" $
      loopbackSpeedRequired
        (Just (mkState source1 cut1))
        (State $ (unwrap $ mkState source1 cut1) { shiftVideoSync = Milliseconds 250.0, loopbackSpeed = 1.0 })
        `shouldEqual` false

    it "returns true when normalization is required and speed differs from 1" $
      loopbackSpeedRequired
        (Just (mkState source1 cut1))
        (State $ (unwrap $ mkState source1 cut1) { loopbackSpeed = 2.0 })
        `shouldEqual` true

  describe "loopRequired" do
    it "returns false when normalization is not required" $
      loopRequired (Just (mkState source1 cut1)) (mkState source1 cut1) `shouldEqual` false

    it "returns false when reverseLoop is false even if normalization is required" $
      loopRequired
        (Just (mkState source1 cut1))
        (State $ (unwrap $ mkState source1 cut1) { shiftVideoSync = Milliseconds 250.0, reverseLoop = false })
        `shouldEqual` false

    it "returns true when normalization is required and reverseLoop is true" $
      loopRequired
        (Just (mkState source1 cut1))
        (State $ (unwrap $ mkState source1 cut1) { reverseLoop = true })
        `shouldEqual` true

  describe "planStages" do
    let base = mkState source1 cut1
    let withState f = State (f (unwrap base))

    it "runs every optional stage that applies on a first computation" $
      planStages Nothing (withState _ { reverseLoop = true, loopbackSpeed = 2.0 })
        `shouldEqual` { cutDownload: true, audioNormalization: true, loopbackSpeed: true, loop: true }

    it "skips default-valued loop stages on a first computation" $
      planStages Nothing base
        `shouldEqual` { cutDownload: true, audioNormalization: true, loopbackSpeed: false, loop: false }

    it "runs nothing when the state is unchanged" $
      planStages (Just base) base
        `shouldEqual` { cutDownload: false, audioNormalization: false, loopbackSpeed: false, loop: false }

    it "re-extracts and re-applies the loopback speed when just that changes" $
      planStages (Just base) (withState _ { loopbackSpeed = 2.0 })
        `shouldEqual` { cutDownload: true, audioNormalization: true, loopbackSpeed: true, loop: false }

    it "re-extracts without a speed stage when the speed goes back to 1" $
      planStages (Just (withState _ { loopbackSpeed = 2.0 })) base
        `shouldEqual` { cutDownload: true, audioNormalization: true, loopbackSpeed: false, loop: false }

    it "re-cuts and re-loops when the cut range changes with reverseLoop on" $
      planStages (Just base) (withState _ { cutVideo = cut2, reverseLoop = true })
        `shouldEqual` { cutDownload: true, audioNormalization: true, loopbackSpeed: false, loop: true }

  describe "planStagesWithOutputs" do
    let base = mkState source1 cut1
    let withState f = State (f (unwrap base))
    let looped = withState _ { reverseLoop = true, loopbackSpeed = 2.0 }
    let present = { videoExtraction: true, audioNormalization: true, playbackSpeed: true, reverseLoop: true }
    let missing = { videoExtraction: false, audioNormalization: false, playbackSpeed: false, reverseLoop: false }

    it "matches planStages when every output exists" $
      planStagesWithOutputs present (Just base) (withState _ { loopbackSpeed = 2.0 })
        `shouldEqual` planStages (Just base) (withState _ { loopbackSpeed = 2.0 })

    it "recomputes everything for an identical request when the output file is missing" $
      planStagesWithOutputs missing (Just looped) looped
        `shouldEqual` { cutDownload: true, audioNormalization: true, loopbackSpeed: true, loop: true }

    it "recomputes from extraction on a first run regardless of outputs" $
      planStagesWithOutputs present Nothing base
        `shouldEqual` { cutDownload: true, audioNormalization: true, loopbackSpeed: false, loop: false }

    it "recomputes a missing stage output and every later stage" $
      planStagesWithOutputs (present { audioNormalization = false }) (Just looped) looped
        `shouldEqual` { cutDownload: false, audioNormalization: true, loopbackSpeed: true, loop: true }

    it "recomputes only the reverse loop when only its output is missing" $
      planStagesWithOutputs (present { reverseLoop = false }) (Just looped) looped
        `shouldEqual` { cutDownload: false, audioNormalization: false, loopbackSpeed: false, loop: true }

    it "does not plan a stage that is switched off even if its output is missing" $
      planStagesWithOutputs (present { playbackSpeed = false, reverseLoop = false }) (Just base) base
        `shouldEqual` { cutDownload: false, audioNormalization: false, loopbackSpeed: false, loop: false }

    it "re-extracts when there is no produced request (after a failed run or upload)" $
      planStagesWithOutputs present Nothing (withState _ { loopbackSpeed = 2.0 })
        `shouldEqual` { cutDownload: true, audioNormalization: true, loopbackSpeed: true, loop: false }
