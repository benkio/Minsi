module Conversion.OutputFilename where

import Prelude
import Data.Maybe (Maybe(..), maybe)
import Data.String (Pattern(..), indexOf, splitAt)
import Conversion.String (capitalizeFirst)
import Model.ArtistPrefix (findMatchingPrefix)

-- | Normalize output filename: if it starts with a known prefix, capitalize only the part after the prefix.
-- | Otherwise, a name of the form `prefix_name` keeps its own prefix and has the part after the first
-- | underscore capitalised; a name without underscore gets its first character capitalised.
normalizeOutputFilename :: String -> String
normalizeOutputFilename s =
  maybe
    (normalizeUnknownPrefix s)
    (\{ prefix, rest } -> prefix <> capitalizeFirst rest)
    (findMatchingPrefix s)

normalizeUnknownPrefix :: String -> String
normalizeUnknownPrefix s =
  maybe (capitalizeFirst s) capitalizeAfter (indexOf (Pattern "_") s)
  where
  capitalizeAfter i =
    let
      { before, after } = splitAt (i + 1) s
    in
      before <> capitalizeFirst after
