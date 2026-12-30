-- | yt-dlp call that downloads a video's captions (json3) without the video.
module Command.Ytdlp.Captions where

import Prelude

import Command.Command (runCommand)
import Command.Ytdlp (ytdlpBinaryPath)
import Data.Maybe (Maybe(..))
import Data.Time.Duration (Milliseconds(..))
import Effect.Aff (Aff)
import Effect.Class (liftEffect)
import MinsiErrors (MinsiError(..))
import Node.Library.Execa (ExecaResult)
import Node.Path (FilePath)

captionsTimeout :: Maybe Milliseconds
captionsTimeout = Just $ Milliseconds 120000.0

-- | Writes `<outputPrefix>.<language>.json3` for the manual or automatic captions.
ytdlpDownloadCaptions :: String -> String -> FilePath -> Aff ExecaResult
ytdlpDownloadCaptions url language outputPrefix = do
  binary <- liftEffect ytdlpBinaryPath
  process <- runCommand captionsTimeout (captionsArgs url language outputPrefix) AutoSubError binary
  process.getResult

captionsArgs :: String -> String -> FilePath -> Array String
captionsArgs url language outputPrefix =
  [ "--skip-download"
  , "--write-subs"
  , "--write-auto-subs"
  , "--sub-langs"
  , language
  , "--sub-format"
  , "json3"
  , "-o"
  , outputPrefix
  , "--"
  , url
  ]
