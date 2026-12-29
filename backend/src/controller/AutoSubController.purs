-- | Automatic subtitle draft endpoint off switch (#187); draft generation is
-- | implemented in #189. When the active provider is off the route answers
-- | "disabled" without calling a provider or creating a job.
module Controller.AutoSubController where

import Prelude

import Api.HttpLog (respondJsonPost)
import AutoSubSettings (AutoSubSettings, getAutoSubProvider)
import Config (AutoSubProvider(..))
import Effect.Class (liftEffect)
import Node.Express.Handler (Handler)

autoSubController :: AutoSubSettings -> Handler
autoSubController settings = do
  provider <- liftEffect $ getAutoSubProvider settings
  case provider of
    AutoSubOff ->
      respondJsonPost "/autosub" 400
        { error: "Automatic subtitle drafts are disabled (provider=off)." }
    _ ->
      respondJsonPost "/autosub" 501
        { error: "Automatic subtitle drafts via " <> show provider <> " are not implemented yet." }
