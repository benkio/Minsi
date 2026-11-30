module Test.Components.LoadingModalSpec where

import Prelude

import Components.LoadingModal (formatPendingStatus, loadingModalExtraContentValues, parseLoadingModalExtraContentLabel)
import Data.Array (all)
import Data.Maybe (Maybe(..), isJust)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = do
  describe "parseLoadingModalExtraContentLabel" do
    it "parses every loading modal extra content label" do
      all (isJust <<< parseLoadingModalExtraContentLabel <<< _.label) loadingModalExtraContentValues
        `shouldEqual` true

  describe "formatPendingStatus" do
    it "shows the percentage next to the description" do
      formatPendingStatus "Video Download / Extraction" (Just 42.7)
        `shouldEqual` "Video Download / Extraction — 42%"

    it "leaves the description untouched without progress" do
      formatPendingStatus "Audio Normalization" Nothing `shouldEqual` "Audio Normalization"

    it "clamps out-of-range percentages" do
      formatPendingStatus "Video Download / Extraction" (Just 140.0)
        `shouldEqual` "Video Download / Extraction — 100%"
