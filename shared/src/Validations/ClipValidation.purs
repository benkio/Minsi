-- | The clip validation rules, defined once and shared by the service and the UI
-- | (spec: contract SharedClipValidation).
module Validations.ClipValidation
  ( maxOutputNameLength
  , minPlaybackSpeed
  , maxPlaybackSpeed
  , minRangeGapMs
  , outputNamePattern
  , isValidOutputName
  , isValidPlaybackSpeed
  , isValidRange
  ) where

import Prelude

import Data.Either (Either(..))
import Data.String (length)
import Data.String.Regex (test, regex)
import Data.String.Regex.Flags (noFlags)

maxOutputNameLength :: Int
maxOutputNameLength = 50

minPlaybackSpeed :: Number
minPlaybackSpeed = 0.25

maxPlaybackSpeed :: Number
maxPlaybackSpeed = 4.0

-- | A range is valid only when the end is more than this many milliseconds
-- | after the start (100 milliseconds are not perceivable).
minRangeGapMs :: Number
minRangeGapMs = 100.0

-- | prefix_Name: 1-5 lowercase letters, underscore, then capitalised letters/numbers,
-- | not ending in `Gif`: `<name>Gif.mp4` (the video of `<name>Gif`) would collide with the
-- | GIF output of the shorter name `<name>`.
outputNamePattern :: String
outputNamePattern = """^(?!.*Gif$)[a-z]{1,5}_[0-9]*[A-Z][a-zA-Z0-9]*$"""

isValidOutputName :: String -> Boolean
isValidOutputName name =
  length name <= maxOutputNameLength
    && case regex outputNamePattern noFlags of
      Left _ -> false
      Right r -> test r name

isValidPlaybackSpeed :: Number -> Boolean
isValidPlaybackSpeed speed = minPlaybackSpeed <= speed && speed <= maxPlaybackSpeed

isValidRange :: Number -> Number -> Boolean
isValidRange start end = start < end - minRangeGapMs
