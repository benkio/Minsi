module Contracts.Api where

import Data.Maybe (Maybe)
import Model.State.State (Source)

type DownloadRequest = { source :: Source }

-- | `progress` is the current yt-dlp download percentage (0-100); it is omitted
-- | from the JSON when no download is reporting progress.
type StatusResponse = { status :: String, description :: String, progress :: Maybe Number }

type CheckDependenciesResponse = { missedDependencies :: Array String }

type TranscriptResponse = { markdown :: String }

type UpdateCheckResponse =
  { updateAvailable :: Boolean
  , currentVersion :: String
  , latestVersion :: String
  }
