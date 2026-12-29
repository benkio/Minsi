module Contracts.Api where

import Model.State.State (Source)

type DownloadRequest = { source :: Source }

type StatusResponse = { status :: String, description :: String }

type CheckDependenciesResponse = { missedDependencies :: Array String }

type ConfigResponse =
  { autosubProvider :: String
  , autosubEnabled :: Boolean
  , autosubMaxSeconds :: Int
  }

type AutoSubProviderRequest = { autosubProvider :: String }

type TranscriptResponse = { markdown :: String }

type UpdateCheckResponse =
  { updateAvailable :: Boolean
  , currentVersion :: String
  , latestVersion :: String
  }
