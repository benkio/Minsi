module Startup.StartupChecks (runStartupChecks) where

import Prelude

import Effect.Aff (Aff, try)
import Handlers.Global.ErrorHandlers (genericErrorsHandlerEither)
import Startup.CheckDependencies (checkDependecies)
import Startup.CheckUpdates (checkUpdates)

-- | Both checks always run, update check first: an outdated version does not
-- | skip the dependency check, and every problem found is reported.
runStartupChecks :: Aff Unit
runStartupChecks = do
  try checkUpdates >>= genericErrorsHandlerEither
  try checkDependecies >>= genericErrorsHandlerEither
