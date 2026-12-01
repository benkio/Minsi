module Test.Controller.OutputControllerSpec where

import Prelude

import Controller.OutputController (OutputKind(..), isMissingFileError, outputFileName, parseOutputKind)
import Controller.TranscriptController (isValidTranscriptFilename)
import Data.Maybe (Maybe(..))
import Effect.Exception (error)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = do
  describe "parseOutputKind" do
    it "maps the known kinds" do
      parseOutputKind "video" `shouldEqual` Just Video
      parseOutputKind "gif" `shouldEqual` Just Gif
      parseOutputKind "audio" `shouldEqual` Just Audio
      parseOutputKind "transcript" `shouldEqual` Just Transcript

    it "rejects unknown kinds" do
      parseOutputKind "srt" `shouldEqual` Nothing
      parseOutputKind "Video" `shouldEqual` Nothing
      parseOutputKind "" `shouldEqual` Nothing

  describe "outputFileName" do
    it "maps each kind to its published file name" do
      outputFileName Video "abc_Foo" `shouldEqual` "abc_Foo.mp4"
      outputFileName Gif "abc_Foo" `shouldEqual` "abc_FooGif.mp4"
      outputFileName Audio "abc_Foo" `shouldEqual` "abc_Foo.mp3"
      outputFileName Transcript "abc_Foo" `shouldEqual` "abc_Foo.md"

  describe "output name validation" do
    it "rejects separators and traversal" do
      isValidTranscriptFilename "../abc_Foo" `shouldEqual` false
      isValidTranscriptFilename "abc_Foo/bar" `shouldEqual` false
      isValidTranscriptFilename "abc_Foo\\bar" `shouldEqual` false
      isValidTranscriptFilename "abc_Foo.mp4" `shouldEqual` false

  describe "isMissingFileError" do
    it "recognises a vanished file" do
      isMissingFileError (error "ENOENT: no such file or directory, stat '/x/abc_Foo.mp4'") `shouldEqual` true

    it "does not treat other failures as missing" do
      isMissingFileError (error "EACCES: permission denied") `shouldEqual` false
