-- | Automatic subtitle draft endpoint off switch (#187); draft generation is
-- | implemented in #189. When MINSI_AUTOSUB_PROVIDER is off the route answers
-- | "disabled" without calling a provider or creating a job.
module Controller.AutoSubController where

import Prelude

import Api.HttpLog (respondJsonPost)
import Config (AutoSubProvider(..), autoSubConfig)
import Effect.Class (liftEffect)
import Node.Express.Handler (Handler)

autoSubController :: Handler
autoSubController = do
  { provider } <- liftEffect autoSubConfig
  case provider of
    AutoSubOff ->
      respondJsonPost "/autosub" 400
        { error: "Automatic subtitle drafts are disabled (MINSI_AUTOSUB_PROVIDER=off)." }
    _ ->
      respondJsonPost "/autosub" 501
        { error: "Automatic subtitle drafts via " <> show provider <> " are not implemented yet." }
