-- | Runtime automatic subtitle provider selection (#187). Validates the
-- | requested provider, updates the shared in-memory setting and returns the
-- | updated non-secret configuration.
module Controller.AutoSubProviderController where

import Prelude

import Api.HttpLog (respondJsonPost)
import AutoSubSettings (AutoSubSettings, setAutoSubProvider)
import Config (parseAutoSubProviderInput)
import Control.Monad.Except (runExcept)
import Controller.ConfigController (configResponse)
import Contracts.Api (AutoSubProviderRequest)
import Data.Either (either)
import Data.Maybe (maybe)
import Effect.Class (liftEffect)
import Effect.Console (log)
import Node.Express.Handler (Handler)
import Node.Express.Request (getBody)

autoSubProviderController :: AutoSubSettings -> Handler
autoSubProviderController settings = do
  bodyResult <- getBody
  either
    (\errors -> badRequest ("Failed to parse request body: " <> show errors))
    (\(request :: AutoSubProviderRequest) -> selectProvider settings request.autosubProvider)
    (runExcept bodyResult)

selectProvider :: AutoSubSettings -> String -> Handler
selectProvider settings raw =
  maybe
    (badRequest ("Unknown automatic subtitle provider: " <> show raw))
    ( \provider -> do
        liftEffect $ setAutoSubProvider settings provider
        respondJsonPost "/autosubProvider" 200 (configResponse provider settings.maxSeconds)
    )
    (parseAutoSubProviderInput raw)

badRequest :: String -> Handler
badRequest details = do
  liftEffect $ log $ "[AutoSubProvider Controller] " <> details
  respondJsonPost "/autosubProvider" 400
    { error: "Invalid automatic subtitle provider: expected off, ytdlp, gemini or local." }
