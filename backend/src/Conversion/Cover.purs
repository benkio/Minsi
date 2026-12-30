module Conversion.Cover where

import Constants (coversPath)
import Data.Maybe (Maybe(..), maybe)
import Data.String (Pattern(..), stripSuffix)
import Effect (Effect)
import Model.ArtistPrefix (prefixForArtist)
import Node.FS.Sync (exists)
import Node.Path (FilePath, resolve)
import Prelude

-- | Known-artist covers are stored as public/covers/<prefix>.png, where <prefix>
-- | is the output filename prefix without its trailing underscore ("pino_" -> "pino.png").
coverFilenameForArtist :: String -> Maybe String
coverFilenameForArtist artist =
  map
    (\prefix -> maybe prefix identity (stripSuffix (Pattern "_") prefix) <> ".png")
    (prefixForArtist artist)

-- | Resolve the cover at runtime, returning Nothing for unknown artists or
-- | when the expected image file is not present.
coverPathForArtist :: String -> Effect (Maybe FilePath)
coverPathForArtist artist =
  maybe (pure Nothing) existingCoverPath (coverFilenameForArtist artist)

existingCoverPath :: String -> Effect (Maybe FilePath)
existingCoverPath filename = do
  dir <- coversPath
  path <- resolve [ dir ] filename
  fileExists <- exists path
  pure $ if fileExists then Just path else Nothing
