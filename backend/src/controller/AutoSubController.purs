-- | `POST /autosub` (#189): a draft of subtitle rows for the requested clip.
-- | When the active provider is off the route answers "disabled" without
-- | reading the request, calling a provider or creating a job.
module Controller.AutoSubController where

import Prelude

import Api.HttpLog (respondJsonPost)
import AutoSub.Draft (DraftError(..), generateDraft)
import AutoSub.Types (DraftRow, ProviderError(..))
import AutoSubSettings (AutoSubSettings, getAutoSubProvider)
import Config (AutoSubProvider(..))
import Contracts.Api (AutoSubDraftResponse)
import Data.Array (fromFoldable)
import Data.Bifunctor (lmap)
import Data.Either (either)
import Effect.Aff.Class (liftAff)
import Effect.Class (liftEffect)
import Model.State.State (validateState)
import Node.Express.Handler (Handler)
import Node.Express.Request (getBody')
import Yoga.JSON (read)

autoSubController :: AutoSubSettings -> Handler
autoSubController settings = do
  provider <- liftEffect $ getAutoSubProvider settings
  case provider of
    AutoSubOff -> respondJsonPost route 400 { error: disabledMessage }
    _ -> do
      body <- getBody'
      either invalidRequest (draft provider) (validateState =<< lmap (fromFoldable <<< map show) (read body))
  where
  route = "/autosub"
  invalidRequest errors = respondJsonPost route 400 { error: "Bad Request: Failed to parse state: " <> show errors }
  draft provider state = do
    result <- liftAff $ generateDraft
      { provider, geminiApiKey: settings.geminiApiKey, maxSeconds: settings.maxSeconds, language: draftLanguage }
      state
    either failure success result
  success rows = respondJsonPost route 200 (draftResponse rows)
  failure e = respondJsonPost route (statusOf e) { error: show e }

-- | The answer while the provider is off (spec: AutoSubDraftOff).
disabledMessage :: String
disabledMessage = "Automatic subtitle drafts are disabled (provider=off)."

-- | Spoken language sent to the providers (the evaluation set is Italian).
draftLanguage :: String
draftLanguage = "it"

draftResponse :: Array DraftRow -> AutoSubDraftResponse
draftResponse rows = { rows }

-- | 400 for requests the service refuses, 422 when this provider cannot
-- | handle the clip (no key, model, source URL or captions), 502 when the
-- | provider failed.
statusOf :: DraftError -> Int
statusOf = case _ of
  ClipTooLong _ -> 400
  ProviderRejected (ProviderUnavailable _) -> 422
  ProviderRejected (ProviderFailed _) -> 502
