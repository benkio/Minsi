module Test.Contracts.ApiSpec where

import Contracts.Api (AutoSubDraftResponse, CheckDependenciesResponse, ConfigResponse, StatusResponse, TranscriptResponse, UpdateCheckResponse)
import Data.Either (Either(..))
import Data.Maybe (Maybe(..))
import Data.Time.Duration (Milliseconds(..))
import Model.State.State (Color(..), DurationRange(..), Font(..), Position(..), Subtitle(..))
import Prelude
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (fail, shouldEqual)
import Yoga.JSON (readJSON, writeJSON)

spec :: Spec Unit
spec = do
  describe "API contract JSON encoding" do
    it "encodes StatusResponse" do
      let json = writeJSON ({ status: "Succeed", description: "" } :: StatusResponse)
      json `shouldEqual` """{"status":"Succeed","description":""}"""

    it "encodes CheckDependenciesResponse" do
      let json = writeJSON ({ missedDependencies: [ "ffmpeg", "yt-dlp" ] } :: CheckDependenciesResponse)
      json `shouldEqual` """{"missedDependencies":["ffmpeg","yt-dlp"]}"""

    it "encodes ConfigResponse" do
      let json = writeJSON ({ autosubProvider: "off", autosubEnabled: false, autosubMaxSeconds: 25 } :: ConfigResponse)
      json `shouldEqual` """{"autosubProvider":"off","autosubMaxSeconds":25,"autosubEnabled":false}"""

    it "encodes TranscriptResponse" do
      let json = writeJSON ({ markdown: "hello" } :: TranscriptResponse)
      json `shouldEqual` """{"markdown":"hello"}"""

    it "encodes UpdateCheckResponse" do
      let
        json =
          writeJSON
            ( { updateAvailable: true
              , currentVersion: "1.0.0"
              , latestVersion: "1.1.0"
              } :: UpdateCheckResponse
            )
      json `shouldEqual` """{"updateAvailable":true,"latestVersion":"1.1.0","currentVersion":"1.0.0"}"""

    it "encodes AutoSubDraftResponse with the existing Subtitle shape and a confidence" do
      let json = writeJSON ({ rows: [ { subtitle: Subtitle { videoPosition: DurationRange { start: Milliseconds 0.0, end: Milliseconds 520.0 }, value: "a b", font: Impact, fontSize: 36, color: White, screenPosition: Bottom }, confidence: Just 0.4 } ] } :: AutoSubDraftResponse)
      json `shouldEqual` """{"rows":[{"subtitle":{"videoPosition":{"start":0,"end":520},"value":"a b","screenPosition":"Bottom","fontSize":36,"font":"Impact","color":"#ffffff"},"confidence":0.4}]}"""

    it "omits the confidence when the provider reports none" do
      let json = writeJSON ({ rows: [ { subtitle: Subtitle { videoPosition: DurationRange { start: Milliseconds 0.0, end: Milliseconds 520.0 }, value: "a b", font: Impact, fontSize: 36, color: White, screenPosition: Bottom }, confidence: Nothing } ] } :: AutoSubDraftResponse)
      json `shouldEqual` """{"rows":[{"subtitle":{"videoPosition":{"start":0,"end":520},"value":"a b","screenPosition":"Bottom","fontSize":36,"font":"Impact","color":"#ffffff"}}]}"""

  describe "API contract JSON decoding" do
    it "decodes CheckDependenciesResponse" do
      let
        json = """{ "missedDependencies": ["ffmpeg","yt-dlp"] }"""
        res = (readJSON json :: Either _ CheckDependenciesResponse)
      case res of
        Left err -> fail $ "Expected CheckDependenciesResponse to decode, but got error: " <> show err
        Right { missedDependencies } ->
          missedDependencies `shouldEqual` [ "ffmpeg", "yt-dlp" ]

    it "decodes TranscriptResponse" do
      let
        json = """{ "markdown": "# Hello" }"""
        res = (readJSON json :: Either _ TranscriptResponse)
      case res of
        Left err -> fail $ "Expected TranscriptResponse to decode, but got error: " <> show err
        Right { markdown } ->
          markdown `shouldEqual` "# Hello"

    it "decodes StatusResponse with Pending status" do
      let
        json = """{ "status": "Pending", "description": "some description" }"""
        res = (readJSON json :: Either _ StatusResponse)
      case res of
        Left err -> fail $ "Expected StatusResponse to decode, but got error: " <> show err
        Right { status, description } -> do
          status `shouldEqual` "Pending"
          description `shouldEqual` "some description"

    it "decodes StatusResponse with Succeed status" do
      let
        json = """{ "status": "Succeed", "description": "some description" }"""
        res = (readJSON json :: Either _ StatusResponse)
      case res of
        Left err -> fail $ "Expected StatusResponse to decode, but got error: " <> show err
        Right { status, description } -> do
          status `shouldEqual` "Succeed"
          description `shouldEqual` "some description"

    it "decodes StatusResponse with Failed status" do
      let
        json = """{ "status": "Failed", "description": "some description" }"""
        res = (readJSON json :: Either _ StatusResponse)
      case res of
        Left err -> fail $ "Expected StatusResponse to decode, but got error: " <> show err
        Right { status, description } -> do
          status `shouldEqual` "Failed"
          description `shouldEqual` "some description"

