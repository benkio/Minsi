module Api.Router where

import Prelude

import Api.HttpLog (logIncomingPost)
import Controller.AutoSubController (autoSubController)
import Controller.CheckDependenciesController (checkDependenciesController)
import Controller.ComputeController (computeController)
import Controller.ConfigController (configController)
import Controller.ErrorHandlers (generalErrorHandler)
import Controller.DownloadController (downloadController)
import Controller.OutputController (outputController)
import Controller.ResetController (resetController)
import Controller.StatusController (statusController)
import Controller.TranscriptController (transcriptController)
import Controller.UpdateCheckController (updateCheckController)
import Controller.UploadController (uploadController)
import InMemoryDB (Store)
import Middleware.MulterUpload (multerUploadMiddleware)
import Node.Express.App (App, get, post, useAtExternal)
import Node.Express.Handler (Handler)
import Node.Express.Response (setResponseHeader)

router :: Store -> App
router store = do
  get "/config" configController
  post "/checkDependencies" (controllerLogic "/checkDependencies" (checkDependenciesController store))
  post "/compute" (controllerLogic "/compute" (computeController store))
  post "/status" (controllerLogic "/status" (statusController store))
  post "/transcript" (controllerLogic "/transcript" (transcriptController store))
  post "/autosub" (controllerLogic "/autosub" autoSubController)
  get "/download/:videoId" (controllerLogic "/download" (downloadController store))
  get "/output/:name/:kind" outputController
  post "/updateCheck" (controllerLogic "/updateCheck" (updateCheckController store))
  post "/reset" (controllerLogic "/reset" (resetController store))
  useAtExternal "/upload" multerUploadMiddleware
  post "/upload" (controllerLogic "/upload" (uploadController store))

defaultResponseSettings :: Handler
defaultResponseSettings = setResponseHeader "Access-Control-Allow-Origin" "*"

controllerLogic :: String -> Handler -> Handler
controllerLogic route logic =
  generalErrorHandler route $ defaultResponseSettings *> logIncomingPost route *> logic
