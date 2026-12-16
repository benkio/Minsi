module Main where

import Prelude

import Config (serverPort)
import Effect (Effect)
import Effect.Console (log)
import Job.CleanupOutput (runCleanupJob)
import Node.Express.App (App, listenHttp)
import Node.Express.Types (Port(..))
import Middleware.Middlewares (registerMiddlewares)
import Api.Router (router)
import InMemoryDB (Store, initStore)

main :: Effect Unit
main = do
  store <- initStore
  runCleanupJob store
  port <- serverPort
  let app = buildApp store
  _ <- listenHttp app (Port port) \_ -> do
    log $ "Server listening on http://localhost:" <> show port
  pure unit

buildApp :: Store -> App
buildApp store = do
  registerMiddlewares
  router store
