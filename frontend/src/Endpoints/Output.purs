module Endpoints.Output
  ( OutputKind(..)
  , allOutputKinds
  , outputKindSegment
  , outputCheckUrl
  , outputKindFileType
  , missingOutputMessage
  , checkOutputExists
  ) where

import Prelude

import Constants (outputPath, suggestedDownloadName)
import Effect.Aff (Aff)
import Effect.Class (liftEffect)
import Fetch (Method(..), fetch)
import MinsiErrors (MinsiError(..), throwMinsiError)

-- | The downloadable outputs of a run (backend route `GET /output/:name/:kind`).
data OutputKind
  = Video
  | Gif
  | Audio
  | Transcript

derive instance Eq OutputKind

instance Show OutputKind where
  show = outputKindSegment

allOutputKinds :: Array OutputKind
allOutputKinds = [ Video, Gif, Audio, Transcript ]

-- | The `:kind` path segment the service expects.
outputKindSegment :: OutputKind -> String
outputKindSegment = case _ of
  Video -> "video"
  Gif -> "gif"
  Audio -> "audio"
  Transcript -> "transcript"

-- | The file type understood by `Constants.fromType` / `suggestedDownloadName`.
outputKindFileType :: OutputKind -> String
outputKindFileType = case _ of
  Video -> "mp4"
  Gif -> "gif"
  Audio -> "mp3"
  Transcript -> "md"

-- | Relative to the page origin, like the download links (`Constants.outputPath`), so
-- | both requests reach the same server whatever port the app is published on.
outputCheckUrl :: String -> OutputKind -> String
outputCheckUrl name kind = outputPath <> name <> "/" <> outputKindSegment kind

missingOutputMessage :: String -> OutputKind -> String
missingOutputMessage name kind =
  "Output not found: " <> suggestedDownloadName name (outputKindFileType kind)
    <> " ("
    <> outputKindSegment kind
    <> " of "
    <> name
    <> ")"

-- | Asks the service whether the output exists (HEAD, so the file is not
-- | transferred). A 404 is reported as `OutputMissing`; any other failure as
-- | an `ErrorResponse`.
checkOutputExists :: String -> OutputKind -> Aff Unit
checkOutputExists name kind = do
  response <- fetch (outputCheckUrl name kind) { method: HEAD }
  if response.ok then pure unit
  else if response.status == 404 then liftEffect $ throwMinsiError (OutputMissing (missingOutputMessage name kind))
  else liftEffect $ throwMinsiError (ErrorResponse response.status (outputCheckUrl name kind))
