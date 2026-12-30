-- | AutoSubProvider selection and failure containment (#188).
module Test.AutoSub.ProviderSpec where

import Prelude

import AutoSub.Provider (providerFor, transcribeRows)
import AutoSub.Providers.Gemini (geminiProvider)
import AutoSub.Providers.Ytdlp (ytdlpProvider)
import AutoSub.Types (ClipInput, ProviderError(..))
import Config (AutoSubProvider(..))
import Data.Either (Either(..))
import Data.Maybe (Maybe(..), isJust, isNothing)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

clip :: ClipInput
clip = { audioPath: Nothing, sourceUrl: Nothing, startMs: 0, endMs: 5000, language: "it" }

spec :: Spec Unit
spec = describe "automatic subtitle providers" do
  it "has no implementation when off, one for each other provider" do
    isNothing (providerFor { geminiApiKey: Nothing } AutoSubOff) `shouldEqual` true
    isJust (providerFor { geminiApiKey: Nothing } AutoSubYtdlp) `shouldEqual` true
    isJust (providerFor { geminiApiKey: Nothing } AutoSubGemini) `shouldEqual` true
    isJust (providerFor { geminiApiKey: Nothing } AutoSubLocal) `shouldEqual` true

  -- obligation: AutoSubProvider.ProviderUnavailableIsContained
  it "reports gemini without a key as unavailable, not as an exception" do
    r <- transcribeRows (geminiProvider Nothing) clip { audioPath = Just "a.mp3" }
    r `shouldEqual` Left (ProviderUnavailable "MINSI_GEMINI_API_KEY is not set")

  it "reports ytdlp without a source URL as unavailable" do
    r <- transcribeRows ytdlpProvider clip
    r `shouldEqual` Left (ProviderUnavailable "no known source URL for this clip")

  it "reports a provider that returns no words as failed" do
    r <- transcribeRows { precheck: \_ -> pure unit, transcribe: \_ -> pure [] } clip
    r `shouldEqual` Left (ProviderFailed "no words were returned")
