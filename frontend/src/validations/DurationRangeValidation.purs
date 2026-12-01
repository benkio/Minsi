module Validations.DurationRangeValidation where

import Prelude

import Data.Time.Duration (Milliseconds(..))
import Data.Validation.Semigroup (V, invalid)
import Model.State.State (DurationRange(..))
import Model.ValidationErrors (ValidationErrors, fromSingleton)
import Validations.ClipValidation (isValidRange, minRangeGapMs)

durationRangeValidation :: String -> Number -> Number -> V ValidationErrors DurationRange
durationRangeValidation id start end =
  if not (isValidRange start end) then
    invalid (fromSingleton id ("start >= end - " <> show minRangeGapMs <> ": " <> show start <> " " <> show end))
  else
    pure $ DurationRange { start: Milliseconds start, end: Milliseconds end }
