module Command.Ffmpeg.Transcription where

import Prelude

import Command.Ffmpeg.TranscriptRestoration (restoreTranscriptWithFallback)
import Constants (md)
import Control.Monad.Error.Class (catchError)
import Data.Array (head)
import Data.Maybe (Maybe(..), maybe)
import Data.String (joinWith, split)
import Data.String.Common (trim)
import Data.String.Pattern (Pattern(..))
import Data.Traversable (traverse)
import Effect (Effect)
import Effect.Aff (Aff)
import Effect.Class (liftEffect)
import Effect.Console (log)
import Effect.Exception (Error, message)
import MinsiErrors (MinsiError(..), throwMinsiError)
import Model.State.State (Color(..), Font(..), State(..), Subtitle(..), subtitlesToString)
import Node.Encoding (Encoding(..))
import Node.FS.Sync (writeTextFile)
import Node.Library.Execa (ExecaResult)

makeTranscription :: (Effect Boolean) -> State -> Aff (Array ExecaResult)
makeTranscription isCancelled (State { filename, subtitles }) =
  catchError
    ( do
        filepath <- liftEffect $ md filename
        let transcriptionRaw = subtitlesToString subtitles (Just subtitlesToMarkdown)
        transcriptionRestored <- restoreTranscriptGroupedByLine transcriptionRaw
        -- Restoration can take long enough for cleanup to delete the output
        -- files; do not recreate them for a cancelled run.
        cancelled <- liftEffect isCancelled
        when cancelled $ liftEffect $ throwMinsiError (TranscriptionError "Computation cancelled")
        liftEffect $ log $ "[Transcription] Execute Command: write file " <> show filepath
        liftEffect $ writeTextFile UTF8 filepath transcriptionRestored
        pure []
    )
    (\e -> liftEffect $ throwMinsiError (toTranscriptionError e))

toTranscriptionError :: Error -> MinsiError
toTranscriptionError e = TranscriptionError (transcriptionErrorDetails e)

transcriptionErrorDetails :: Error -> String
transcriptionErrorDetails e = "type=" <> show e <> "; message=" <> message e

subtitlesToMarkdown :: Array Subtitle -> String
subtitlesToMarkdown subtitles =
  emphasis <> subtitlesLine <> emphasis
  where
  subtitlesLine = joinWith " " (map (\(Subtitle { value }) -> value) subtitles)
  emphasis = maybe "" subtitleToEnphasisChar (head subtitles)

restoreTranscriptGroupedByLine :: String -> Aff String
restoreTranscriptGroupedByLine = restoreTranscriptGroupedByLineWith restoreTranscriptWithFallback

restoreTranscriptGroupedByLineWith :: (String -> Aff String) -> String -> Aff String
restoreTranscriptGroupedByLineWith restoreLineWithFallback text = do
  restoredLines <- traverse restoreLine (split (Pattern "\n") text)
  pure $ joinWith "\n" restoredLines
  where
  restoreLine line
    | trim line == "" = pure line
    | otherwise = restoreLineWithFallback line

subtitleToMarkdown :: Subtitle -> String
subtitleToMarkdown subtitle@(Subtitle { value }) =
  enphasis <> value <> enphasis
  where
  enphasis = subtitleToEnphasisChar subtitle

subtitleToEnphasisChar :: Subtitle -> String
subtitleToEnphasisChar (Subtitle { font: ArialBlack, color: Yellow }) = "_"
subtitleToEnphasisChar (Subtitle { font: ArialBlack, color: LightOrange }) = "*"
subtitleToEnphasisChar (Subtitle { font: ArialBlack, color: LightGreen }) = "`"
subtitleToEnphasisChar _ = ""
