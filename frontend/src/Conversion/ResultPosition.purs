module Conversion.ResultPosition where

import Prelude

import Data.Int (floor)
import Data.String (toLower)

-- | Subtitle and cut-range inputs use milliseconds, so copy that unit.
resultPositionMillisText :: Number -> String
resultPositionMillisText seconds = show (floor (max 0.0 (seconds * 1000.0)))

-- | `C` (case-insensitive) copies the current result-media position.
isCopyPositionShortcutKey :: String -> Boolean
isCopyPositionShortcutKey keyValue = toLower keyValue == "c"
