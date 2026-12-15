module Conversion.SubtitleShift (shiftRange) where

import Prelude

import Validations.ClipValidation (minRangeGapMs)

-- | Shifts one subtitle row by `delta` ms inside `[0, maxMs]`, keeping the smallest valid span
-- | (`minRangeGapMs + 1`). A row that reaches a wall shrinks towards it while its other edge keeps
-- | moving, and once it is down to the smallest span it stays put on further shifts that way.
shiftRange :: Number -> Number -> { start :: Number, end :: Number } -> { start :: Number, end :: Number }
shiftRange maxMs delta { start, end }
  | delta < 0.0 =
      let
        start' = max 0.0 (start + delta)
      in
        { start: start', end: max (start' + minSpan) (end + delta) }
  | delta > 0.0 =
      let
        end' = min maxMs (end + delta)
      in
        { start: min (end' - minSpan) (start + delta), end: end' }
  | otherwise = { start, end }

minSpan :: Number
minSpan = minRangeGapMs + 1.0
