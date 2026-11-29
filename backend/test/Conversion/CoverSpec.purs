module Test.Conversion.CoverSpec where

import Prelude

import Conversion.Cover (coverFilenameForArtist, coverPathForArtist)
import Data.Maybe (Maybe(..), isNothing)
import Effect.Class (liftEffect)
import Node.Path (basename)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (fail, shouldEqual)

spec :: Spec Unit
spec = do
  describe "coverFilenameForArtist" do
    it "maps a known artist to the cover named after its prefix" $
      coverFilenameForArtist "Pino Scotto" `shouldEqual` Just "pino.png"

    it "maps every known artist prefix" $
      map coverFilenameForArtist
        [ "Alessandro Barbero"
        , "Alessandro Orlando"
        , "Germano Mosconi"
        , "Omar Palermo"
        , "Pino Scotto"
        , "Richard Philip Henry John Benson"
        , "Vittorio Sgarbi"
        , "Xah Lee"
        ] `shouldEqual`
        [ Just "abar.png"
        , Just "orl.png"
        , Just "mos.png"
        , Just "ytai.png"
        , Just "pino.png"
        , Just "rphjb.png"
        , Just "sgar.png"
        , Just "xah.png"
        ]

    it "trims whitespace before lookup" $
      coverFilenameForArtist "  Xah Lee  " `shouldEqual` Just "xah.png"

    it "returns Nothing for an unknown artist" $
      isNothing (coverFilenameForArtist "Unknown Artist") `shouldEqual` true

  describe "coverPathForArtist" do
    it "resolves an existing cover at runtime" do
      maybePath <- liftEffect $ coverPathForArtist "Pino Scotto"
      case maybePath of
        Nothing -> fail "expected public/covers/pino.png to exist"
        Just path -> basename path `shouldEqual` "pino.png"

    it "returns Nothing for an unknown artist" do
      maybePath <- liftEffect $ coverPathForArtist "Unknown Artist"
      isNothing maybePath `shouldEqual` true
