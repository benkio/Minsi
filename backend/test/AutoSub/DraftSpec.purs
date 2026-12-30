-- | Spec obligations for the draft endpoint logic (#189): AutoSubDraftOff,
-- | AutoSubDraftTooLong, AutoSubDraftFailed.
module Test.AutoSub.DraftSpec where

import Prelude

import AutoSub.Draft (DraftError(..), checkClipLength, clipInputFor, generateDraft, scratchClipName)
import AutoSub.Types (ProviderError(..))
import Config (AutoSubProvider(..))
import Controller.AutoSubController (statusOf)
import Data.Either (Either(..), isLeft)
import Data.Maybe (Maybe(..))
import Data.String (Pattern(..))
import Data.String as String
import Data.Time.Duration (Milliseconds(..))
import Model.State.State (DurationRange(..))
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual, shouldSatisfy)
import Test.Support.Fixtures (localFileRequest, validRequest, withRequest)

contains :: String -> String -> Boolean
contains needle = String.contains (Pattern needle)

range :: Number -> Number -> DurationRange
range start end = DurationRange { start: Milliseconds start, end: Milliseconds end }

env :: AutoSubProvider -> { provider :: AutoSubProvider, geminiApiKey :: Maybe String, maxSeconds :: Int, language :: String }
env provider = { provider, geminiApiKey: Nothing, maxSeconds: 25, language: "it" }

spec :: Spec Unit
spec = describe "automatic subtitle draft" do
  describe "clip length cap" do
    -- obligation: rule-failure.AutoSubDraftTooLong
    it "accepts a clip of exactly the cap and refuses one longer, naming the cap and the length" do
      checkClipLength 25 (range 1000.0 26000.0) `shouldEqual` Right unit
      checkClipLength 25 (range 1000.0 26001.0) `shouldEqual` Left (ClipTooLong { capSeconds: 25, lengthMs: 25001 })
    it "names the cap and the length in the message" do
      show (ClipTooLong { capSeconds: 25, lengthMs: 30000 }) `shouldSatisfy` \m -> m /= "" && contains "25 s" m && contains "30000 ms" m

  describe "provider input" do
    it "gives the source URL, the cut in whole ms and the audio path" do
      let input = clipInputFor "it" (Just "/tmp/a.mp3") (withRequest "x_Clip" _ { cutVideo = range 1000.9 4000.5 })
      input.startMs `shouldEqual` 1000
      input.endMs `shouldEqual` 4000
      input.audioPath `shouldEqual` Just "/tmp/a.mp3"
      input.sourceUrl `shouldEqual` Just "https://www.youtube.com/watch?v=dQw4w9WgXcQ"
    it "has no source URL for an uploaded file" do
      (clipInputFor "it" Nothing (localFileRequest "x_Clip")).sourceUrl `shouldEqual` Nothing

  describe "generateDraft" do
    -- obligation: rule-failure.AutoSubDraftOff (the route answers before this)
    it "is unavailable when the provider is off" do
      r <- generateDraft (env AutoSubOff) (validRequest "x_Clip")
      r `shouldEqual` Left (ProviderRejected (ProviderUnavailable "automatic subtitle drafts are off"))
    it "refuses a too-long clip before touching any provider" do
      r <- generateDraft (env AutoSubGemini) (withRequest "x_Clip" _ { cutVideo = range 0.0 40000.0 })
      r `shouldEqual` Left (ClipTooLong { capSeconds: 25, lengthMs: 40000 })
    -- obligation: rule-failure.AutoSubDraftFailed
    it "reports gemini without a key as unavailable, before preparing any audio" do
      r <- generateDraft (env AutoSubGemini) (validRequest "x_Clip")
      r `shouldEqual` Left (ProviderRejected (ProviderUnavailable "MINSI_GEMINI_API_KEY is not set"))
    it "reports ytdlp for an uploaded file as unavailable" do
      r <- generateDraft (env AutoSubYtdlp) (localFileRequest "x_Clip")
      r `shouldEqual` Left (ProviderRejected (ProviderUnavailable "no known source URL for this clip"))
      r `shouldSatisfy` isLeft

  describe "scratch file names" do
    it "keep the whole timestamp (it does not fit an Int) and differ by counter" do
      scratchClipName 1767099000123.0 1 `shouldEqual` "autosub_1767099000123_1"
      (scratchClipName 1767099000123.0 1 == scratchClipName 1767099000123.0 2) `shouldEqual` false

  describe "HTTP status" do
    it "maps refusals to 400, unavailable providers to 422 and failures to 502" do
      statusOf (ClipTooLong { capSeconds: 25, lengthMs: 30000 }) `shouldEqual` 400
      statusOf (ProviderRejected (ProviderUnavailable "x")) `shouldEqual` 422
      statusOf (ProviderRejected (ProviderFailed "x")) `shouldEqual` 502
