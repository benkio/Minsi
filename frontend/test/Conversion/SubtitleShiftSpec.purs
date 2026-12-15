module Test.Conversion.SubtitleShiftSpec where

import Prelude

import Conversion.SubtitleShift (shiftRange)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = describe "Conversion.SubtitleShift.shiftRange" do
  let r s e = { start: s, end: e }
  it "moves both edges when there is room" do
    -- obligation: rule-success.ShiftSubtitles
    shiftRange 10000.0 500.0 (r 1000.0 2000.0) `shouldEqual` r 1500.0 2500.0
    shiftRange 10000.0 (-500.0) (r 1000.0 2000.0) `shouldEqual` r 500.0 1500.0
  it "shrinks towards 0 when the start hits the wall" do
    shiftRange 10000.0 (-500.0) (r 200.0 2000.0) `shouldEqual` r 0.0 1500.0
  it "stops at the minimal span 0..101 and then stays put" do
    shiftRange 10000.0 (-5000.0) (r 200.0 2000.0) `shouldEqual` r 0.0 101.0
    shiftRange 10000.0 (-500.0) (r 0.0 101.0) `shouldEqual` r 0.0 101.0
  it "shrinks towards max when the end hits the wall" do
    shiftRange 10000.0 500.0 (r 1000.0 9800.0) `shouldEqual` r 1500.0 10000.0
  it "stops at the minimal span max-101..max and then stays put" do
    shiftRange 10000.0 5000.0 (r 9000.0 9800.0) `shouldEqual` r 9899.0 10000.0
    shiftRange 10000.0 500.0 (r 9899.0 10000.0) `shouldEqual` r 9899.0 10000.0
  it "shifting back from a shrunk row moves it again" do
    shiftRange 10000.0 500.0 (r 0.0 101.0) `shouldEqual` r 500.0 601.0
  it "leaves a row alone for a zero shift" do
    shiftRange 10000.0 0.0 (r 1000.0 2000.0) `shouldEqual` r 1000.0 2000.0
