module Startup.StartupChecks (runStartupChecks) where

import Prelude

import Effect.Aff (Aff, try)
import Handlers.Global.ErrorHandlers (genericErrorsHandlerEither)
import Startup.AutoSubConfig (loadAutoSubConfig)
import Startup.CheckDependencies (checkDependecies)
import Startup.CheckUpdates (checkUpdates)

-- | All checks always run, update check first: an outdated version does not
-- | skip the dependency check, and every problem found is reported. Config is
-- | loaded first so the UI knows whether automatic drafts are enabled.
runStartupChecks :: Aff Unit
runStartupChecks = do
  try loadAutoSubConfig >>= genericErrorsHandlerEither
  try checkUpdates >>= genericErrorsHandlerEither
  try checkDependecies >>= genericErrorsHandlerEither
