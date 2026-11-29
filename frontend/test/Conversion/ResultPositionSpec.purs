module Test.Conversion.ResultPositionSpec where

import Prelude

import Conversion.ResultPosition (isCopyPositionShortcutKey, resultPositionMillisText)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = do
  describe "resultPositionMillisText" do
    it "formats the result position in milliseconds" do
      resultPositionMillisText 1.234567 `shouldEqual` "1234"
      resultPositionMillisText 10.2 `shouldEqual` "10200"

    it "does not copy a negative position" do
      resultPositionMillisText (-1.0) `shouldEqual` "0"

  describe "isCopyPositionShortcutKey" do
    it "matches c and C" do
      isCopyPositionShortcutKey "c" `shouldEqual` true
      isCopyPositionShortcutKey "C" `shouldEqual` true

    it "does not match unrelated keys" do
      isCopyPositionShortcutKey "v" `shouldEqual` false
      isCopyPositionShortcutKey "" `shouldEqual` false
