module Main where

import Prelude

import Api.Router (router)
import AutoSubSettings (AutoSubSettings, initAutoSubSettings)
import Config (serverPort)
import Effect (Effect)
import Effect.Console (log)
import InMemoryDB (Store, initStore)
import Job.CleanupOutput (runCleanupJob)
import Middleware.Middlewares (registerMiddlewares)
import Node.Express.App (App, listenHttp)
import Node.Express.Types (Port(..))

main :: Effect Unit
main = do
  store <- initStore
  settings <- initAutoSubSettings
  runCleanupJob store
  port <- serverPort
  let app = buildApp store settings
  _ <- listenHttp app (Port port) \_ -> do
    log $ "Server listening on http://localhost:" <> show port
  pure unit

buildApp :: Store -> AutoSubSettings -> App
buildApp store settings = do
  registerMiddlewares
  router store settings
