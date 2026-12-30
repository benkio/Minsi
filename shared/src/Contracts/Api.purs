module Contracts.Api where

import Data.Maybe (Maybe)
import Model.State.State (Source, Subtitle)

type DownloadRequest = { source :: Source }

type StatusResponse = { status :: String, description :: String }

type CheckDependenciesResponse = { missedDependencies :: Array String }

type ConfigResponse =
  { autosubProvider :: String
  , autosubEnabled :: Boolean
  , autosubMaxSeconds :: Int
  }

type AutoSubProviderRequest = { autosubProvider :: String }

-- | One draft row: a subtitle in the existing shape and the lowest word
-- | confidence, absent when the provider reports none.
type AutoSubDraftRow = { subtitle :: Subtitle, confidence :: Maybe Number }

type AutoSubDraftResponse = { rows :: Array AutoSubDraftRow }

type TranscriptResponse = { markdown :: String }

type UpdateCheckResponse =
  { updateAvailable :: Boolean
  , currentVersion :: String
  , latestVersion :: String
  }
