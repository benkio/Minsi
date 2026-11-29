module CheckDependencies.SoftwareCheck where

import Command.Ytdlp (ytdlpBinaryPath)
import Data.Either (isRight)
import Data.Foldable (foldM)
import Effect (Effect)
import Effect.Exception (catchException)
import Node.FS.Sync as FSSync
import Node.Library.Execa.Which (whichSync, defaultWhichOptions)
import Prelude

-- Check Software Dependecies ---------------------------------------------

checkSoftwareDependencies :: Effect (Array String)
checkSoftwareDependencies =
  foldM
    ( \acc command ->
        ((\x -> if x then acc else acc <> [ command ])) <$> checkSoftwareDependency command
    )
    []
    softwareDependencies

softwareDependencies :: Array String
softwareDependencies =
  [ "ffmpeg"
  , "yt-dlp"
  , "fc-list"
  ]

checkSoftwareDependency :: String -> Effect Boolean
checkSoftwareDependency command =
  case command of
    -- Downloads use youtube-dl-exec's resolved binary (YOUTUBE_DL_DIR in
    -- Docker, the bundled binary locally). Check that same path, not PATH,
    -- so a system yt-dlp cannot mask a missing download executable.
    "yt-dlp" ->
      catchException (\_ -> pure false) do
        binaryPath <- ytdlpBinaryPath
        if binaryPath == "" then pure false else FSSync.exists binaryPath
    _ ->
      catchException (\_ -> pure false) do
        isRight <$> whichSync command defaultWhichOptions
