module Main where

import Prelude

import Effect (Effect)
import Effect.Aff (runAff_)
import Effect.Class (liftEffect)
import Effect.Console (log)
import Handlers.Global.ErrorHandlers (genericErrorsHandler, genericErrorsHandlerEither)
import Handlers.Global.DraftHandler (restoreDraft, setDraftHandlers)
import Handlers.Global.ShareTargetHandler (applySharedLink)
import Handlers.Handlers (setupEventHandlers)
import Startup.StartupChecks (runStartupChecks)

main :: Effect Unit
main = genericErrorsHandler program

program :: Effect Unit
program = do
  runAff_ genericErrorsHandlerEither runStartupChecks
  log "Setup Handlers 🏁"
  liftEffect setupEventHandlers
  log "Setup Handlers ✅"
  liftEffect restoreDraft
  liftEffect applySharedLink
  liftEffect setDraftHandlers
