module Controller.OutputController where

import Prelude

import Api.HttpLog (respondJsonPost)
import Constants (gif, md, mp3, mp4)
import Controller.TranscriptController (isValidTranscriptFilename)
import Data.Maybe (Maybe(..))
import Data.String (Pattern(..), contains)
import Effect (Effect)
import Data.Either (Either(..), either)
import Effect.Aff (launchAff_, makeAff, nonCanceler, runAff_)
import Effect.Class (liftEffect)
import Effect.Console (log)
import Effect.Exception (Error, message)
import Node.Express.Handler (Handler, HandlerM(..))
import Node.Express.Request (getRouteParam)
import Node.Express.Types (Response)
import Node.Express.Response (end, headersSent, sendFile, setContentType)
import Node.FS.Sync (exists)
import Node.Path (FilePath)

-- | The downloadable kinds of output file.
data OutputKind
  = Video
  | Gif
  | Audio
  | Transcript

derive instance Eq OutputKind

instance Show OutputKind where
  show Video = "video"
  show Gif = "gif"
  show Audio = "audio"
  show Transcript = "transcript"

parseOutputKind :: String -> Maybe OutputKind
parseOutputKind = case _ of
  "video" -> Just Video
  "gif" -> Just Gif
  "audio" -> Just Audio
  "transcript" -> Just Transcript
  _ -> Nothing

-- | The file name published for an output of the given kind
-- | (<name>.mp4, <name>Gif.mp4, <name>.mp3, <name>.md).
outputFileName :: OutputKind -> String -> String
outputFileName kind name = case kind of
  Video -> name <> ".mp4"
  Gif -> name <> "Gif.mp4"
  Audio -> name <> ".mp3"
  Transcript -> name <> ".md"

outputFilePath :: OutputKind -> String -> Effect FilePath
outputFilePath kind = case kind of
  Video -> mp4
  Gif -> gif
  Audio -> mp3
  Transcript -> md

-- | GET /output/:name/:kind
outputController :: Handler
outputController = do
  maybeName <- getRouteParam "name"
  maybeKind <- getRouteParam "kind"
  case maybeName, maybeKind >>= parseOutputKind of
    Just name, Just kind
      | isValidTranscriptFilename name -> sendOutput name kind
    _, Nothing ->
      respondJsonPost "/output" 400 { error: "Bad Request: unknown output kind (video, gif, audio, transcript)" }
    _, _ ->
      respondJsonPost "/output" 400 { error: "Bad Request: invalid output name" }

-- | True when a transfer error means the file is gone (it can vanish between
-- | the existence check and the transfer, e.g. when the retention sweep runs).
isMissingFileError :: Error -> Boolean
isMissingFileError e = contains (Pattern "ENOENT") (message e)

-- | The Express handler wrapper calls `next` as soon as the handler's Aff
-- | completes, and `sendFile` returns before the transfer is done: the request
-- | would fall through to the 404 handler and the transfer would be aborted.
-- | The Aff therefore completes only once the response has closed.
sendOutput :: String -> OutputKind -> Handler
sendOutput name kind = HandlerM \req resp nxt ->
  let
    -- Lets the (Effect) transfer callback finish the response with a handler.
    finishWith (HandlerM h) = launchAff_ (h req resp nxt)
    (HandlerM run) = sendOutputWith finishWith name kind
  in
    makeAff \done -> do
      _onResponseClosed resp (done (Right unit))
      runAff_ (either (done <<< Left) pure) (run req resp nxt)
      pure nonCanceler

foreign import _onResponseClosed :: Response -> Effect Unit -> Effect Unit

sendOutputWith :: (Handler -> Effect Unit) -> String -> OutputKind -> Handler
sendOutputWith finishWith name kind = do
  filepath <- liftEffect $ outputFilePath kind name
  present <- liftEffect $ exists filepath
  if present then
    sendFile filepath (onSendError finishWith name kind)
  else
    respondMissing name kind

-- | A failed transfer must still complete the response: the named JSON 404 when
-- | the file vanished, a JSON 500 for other failures before headers were sent,
-- | and termination of the connection when the response already started.
onSendError :: (Handler -> Effect Unit) -> String -> OutputKind -> Error -> Effect Unit
onSendError finishWith name kind e = do
  log ("[Output Controller] send failed: " <> show e)
  finishWith do
    sent <- headersSent
    if sent then end
    else do
      -- sendFile may already have set the media Content-Type, which res.json
      -- would keep; reset it so the error body is labelled as JSON.
      setContentType "application/json"
      if isMissingFileError e then respondMissing name kind
      else respondJsonPost "/output" 500
        { error: "Failed to send output: " <> outputFileName kind name }

respondMissing :: String -> OutputKind -> Handler
respondMissing name kind = do
  liftEffect $ log ("[Output Controller] missing output " <> outputFileName kind name)
  respondJsonPost "/output" 404
    { error: "Output not found: " <> outputFileName kind name <> " (" <> show kind <> " of " <> name <> ")" }
