module Endpoints.Timeout
  ( statusPollingTimeout
  , uploadTimeout
  , withTimeout
  ) where

import Prelude

import Control.Parallel (parOneOf)
import Control.Monad.Error.Class (throwError)
import Data.Either (either)
import Data.Maybe (Maybe(..))
import Data.Time.Duration (Milliseconds(..))
import Effect.Aff (Aff, delay, try)
import Effect.Class (liftEffect)
import MinsiErrors (MinsiError, throwMinsiError)

-- | Overall budget for the status polling of one run (spec: `config.status_polling_timeout`).
statusPollingTimeout :: Milliseconds
statusPollingTimeout = Milliseconds 150000.0

-- | Overall budget for sending the local file (spec: `config.upload_timeout`).
uploadTimeout :: Milliseconds
uploadTimeout = Milliseconds 150000.0

-- | Runs the action; if it has not finished within the budget it is cancelled
-- | and the given error is thrown.
withTimeout :: forall a. Milliseconds -> MinsiError -> Aff a -> Aff a
withTimeout budget err action = do
  -- Both branches must succeed: a parallel alternative takes the first
  -- success and ignores a failing branch. The action is wrapped in `try` so
  -- its own failure wins the race immediately and is rethrown unchanged.
  result <- parOneOf [ Just <$> try action, Nothing <$ delay budget ]
  case result of
    Nothing -> liftEffect (throwMinsiError err)
    Just outcome -> either throwError pure outcome
