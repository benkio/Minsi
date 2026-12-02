module Test.Model.ResultTrimSpec where

import Prelude

import Model.ResultTrim (trimEndFromResult, trimStartFromResult)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

rendered :: Number -> { cutStartMs :: Number, cutEndMs :: Number, playbackSpeed :: Number }
rendered speed = { cutStartMs: 10000.0, cutEndMs: 20000.0, playbackSpeed: speed }

spec :: Spec Unit
spec = do
  describe "trimStartFromResult" do
    it "adds the position to the rendered cut start at speed 1" $
      trimStartFromResult (rendered 1.0) 2500.0 `shouldEqual` 12500.0
    it "scales the position by the playback speed" $
      trimStartFromResult (rendered 2.0) 2500.0 `shouldEqual` 15000.0
    it "rounds to whole milliseconds" do
      trimStartFromResult (rendered 1.5) 1001.0 `shouldEqual` 11502.0
      trimStartFromResult (rendered 0.5) 1001.0 `shouldEqual` 10501.0
    it "is repeatable at the same frame" $
      trimStartFromResult (rendered 1.7) 3333.3 `shouldEqual` trimStartFromResult (rendered 1.7) 3333.3
    it "maps the result start to the rendered cut start" $
      trimStartFromResult (rendered 3.0) 0.0 `shouldEqual` 10000.0

  describe "trimEndFromResult" do
    it "subtracts the remaining time from the rendered cut end at speed 1" $
      trimEndFromResult (rendered 1.0) 10000.0 7500.0 `shouldEqual` 17500.0
    it "scales the remaining time by the playback speed" $
      trimEndFromResult (rendered 2.0) 5000.0 3750.0 `shouldEqual` 17500.0
    it "rounds to whole milliseconds" $
      trimEndFromResult (rendered 1.5) 10000.0 7999.0 `shouldEqual` 16999.0
    it "maps the result end to the rendered cut end" $
      trimEndFromResult (rendered 2.5) 8000.0 8000.0 `shouldEqual` 20000.0
    it "is repeatable at the same frame" $
      trimEndFromResult (rendered 1.7) 9000.0 4444.4 `shouldEqual` trimEndFromResult (rendered 1.7) 9000.0 4444.4
