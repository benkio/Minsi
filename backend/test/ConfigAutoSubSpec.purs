-- | Spec obligations for the automatic subtitle configuration (#187):
-- | MINSI_AUTOSUB_PROVIDER, MINSI_GEMINI_API_KEY and
-- | MINSI_AUTOSUB_MAX_SECONDS.
module Test.ConfigAutoSubSpec where

import Prelude

import Config
  ( AutoSubProvider(..)
  , defaultAutoSubMaxSeconds
  , parseAutoSubMaxSeconds
  , parseAutoSubProvider
  , parseGeminiApiKey
  )
import Data.Maybe (Maybe(..))
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = do
  describe "auto subtitle configuration (MINSI_AUTOSUB_PROVIDER)" do
    -- obligation: config-default.autosub_provider
    it "config-default.autosub_provider is off" $
      parseAutoSubProvider Nothing `shouldEqual` AutoSubOff

    it "parses off, ytdlp, gemini and local" do
      parseAutoSubProvider (Just "off") `shouldEqual` AutoSubOff
      parseAutoSubProvider (Just "ytdlp") `shouldEqual` AutoSubYtdlp
      parseAutoSubProvider (Just "gemini") `shouldEqual` AutoSubGemini
      parseAutoSubProvider (Just "local") `shouldEqual` AutoSubLocal

    it "normalises case and whitespace, and leaves unknown values off" do
      parseAutoSubProvider (Just " GEMINI ") `shouldEqual` AutoSubGemini
      parseAutoSubProvider (Just "OFF") `shouldEqual` AutoSubOff
      parseAutoSubProvider (Just "openrouter") `shouldEqual` AutoSubOff
      parseAutoSubProvider (Just "") `shouldEqual` AutoSubOff

    it "shows provider values in their env spelling" do
      show AutoSubOff `shouldEqual` "off"
      show AutoSubYtdlp `shouldEqual` "ytdlp"
      show AutoSubGemini `shouldEqual` "gemini"
      show AutoSubLocal `shouldEqual` "local"

  describe "auto subtitle cap (MINSI_AUTOSUB_MAX_SECONDS)" do
    -- obligation: config-default.autosub_max_seconds
    it "config-default.autosub_max_seconds is 25" do
      defaultAutoSubMaxSeconds `shouldEqual` 25
      parseAutoSubMaxSeconds Nothing `shouldEqual` 25

    it "uses a positive integer override" do
      parseAutoSubMaxSeconds (Just "10") `shouldEqual` 10
      parseAutoSubMaxSeconds (Just "60") `shouldEqual` 60

    it "falls back to 25 when unset, malformed or non-positive" do
      parseAutoSubMaxSeconds (Just "abc") `shouldEqual` 25
      parseAutoSubMaxSeconds (Just "0") `shouldEqual` 25
      parseAutoSubMaxSeconds (Just "-5") `shouldEqual` 25

  describe "gemini API key (MINSI_GEMINI_API_KEY)" do
    it "reads a non-blank key and trims it" do
      parseGeminiApiKey (Just "  secret  ") `shouldEqual` Just "secret"

    it "has no key when unset or blank" do
      parseGeminiApiKey Nothing `shouldEqual` Nothing
      parseGeminiApiKey (Just "   ") `shouldEqual` Nothing
