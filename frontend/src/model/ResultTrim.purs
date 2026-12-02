module Model.ResultTrim
  ( RenderedResult
  , trimStartFromResult
  , trimEndFromResult
  ) where

import Prelude

import Data.Int as Int

-- | The cut (source milliseconds) and playback speed the displayed result was rendered with.
type RenderedResult =
  { cutStartMs :: Number
  , cutEndMs :: Number
  , playbackSpeed :: Number
  }

roundToMs :: Number -> Number
roundToMs = Int.toNumber <<< Int.round

-- | Source time of the frame at `positionMs` in the result, mapped through the rendered cut and
-- | speed (not the current form), rounded to whole milliseconds.
trimStartFromResult :: RenderedResult -> Number -> Number
trimStartFromResult r positionMs = roundToMs (r.cutStartMs + positionMs * r.playbackSpeed)

-- | Source time of the frame at `positionMs`, measured back from the end of the rendered cut.
trimEndFromResult :: RenderedResult -> Number -> Number -> Number
trimEndFromResult r durationMs positionMs =
  roundToMs (r.cutEndMs - (durationMs - positionMs) * r.playbackSpeed)
