module Endpoints.StatusPolling where

import Prelude

import Control.Monad.Rec.Class (Step(..), tailRecM)
import Data.Maybe (Maybe, fromMaybe)
import Data.Time.Duration (Milliseconds(..))
import Domain.ProcessStatus (ProcessStatus)
import Effect.Aff (Aff, delay)
import Effect.Class (liftEffect)
import Endpoints.Status (callStatus)
import Main.MinsiErrors (MinsiError(..), throwMinsiError)

waitForStatus :: String -> ProcessStatus -> Maybe (String -> Maybe Number -> Int -> Aff Unit) -> Aff Unit
waitForStatus filename target maybeHandler = tailRecM pollStatus 0
  where
  handler = fromMaybe (\_ _ _ -> pure unit) maybeHandler
  pollStatus idx = do
    response <- callStatus filename
    case response.status of
      "Failed" -> liftEffect $ throwMinsiError (ComputeFailed response.description)
      status | status == (show target) -> pure $ Done unit
      _ -> handler response.description response.progress idx *> delay (Milliseconds 600.0) $> Loop (idx + 1)
