-- | YouTube captions (manual, else automatic) for a clip cut from a known
-- | source video.
module AutoSub.Providers.Ytdlp (ytdlpProvider) where

import Prelude

import AutoSub.Parsers (parseJson3)
import AutoSub.Run (fromAff, liftParse, require, runStep, withTempDir)
import AutoSub.Types (AutoSubProviderImpl)
import Command.Ytdlp.Captions (ytdlpDownloadCaptions)
import Data.Array (filter, head, sort)
import Data.String (Pattern(..), stripSuffix)
import Data.Maybe (isJust)
import Node.Encoding (Encoding(..))
import Node.FS.Aff (readTextFile, readdir)
import Node.Path as Path

ytdlpProvider :: AutoSubProviderImpl
ytdlpProvider =
  { precheck: \clip -> void (requireUrl clip)
  , transcribe: \clip -> do
      url <- requireUrl clip
      json <- withTempDir \dir -> do
        runStep "yt-dlp" (ytdlpDownloadCaptions url clip.language (Path.concat [ dir, "s" ]))
        files <- fromAff $ readdir dir
        file <- require "the video has no captions in this language" (head $ sort $ filter isCaptionFile files)
        fromAff $ readTextFile UTF8 (Path.concat [ dir, file ])
      liftParse (parseJson3 clip.startMs (clip.endMs - clip.startMs) json)
  }
  where
  requireUrl clip = require "no known source URL for this clip" clip.sourceUrl
  isCaptionFile = isJust <<< stripSuffix (Pattern ".json3")
