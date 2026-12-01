module Test.State.SubtitlesToStringSpec where

import Data.Maybe (Maybe(..))
import Data.String (joinWith)
import Data.Time.Duration (Milliseconds(..))
import Model.State.State
  ( DurationRange(..)
  , Subtitle(..)
  , Font(..)
  , Color(..)
  , Position(..)
  , subtitlesToString
  )
import Prelude
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

mkSubtitle :: Number -> String -> Font -> Color -> Position -> Subtitle
mkSubtitle start value font color screenPosition =
  Subtitle
    { videoPosition: DurationRange { start: Milliseconds start, end: Milliseconds (start + 10.0) }
    , value
    , font
    , fontSize: 24
    , color
    , screenPosition
    }

spec :: Spec Unit
spec = do
  describe "subtitlesToString" do
    it "joins adjacent subtitles with the same font, color, and screen position on one line" $ do
      let
        subtitles =
          [ mkSubtitle 10.0 "Hello" Impact White Top
          , mkSubtitle 20.0 "world" Impact White Top
          ]
      subtitlesToString subtitles Nothing `shouldEqual` "Hello world"

    it "starts a new line when font, color, or screen position changes" $ do
      let
        subtitles =
          [ mkSubtitle 10.0 "First" Impact White Top
          , mkSubtitle 20.0 "line" Impact White Top
          , mkSubtitle 30.0 "Other" Impact Black Top
          , mkSubtitle 40.0 "Bottom" Impact Black Bottom
          , mkSubtitle 50.0 "Bold" ArialBlack Black Bottom
          ]
      subtitlesToString subtitles Nothing `shouldEqual` "First line\nOther\nBottom\nBold"

    it "sorts by video position before grouping" $ do
      let
        subtitles =
          [ mkSubtitle 30.0 "Third" Impact White Top
          , mkSubtitle 10.0 "First" Impact White Top
          , mkSubtitle 20.0 "Second" Impact White Top
          ]
      subtitlesToString subtitles Nothing `shouldEqual` "First second third"

    it "does not merge matching styles separated by a different group" $ do
      let
        subtitles =
          [ mkSubtitle 10.0 "One" Impact White Top
          , mkSubtitle 20.0 "Two" Impact Black Top
          , mkSubtitle 30.0 "Three" Impact White Top
          ]
      subtitlesToString subtitles Nothing `shouldEqual` "One\nTwo\nThree"

    it "lowercases and trims subtitle values" $ do
      let
        subtitles =
          [ mkSubtitle 10.0 "  HELLO  " Impact White Top
          , mkSubtitle 20.0 "  WORLD  " Impact White Top
          ]
      subtitlesToString subtitles Nothing `shouldEqual` "Hello world"

    it "uses a custom transformer on each style-group" $ do
      let
        subtitles =
          [ mkSubtitle 10.0 "One" Impact White Top
          , mkSubtitle 20.0 "Two" Impact White Top
          , mkSubtitle 30.0 "Three" Impact Black Top
          ]
        transformer group = joinWith "|" (map (\(Subtitle { value }) -> value) group)
      subtitlesToString subtitles (Just transformer) `shouldEqual` "One|two\nThree"

    it "applies capitalization after transformer output" $ do
      let
        subtitles =
          [ mkSubtitle 10.0 "hello" Impact White Top
          , mkSubtitle 20.0 "world" Impact White Top
          ]
        transformer _ = "custom output"
      subtitlesToString subtitles (Just transformer) `shouldEqual` "Custom output"

    it "normalizes subtitle values before custom transformer usage" $ do
      let
        subtitles =
          [ mkSubtitle 10.0 "  HELLO  " Impact White Top
          , mkSubtitle 20.0 "  WORLD  " Impact White Top
          ]
        transformer group = joinWith " " (map (\(Subtitle { value }) -> value) group)
      subtitlesToString subtitles (Just transformer) `shouldEqual` "Hello world"

    it "capitalises the first letter after an emphasis marker added by a transformer" $ do
      let
        emphasis group = "_" <> joinWith " " (map (\(Subtitle { value }) -> value) group) <> "_"
        subtitles =
          [ mkSubtitle 10.0 "CIAO" ArialBlack Yellow Top
          , mkSubtitle 20.0 "A TUTTI" ArialBlack Yellow Top
          ]
      subtitlesToString subtitles (Just emphasis) `shouldEqual` "_Ciao a tutti_"

    it "capitalises after each emphasis marker, one per line" $ do
      let
        marker (Subtitle { color }) = case color of
          Yellow -> "_"
          LightOrange -> "*"
          LightGreen -> "`"
          _ -> ""
        wrap group = case group of
          [ s ] -> marker s <> (\(Subtitle { value }) -> value) s <> marker s
          _ -> ""
        subtitles =
          [ mkSubtitle 10.0 "uno" ArialBlack Yellow Top
          , mkSubtitle 20.0 "due" ArialBlack LightOrange Top
          , mkSubtitle 30.0 "tre" ArialBlack LightGreen Top
          , mkSubtitle 40.0 "quattro" Impact White Top
          ]
      subtitlesToString subtitles (Just wrap) `shouldEqual` "_Uno_\n*Due*\n`Tre`\nQuattro"
