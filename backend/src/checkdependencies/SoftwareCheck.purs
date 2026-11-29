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
  catchException (\_ -> pure false) do
    inPath <- isRight <$> whichSync command defaultWhichOptions
    if inPath then pure true
    else case command of
      "yt-dlp" -> do
        bundled <- ytdlpBinaryPath
        if bundled == "" then pure false else FSSync.exists bundled
      _ -> pure false
