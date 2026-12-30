-- | Draft subtitle generation for `POST /autosub` (#189). A draft is for
-- | review only: it creates no job, keeps no output file (the clip's audio is
-- | a scratch file removed afterwards) and never touches existing rows.
module AutoSub.Draft
  ( DraftError(..)
  , DraftEnv
  , clipInputFor
  , checkClipLength
  , generateDraft
  , scratchClipName
  ) where

import Prelude

import AutoSub.Provider (providerFor, transcribeRows)
import AutoSub.Run (AutoSubM, fromAff, runStep, withCleanup)
import AutoSub.Types (ClipInput, DraftRow, ProviderError(..))
import Command.Ffmpeg.Mp3 (extractMp3)
import Compute.Pipeline (extractClipVideo)
import Config (AutoSubProvider(..))
import Constants (mp3, mp4)
import Control.Monad.Except (ExceptT(..), except, runExceptT, throwError, withExceptT)
import Data.Either (Either(..))
import Data.Int (floor)
import Data.Number.Format (fixed, toStringWith)
import Data.Maybe (Maybe(..), maybe)
import Data.Time.Duration (Milliseconds(..))
import Data.URL (toString)
import Effect.Aff (Aff, apathize)
import Effect (Effect)
import Effect.Class (liftEffect)
import Effect.Ref as Ref
import Effect.Unsafe (unsafePerformEffect)
import Effect.Now (now)
import Data.DateTime.Instant (unInstant)
import Model.State.State (DurationRange(..), Source(..), State(..), WURL(..))
import Node.FS.Aff (rm)
import Node.Path (FilePath)

data DraftError
  = ClipTooLong { capSeconds :: Int, lengthMs :: Int }
  | ProviderRejected ProviderError

derive instance Eq DraftError

instance Show DraftError where
  show = case _ of
    ClipTooLong { capSeconds, lengthMs } ->
      "The clip is " <> show lengthMs <> " ms long, over the " <> show capSeconds <> " s limit for automatic subtitle drafts (MINSI_AUTOSUB_MAX_SECONDS); longer clips give worse drafts."
    ProviderRejected e -> show e

type DraftEnv =
  { provider :: AutoSubProvider
  , geminiApiKey :: Maybe String
  , maxSeconds :: Int
  , language :: String
  }

-- | Refuses clips longer than the cap, even when the provider could cope.
checkClipLength :: Int -> DurationRange -> Either DraftError Unit
checkClipLength capSeconds (DurationRange { start: Milliseconds start, end: Milliseconds end }) =
  if lengthMs > capSeconds * 1000 then Left (ClipTooLong { capSeconds, lengthMs }) else Right unit
  where
  lengthMs = floor (end - start)

-- | What the providers get: the source URL and cut position (ytdlp) and,
-- | when given, the clip's audio file on the clip's own timeline.
clipInputFor :: String -> Maybe String -> State -> ClipInput
clipInputFor language audioPath (State { source, cutVideo: DurationRange { start: Milliseconds start, end: Milliseconds end } }) =
  { audioPath
  , sourceUrl: case source of
      WebURL (WURL url) -> Just (toString url)
      LocalFile _ -> Nothing
  , startMs: floor start
  , endMs: floor end
  , language
  }

generateDraft :: DraftEnv -> State -> Aff (Either DraftError (Array DraftRow))
generateDraft env state@(State { cutVideo }) = runExceptT do
  except (checkClipLength env.maxSeconds cutVideo)
  impl <- maybe off pure (providerFor { geminiApiKey: env.geminiApiKey } env.provider)
  withExceptT ProviderRejected (impl.precheck (clipInputFor env.language Nothing state) *> draftRows impl)
  where
  off = throwError (ProviderRejected (ProviderUnavailable "automatic subtitle drafts are off"))
  draftRows impl = withClipAudio env.provider state \audio ->
    ExceptT (transcribeRows impl (clipInputFor env.language audio state))

-- | Providers that send audio (gemini, local) get the clip's audio as a
-- | scratch mp3, removed afterwards; ytdlp works from captions and gets none.
withClipAudio :: forall a. AutoSubProvider -> State -> (Maybe FilePath -> AutoSubM a) -> AutoSubM a
withClipAudio provider (State { source, filename, cutVideo }) use =
  if needsAudio provider then do
    name <- liftEffect scratchName
    withCleanup (removeClipFiles name) do
      fromAff $ extractClipVideo source filename name cutVideo
      runStep "ffmpeg" (extractMp3 name)
      liftEffect (mp3 name) >>= use <<< Just
  else
    use Nothing

needsAudio :: AutoSubProvider -> Boolean
needsAudio = case _ of
  AutoSubGemini -> true
  AutoSubLocal -> true
  AutoSubYtdlp -> false
  AutoSubOff -> false

removeClipFiles :: String -> Aff Unit
removeClipFiles name = do
  video <- liftEffect (mp4 name)
  audio <- liftEffect (mp3 name)
  apathize (rm video)
  apathize (rm audio)

-- | Scratch name of one draft's clip files: the time in whole milliseconds
-- | (it does not fit an Int) and a counter, so two drafts started in the same
-- | millisecond never share files.
scratchClipName :: Number -> Int -> String
scratchClipName stampMs counter = "autosub_" <> toStringWith (fixed 0) stampMs <> "_" <> show counter

scratchCounter :: Ref.Ref Int
scratchCounter = unsafePerformEffect (Ref.new 0)

scratchName :: Effect String
scratchName = do
  Milliseconds stamp <- unInstant <$> now
  counter <- Ref.modify (_ + 1) scratchCounter
  pure (scratchClipName stamp counter)
