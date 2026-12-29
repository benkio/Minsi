module Test.Endpoints.ConfigSpec where

import Prelude

import Config (defaultAutoSubClientConfig)
import Data.Either (Either(..))
import Endpoints.Config (parseConfigResponse)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = do
  describe "GET /config response" do
    it "defaults to no auto-subtitle control" $
      defaultAutoSubClientConfig `shouldEqual` { autosubProvider: "off", autosubEnabled: false, autosubMaxSeconds: 25 }

    it "reads the off state and the cap" $
      parseConfigResponse "{\"autosubProvider\":\"off\",\"autosubEnabled\":false,\"autosubMaxSeconds\":25}"
        `shouldEqual` Right { autosubProvider: "off", autosubEnabled: false, autosubMaxSeconds: 25 }

    it "reads an enabled provider state" $
      parseConfigResponse "{\"autosubProvider\":\"gemini\",\"autosubEnabled\":true,\"autosubMaxSeconds\":40}"
        `shouldEqual` Right { autosubProvider: "gemini", autosubEnabled: true, autosubMaxSeconds: 40 }

    it "rejects a malformed body" do
      case parseConfigResponse "not json" of
        Left _ -> true `shouldEqual` true
        Right _ -> false `shouldEqual` true
