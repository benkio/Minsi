module Endpoints.StatusPolling where

import Prelude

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

waitForStatus :: String -> ProcessStatus -> Maybe (String -> Int -> Aff Unit) -> Aff PollingResult
waitForStatus filename target maybeHandler = tailRecM pollStatus 0
  where
  handler = fromMaybe (\_ _ -> pure unit) maybeHandler
  pollStatus idx = do
    response <- callStatus filename
    case statusFromResponse response of
      Just Cancelled -> pure $ Done PollingCancelled
      Just (Failed _) -> liftEffect $ throwMinsiError (ComputeFailed response.description)
      _ | response.status == show target -> pure $ Done PollingCompleted
      _ -> handler response.description idx *> delay (Milliseconds 600.0) $> Loop (idx + 1)
