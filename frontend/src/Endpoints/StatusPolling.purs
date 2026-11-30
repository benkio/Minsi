module Endpoints.StatusPolling where

import Prelude

import Contracts.Api (StatusResponse)
import Control.Monad.Rec.Class (Step(..), tailRecM)
import Data.Maybe (Maybe(..), fromMaybe)
import Data.Time.Duration (Milliseconds(..))
import Domain.ProcessStatus (ProcessStatus(..), statusFromResponse)
import Effect.Aff (Aff, delay)
import Effect.Class (liftEffect)
import Endpoints.Status (callStatus)
import Main.MinsiErrors (MinsiError(..), throwMinsiError)

data PollingResult
  = PollingCompleted
  | PollingCancelled

derive instance Eq PollingResult
instance Show PollingResult where
  show PollingCompleted = "PollingCompleted"
  show PollingCancelled = "PollingCancelled"

waitForStatus :: String -> ProcessStatus -> Maybe (String -> Int -> Aff Unit) -> Aff PollingResult
waitForStatus = pollStatus callStatus (Milliseconds 600.0)

-- | Poll `fetchStatus` until the target status, a cancellation or a failure.
-- | The fetcher and interval are parameters so the loop can be tested offline.
pollStatus :: (String -> Aff StatusResponse) -> Milliseconds -> String -> ProcessStatus -> Maybe (String -> Int -> Aff Unit) -> Aff PollingResult
pollStatus fetchStatus interval filename target maybeHandler = tailRecM step 0
  where
  handler = fromMaybe (\_ _ -> pure unit) maybeHandler
  step idx = do
    response <- fetchStatus filename
    case statusFromResponse response of
      Just Cancelled -> pure $ Done PollingCancelled
      Just (Failed _) -> liftEffect $ throwMinsiError (ComputeFailed response.description)
      _ | response.status == show target -> pure $ Done PollingCompleted
      _ -> handler response.description idx *> delay interval $> Loop (idx + 1)
