-- | Entry point of the single AutoSubProvider interface (#188): pick the
-- | implementation for the configured provider and turn its timed words into
-- | draft rows with the shared grouping. Failures are returned as a
-- | 'ProviderError', never thrown into a pipeline.
module AutoSub.Provider
  ( providerFor
  , transcribeRows
  ) where

import Prelude

import AutoSub.Providers.Gemini (geminiProvider)
import AutoSub.Providers.Local (localProvider)
import AutoSub.Providers.Ytdlp (ytdlpProvider)
import AutoSub.RowGrouping (groupRows)
import AutoSub.Types (AutoSubProviderImpl, ClipInput, DraftRow, ProviderError(..))
import Config (AutoSubProvider(..))
import Control.Monad.Except (runExceptT, throwError)
import Data.Array as Array
import Data.Either (Either)
import Data.Maybe (Maybe(..))
import Effect.Aff (Aff)

-- | The implementation for a configured provider; Nothing when off.
providerFor :: { geminiApiKey :: Maybe String } -> AutoSubProvider -> Maybe AutoSubProviderImpl
providerFor settings = case _ of
  AutoSubOff -> Nothing
  AutoSubYtdlp -> Just ytdlpProvider
  AutoSubGemini -> Just (geminiProvider settings.geminiApiKey)
  AutoSubLocal -> Just localProvider

-- | Transcribes and groups into rows. A provider that returns no words is a
-- | failure, so an empty draft is never presented as success.
transcribeRows :: AutoSubProviderImpl -> ClipInput -> Aff (Either ProviderError (Array DraftRow))
transcribeRows impl clip = runExceptT do
  words <- impl.transcribe clip
  when (Array.null words) $ throwError (ProviderFailed "no words were returned")
  pure (groupRows words)
