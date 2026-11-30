module Contracts.Api where

import Data.Maybe (Maybe)
import Model.State.State (Source)

type DownloadRequest = { source :: Source }

-- | `progress` is the current yt-dlp download percentage as a whole number from
-- | 0 to 99 (the backend owns the range; it never reports 100 while a download
-- | is running). It is omitted from the JSON when nothing is reporting progress.
type StatusResponse = { status :: String, description :: String, progress :: Maybe Number }

type CheckDependenciesResponse = { missedDependencies :: Array String }

type TranscriptResponse = { markdown :: String }

type UpdateCheckResponse =
  { updateAvailable :: Boolean
  , currentVersion :: String
  , latestVersion :: String
  }
