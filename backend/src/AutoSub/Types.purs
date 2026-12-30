-- | Shared value types of the automatic subtitle drafts (#188, spec:
-- | TimedWord, DraftRow and the AutoSubProvider contract in minsi.allium).
module AutoSub.Types where

import Prelude

import Control.Monad.Except (ExceptT)
import Data.Maybe (Maybe)
import Effect.Aff (Aff)
import Model.State.State (Subtitle)
import Node.Path (FilePath)

-- | One word on the clip's own timeline, in whole milliseconds rounded down
-- | from the provider's times. Confidence is present only when the provider
-- | reports it (whisper.cpp does, Gemini and ytdlp do not).
type TimedWord =
  { text :: String
  , startMs :: Int
  , endMs :: Int
  , confidence :: Maybe Number
  }

-- | A draft subtitle row and the lowest confidence among its words, if any.
type DraftRow =
  { subtitle :: Subtitle
  , confidence :: Maybe Number
  }

-- | What a provider may need to transcribe a clip: the clip's audio file
-- | (gemini, local) or its source video URL and position in it (ytdlp).
type ClipInput =
  { audioPath :: Maybe FilePath
  , sourceUrl :: Maybe String
  , startMs :: Int
  , endMs :: Int
  , language :: String
  }

-- | Provider failures are contained: they fail only the draft request.
data ProviderError
  = ProviderUnavailable String -- ^ no key, model, source URL, captions or tool
  | ProviderFailed String -- ^ the provider errored, timed out or returned no words

derive instance Eq ProviderError

instance Show ProviderError where
  show = case _ of
    ProviderUnavailable s -> "Provider unavailable: " <> s
    ProviderFailed s -> "Provider failed: " <> s

-- | The single provider interface: a clip in, timed words out. Failures are
-- | values ('ProviderError'), never exceptions.
type AutoSubProviderImpl =
  { precheck :: ClipInput -> ExceptT ProviderError Aff Unit
  -- ^ Fails with 'ProviderUnavailable' when the configuration or the source
  -- cannot work, before any audio is prepared. Gets no audio path.
  , transcribe :: ClipInput -> ExceptT ProviderError Aff (Array TimedWord)
  }
