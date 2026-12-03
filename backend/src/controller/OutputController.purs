module Controller.OutputController where

import Prelude

import Api.HttpLog (respondJsonPost)
import Constants (gif, md, mp3, mp4)
import Controller.TranscriptController (isValidTranscriptFilename)
import Data.Maybe (Maybe(..))
import Effect (Effect)
import Effect.Class (liftEffect)
import Effect.Console (log)
import Node.Express.Handler (Handler)
import Node.Express.Request (getRouteParam)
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

-- | GET /output/:name/:kind (also answers HEAD)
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

-- | The route only confirms that the output exists (or names the missing one):
-- | the file itself is downloaded from the static output folder, so nothing is
-- | streamed from here and the handler can complete right away.
sendOutput :: String -> OutputKind -> Handler
sendOutput name kind = do
  filepath <- liftEffect $ outputFilePath kind name
  present <- liftEffect $ exists filepath
  if present then
    respondJsonPost "/output" 200 { exists: true, output: outputFileName kind name }
  else
    respondMissing name kind

respondMissing :: String -> OutputKind -> Handler
respondMissing name kind = do
  liftEffect $ log ("[Output Controller] missing output " <> outputFileName kind name)
  respondJsonPost "/output" 404
    { error: "Output not found: " <> outputFileName kind name <> " (" <> show kind <> " of " <> name <> ")" }
