module Controller.UploadController where

import Prelude

import Api.HttpLog (respondJsonPost)
import Constants (rawOutput)
import Conversion.Filename (extractBaseName, buildUploadedFilename, isSafeFileName)
import Domain.ProcessStatus (ProcessStatus(..), isFinished)
import Effect (Effect)
import Data.Maybe (Maybe(..), maybe)
import Data.Nullable (Nullable, toMaybe)
import Data.Tuple (Tuple(..))
import Effect.Class (liftEffect)
import Effect.Console (log)
import InMemoryDB (Store, insert, lookupProcessStatus)
import Node.Buffer (Buffer)
import Node.Express.Handler (Handler, HandlerM(..))
import Node.Express.Types (Request)
import Node.FS.Sync (writeFile)

foreign import _getUploadedFileOriginalName :: Request -> Nullable String
foreign import _getUploadedFileBuffer :: Request -> Nullable Buffer

-- | Get the uploaded file from the request (set by multer). Use after multer middleware.
getUploadedFile :: HandlerM (Maybe (Tuple String Buffer))
getUploadedFile = HandlerM \req _ _ -> pure $ do
  originalName <- toMaybe $ _getUploadedFileOriginalName req
  buffer <- toMaybe $ _getUploadedFileBuffer req
  pure $ Tuple originalName buffer

uploadController :: Store -> Handler
uploadController store = do
  liftEffect $ log "[Upload Controller] Received a Request"
  fileBufferMaybe <- getUploadedFile
  maybe noFileResponse (handleUpload store) fileBufferMaybe

noFileResponse :: Handler
noFileResponse = do
  liftEffect $ log "[Upload Controller] no file in request (expect multipart/form-data with field 'file')"
  respondJsonPost "/upload" 400 { received: false, error: "No file in request" }

handleUpload :: Store -> Tuple String Buffer -> Handler
handleUpload store (Tuple fullFilename buffer) = do
  if isSafeFileName fullFilename then do
    existing <- liftEffect $ lookupProcessStatus (extractBaseName fullFilename) store
    if uploadAllowed (_.processStatus <$> existing) then do
      liftEffect $ saveUploadedFile store fullFilename buffer
      respondJsonPost "/upload" 200 { received: true, message: "File uploaded" }
    else do
      liftEffect $ log "[Upload Controller] rejected upload: Pending Computation"
      respondJsonPost "/upload" 500 { received: false, error: "Pending Computation" }
  else do
    liftEffect $ log "[Upload Controller] rejected unsafe file name"
    respondJsonPost "/upload" 400 { received: false, error: "Unsafe file name" }

-- | An upload is accepted unless the job for that output name is pending.
uploadAllowed :: Maybe ProcessStatus -> Boolean
uploadAllowed = maybe true isFinished

saveUploadedFile :: Store -> String -> Buffer -> Effect Unit
saveUploadedFile store fullFilename buffer = do
  let
    filename = extractBaseName fullFilename
    -- Always saved as .mp4: extraction expects that name and ffmpeg probes
    -- the real container, whatever the original extension was.
    uploadedFilename = buildUploadedFilename filename ".mp4"
  log $ "[Upload Controller] uploaded file " <> fullFilename
  outputFilename <- rawOutput uploadedFilename
  log $ "[Upload Controller] Write file to " <> outputFilename
  writeFile outputFilename buffer
  log $ "[Upload Controller] Save path to Db for: " <> filename
  insert filename Nothing (LocalFileUploaded outputFilename) store
