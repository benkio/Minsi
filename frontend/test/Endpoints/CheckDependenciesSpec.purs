module Test.Endpoints.CheckDependenciesSpec where

import Prelude

import Data.Either (Either(..), isLeft)
import Endpoints.CheckDependencies (parseMissingDependencies)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = do
  describe "parseMissingDependencies" do
    it "reads the list of missing tools from the 500 body" do
      parseMissingDependencies "{\"missedDependencies\":[\"ffmpeg\",\"yt-dlp\"]}"
        `shouldEqual` Right { missedDependencies: [ "ffmpeg", "yt-dlp" ] }
    it "rejects a body that is not the dependency report" do
      isLeft (parseMissingDependencies "Internal Server Error") `shouldEqual` true
