module Test.Command.Id3v2Spec where

import Prelude

import Command.Id3v2 (id3Tags, id3TagsWithCover, readId3Tags, writeId3TagsToBuffer)
import Config (currentVersion)
import Conversion.Cover (coverPathForArtist)
import Data.Maybe (Maybe(..), isNothing)
import Data.Nullable (toMaybe)
import Effect.Class (liftEffect)
import Node.Buffer as Buffer
import Node.Encoding (Encoding(..))
import Node.FS.Sync (readFile)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (fail, shouldEqual)

spec :: Spec Unit
spec = do
  describe "id3Tags" do
    it "maps artist, title and the Minsi encoder to node-id3 fields" do
      let tags = id3Tags "Pino Scotto" "Sforzi Fabbrica Oasis"
      tags.title `shouldEqual` "Sforzi Fabbrica Oasis"
      tags.artist `shouldEqual` "Pino Scotto"
      tags.encodingTechnology `shouldEqual` ("Minsi-" <> currentVersion)
      isNothing (toMaybe tags.image) `shouldEqual` true

    it "builds a node-id3 APIC front-cover picture for a PNG" do
      imageBuffer <- liftEffect $ Buffer.fromString "fake png bytes" UTF8
      let image = toMaybe (id3TagsWithCover "Pino Scotto" "Sforzi Fabbrica Oasis" imageBuffer).image
      case image of
        Nothing -> fail "expected a cover image"
        Just picture -> do
          picture.mime `shouldEqual` "image/png"
          picture.type `shouldEqual` { id: 3, name: "front cover" }
          picture.description `shouldEqual` "Cover"
          rendered <- liftEffect $ Buffer.toString UTF8 picture.imageBuffer
          rendered `shouldEqual` "fake png bytes"

  describe "node-id3 tag writing" do
    it "writes artist/title, TSSE and an APIC cover into an in-memory buffer" do
      mp3Bytes <- liftEffect $ Buffer.fromString "fake mp3 bytes" UTF8
      imageBuffer <- liftEffect $ Buffer.fromString "fake png bytes" UTF8
      let
        tags = id3TagsWithCover "Pino Scotto" "Sforzi Fabbrica Oasis" imageBuffer
        tagged = writeId3TagsToBuffer tags mp3Bytes
        written = readId3Tags tagged
      written.title `shouldEqual` "Sforzi Fabbrica Oasis"
      written.artist `shouldEqual` "Pino Scotto"
      written.raw."TSSE" `shouldEqual` ("Minsi-" <> currentVersion)
      case toMaybe written.image of
        Nothing -> fail "expected a written cover image"
        Just picture -> do
          picture.mime `shouldEqual` "image/png"
          picture.type `shouldEqual` { id: 3, name: "front cover" }
          rendered <- liftEffect $ Buffer.toString UTF8 picture.imageBuffer
          rendered `shouldEqual` "fake png bytes"

    it "writes no APIC frame when the tags have no cover" do
      mp3Bytes <- liftEffect $ Buffer.fromString "fake mp3 bytes" UTF8
      let written = readId3Tags $ writeId3TagsToBuffer (id3Tags "Unknown Artist" "Unknown Title") mp3Bytes
      written.title `shouldEqual` "Unknown Title"
      written.artist `shouldEqual` "Unknown Artist"
      isNothing (toMaybe written.image) `shouldEqual` true

    it "embeds the runtime cover file of a known artist" do
      maybeCoverPath <- liftEffect $ coverPathForArtist "Pino Scotto"
      case maybeCoverPath of
        Nothing -> fail "expected public/covers/pino.png to exist"
        Just coverPath -> do
          mp3Bytes <- liftEffect $ Buffer.fromString "fake mp3 bytes" UTF8
          imageBuffer <- liftEffect $ readFile coverPath
          let
            tagged = writeId3TagsToBuffer (id3TagsWithCover "Pino Scotto" "Sforzi Fabbrica Oasis" imageBuffer) mp3Bytes
            written = readId3Tags tagged
          case toMaybe written.image of
            Nothing -> fail "expected the runtime cover to be written"
            Just picture -> do
              picture.mime `shouldEqual` "image/png"
              picture.type `shouldEqual` { id: 3, name: "front cover" }
              pngHeader <- liftEffect $ Buffer.toString Hex $ Buffer.slice 0 8 picture.imageBuffer
              pngHeader `shouldEqual` "89504e470d0a1a0a"
