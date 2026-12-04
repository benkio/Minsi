-- | Spec obligations for the config defaults of specs/minsi.allium that the
-- | code exposes as named values.
module Test.ConfigDefaultsSpec where

import Prelude

import Command.Ffmpeg.Gif (makeGifTimeout)
import Command.Ffmpeg.Mp3 (extractMp3Timeout)
import Config (currentVersion)
import Data.Maybe (Maybe(..))
import Data.Time.Duration (Milliseconds(..))
import Model.State.SubtitleConstraints (maxSubtitleCharsPerLine)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)
import Validations.ClipValidation (maxOutputNameLength, maxPlaybackSpeed, minPlaybackSpeed, minRangeGapMs)

spec :: Spec Unit
spec = do
  describe "config defaults (minsi.allium)" do
    -- obligation: config-default.current_version
    it "config-default.current_version is 5.0" $
      currentVersion `shouldEqual` "5.0"

    -- obligation: config-default.min_range_gap_ms
    it "config-default.min_range_gap_ms is 100" $
      minRangeGapMs `shouldEqual` 100.0

    -- obligation: config-default.max_subtitle_chars
    it "config-default.max_subtitle_chars is 30" $
      maxSubtitleCharsPerLine `shouldEqual` 30

    -- obligation: config-default.max_output_name_length
    it "config-default.max_output_name_length is 50" $
      maxOutputNameLength `shouldEqual` 50

    -- obligation: config-default.min_playback_speed
    it "config-default.min_playback_speed is 0.25" $
      minPlaybackSpeed `shouldEqual` 0.25

    -- obligation: config-default.max_playback_speed
    it "config-default.max_playback_speed is 4.0" $
      maxPlaybackSpeed `shouldEqual` 4.0

    -- obligation: config-default.mp3_extraction_time_limit
    it "config-default.mp3_extraction_time_limit is 5 seconds" $
      extractMp3Timeout `shouldEqual` Just (Milliseconds 5000.0)

    -- obligation: config-default.gif_creation_time_limit
    it "config-default.gif_creation_time_limit is 60 seconds" $
      makeGifTimeout `shouldEqual` Just (Milliseconds 60000.0)
