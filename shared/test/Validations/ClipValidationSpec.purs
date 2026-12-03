module Test.Validations.ClipValidationSpec where

import Prelude

import Data.String.CodeUnits (fromCharArray)
import Data.Array (replicate)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)
import Validations.ClipValidation (isValidOutputName, isValidPlaybackSpeed, isValidRange)

nameOfLength :: Int -> String
nameOfLength n = "abc_A" <> fromCharArray (replicate (n - 5) 'a')

spec :: Spec Unit
spec = do
  describe "isValidOutputName" do
    it "accepts prefix_Name" do
      isValidOutputName "xah_Hello1" `shouldEqual` true
      isValidOutputName "a_Test" `shouldEqual` true
      isValidOutputName "abcde_123File" `shouldEqual` true
    it "accepts 50 characters and rejects 51" do
      isValidOutputName (nameOfLength 50) `shouldEqual` true
      isValidOutputName (nameOfLength 51) `shouldEqual` false
    it "rejects a bad prefix" do
      isValidOutputName "abcdef_Hello" `shouldEqual` false
      isValidOutputName "Abc_Hello" `shouldEqual` false
      isValidOutputName "ab1_Hello" `shouldEqual` false
      isValidOutputName "_Hello" `shouldEqual` false
      isValidOutputName "abcHello" `shouldEqual` false
    it "rejects a missing capital and separators" do
      isValidOutputName "abc_hello" `shouldEqual` false
      isValidOutputName "abc_" `shouldEqual` false
      isValidOutputName "" `shouldEqual` false
      isValidOutputName "abc_Hello World" `shouldEqual` false
      isValidOutputName "abc_Foo/bar" `shouldEqual` false
      isValidOutputName "abc_Foo\\bar" `shouldEqual` false
      isValidOutputName "../abc_Foo" `shouldEqual` false
      isValidOutputName "abc_Foo.mp4" `shouldEqual` false
    it "rejects names ending in Gif (collide with the GIF output of the shorter name)" do
      isValidOutputName "pino_Gif" `shouldEqual` false
      isValidOutputName "pino_ClipGif" `shouldEqual` false
      isValidOutputName "pino_1Gif" `shouldEqual` false
      isValidOutputName "pino_gif" `shouldEqual` false
      isValidOutputName "pino_Clipgif" `shouldEqual` true
    it "accepts names merely containing or resembling Gif" do
      isValidOutputName "pino_Giffy" `shouldEqual` true
      isValidOutputName "pino_GifClip" `shouldEqual` true
      isValidOutputName "pino_Clip" `shouldEqual` true
      isValidOutputName "pino_ClipGIF" `shouldEqual` true
      isValidOutputName "pino_ClipGi" `shouldEqual` true
    it "keeps the length rule independent of the Gif rule" do
      isValidOutputName (nameOfLength 47 <> "Gif") `shouldEqual` false
      isValidOutputName (nameOfLength 47 <> "Gib") `shouldEqual` true
      isValidOutputName (nameOfLength 48 <> "Gib") `shouldEqual` false
  describe "isValidPlaybackSpeed" do
    it "rejects below 0.25" do
      isValidPlaybackSpeed 0.1 `shouldEqual` false
      isValidPlaybackSpeed 0.0 `shouldEqual` false
      isValidPlaybackSpeed (-1.0) `shouldEqual` false
    it "accepts the boundaries and between" do
      isValidPlaybackSpeed 0.25 `shouldEqual` true
      isValidPlaybackSpeed 1.0 `shouldEqual` true
      isValidPlaybackSpeed 4.0 `shouldEqual` true
    it "rejects above 4.0" do
      isValidPlaybackSpeed 4.1 `shouldEqual` false
  describe "isValidRange" do
    it "rejects a gap of at most 100 ms" do
      isValidRange 0.0 100.0 `shouldEqual` false
      isValidRange 0.0 0.0 `shouldEqual` false
      isValidRange 50.0 10.0 `shouldEqual` false
    it "accepts a gap above 100 ms" do
      isValidRange 0.0 101.0 `shouldEqual` true
      isValidRange 1000.0 5000.0 `shouldEqual` true
