module Conversion.Time where

import Prelude

import Data.Array (dropWhile, tail, take, takeWhile)
import Data.Foldable (intercalate)
import Data.Int (floor)
import Data.Maybe (Maybe(..), maybe)
import Data.String.CodeUnits (fromCharArray, singleton, toCharArray)
import Data.Time.Duration (Milliseconds(..))
import Text.Printf (formatInt)

secondsToString :: Int -> String
secondsToString seconds =
  intercalate ":" $ map (formatInt "02") [ dd, hh, ss ]
  where
  dd = seconds `div` 3600
  hh = (seconds `mod` 3600) `div` 60
  ss = (seconds `mod` 3600) `mod` 60

millisToString :: Milliseconds -> Char -> String
millisToString (Milliseconds ms) millisSeparator =
  secondsToString seconds <> singleton millisSeparator <> (formatInt "03" leftMillis)
  where
  seconds = (floor ms) `div` 1000
  leftMillis = (floor ms) `mod` 1000

millisecondsToSecondsString :: Milliseconds -> Maybe Char -> String
millisecondsToSecondsString ms Nothing = millisToString ms ','
millisecondsToSecondsString ms (Just c) = millisToString ms c

formatToMaxSixDigits :: Number -> String
formatToMaxSixDigits n =
  let
    chars = toCharArray (show n)
    digits = takeWhile (_ /= '.') chars
    millis = (maybe [] (take 3) <<< tail <<< dropWhile (_ /= '.')) chars
  in
    fromCharArray (digits <> millis)

-- | Plain integer milliseconds for inputs such as subtitle times and cut ranges.
secondsToMillisText :: Number -> String
secondsToMillisText seconds = show (floor (max 0.0 (seconds * 1000.0)))

-- | Human readable clock `mm:ss.mmm` from milliseconds (minutes are not wrapped into hours).
formatClock :: Number -> String
formatClock ms =
  formatInt "02" minutes <> ":" <> formatInt "02" seconds <> "." <> formatInt "03" millis
  where
  total = floor (max 0.0 ms)
  minutes = total `div` 60000
  seconds = (total `mod` 60000) `div` 1000
  millis = total `mod` 1000
