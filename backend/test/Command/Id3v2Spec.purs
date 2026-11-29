module Test.Command.Id3v2Spec where

import Prelude

import Command.Id3v2 (id3Tags, readId3Tags, writeId3TagsToBuffer)
import Config (currentVersion)
import Effect.Class (liftEffect)
import Node.Buffer as Buffer
import Node.Encoding (Encoding(..))
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = do
  describe "id3Tags" do
    it "maps artist, title and the Minsi encoder to node-id3 fields" do
      id3Tags "Pino Scotto" "Sforzi Fabbrica Oasis" `shouldEqual`
        { title: "Sforzi Fabbrica Oasis"
        , artist: "Pino Scotto"
        , encodingTechnology: "Minsi-" <> currentVersion
        }

  describe "node-id3 tag writing" do
    it "writes artist/title and the TSSE frame into an in-memory buffer" do
      buffer <- liftEffect $ Buffer.fromString "fake mp3 bytes" UTF8
      let
        tagged = writeId3TagsToBuffer (id3Tags "Pino Scotto" "Sforzi Fabbrica Oasis") buffer
        tags = readId3Tags tagged
      tags.title `shouldEqual` "Sforzi Fabbrica Oasis"
      tags.artist `shouldEqual` "Pino Scotto"
      tags.raw."TSSE" `shouldEqual` ("Minsi-" <> currentVersion)
