-- | Spec obligations for the shared row grouping (#188): AutoSubProvider
-- | SharedRowGrouping.
module Test.AutoSub.RowGroupingSpec where

import Prelude

import AutoSub.RowGrouping (groupRows)
import AutoSub.Types (TimedWord)
import Data.Array as Array
import Data.Maybe (Maybe(..))
import Data.Time.Duration (Milliseconds(..))
import Model.State.State (Color(..), DurationRange(..), Font(..), Position(..), Subtitle(..))
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

word :: String -> Int -> Int -> Maybe Number -> TimedWord
word text startMs endMs confidence = { text, startMs, endMs, confidence }

-- | Words of 200 ms spaced 220 ms apart (a 20 ms gap, below the pause split).
steady :: Array String -> Array TimedWord
steady = Array.mapWithIndex \i t -> word t (i * 220) (i * 220 + 200) Nothing

rowTexts :: Array TimedWord -> Array String
rowTexts = map (\r -> case r.subtitle of Subtitle s -> s.value) <<< groupRows

positions :: Array TimedWord -> Array { start :: Number, end :: Number }
positions = map (\r -> case r.subtitle of Subtitle { videoPosition: DurationRange { start: Milliseconds s, end: Milliseconds e } } -> { start: s, end: e }) <<< groupRows

spec :: Spec Unit
spec = describe "automatic subtitle row grouping" do
  it "groups up to 6 words per row" do
    rowTexts (steady [ "a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l" ])
      `shouldEqual` [ "a b c d e f", "g h i j k l" ]

  it "never leaves a one-word trailing row" do
    rowTexts (steady [ "a", "b", "c", "d", "e", "f", "g" ])
      `shouldEqual` [ "a b c d e", "f g" ]
    rowTexts (steady [ "a", "b", "c", "d" ]) `shouldEqual` [ "a b c d" ]

  it "splits on punctuation once the row has 2 words" do
    rowTexts (steady [ "ciao", "a", "tutti.", "oggi", "si", "parte" ])
      `shouldEqual` [ "ciao a tutti.", "oggi si parte" ]
    rowTexts (steady [ "No.", "davvero", "no", "grazie" ])
      `shouldEqual` [ "No. davvero no grazie" ]

  it "splits on a pause over 300 ms but not on exactly 300 ms" do
    let
      ws t = [ word "a" 0 200 Nothing, word "b" 200 400 Nothing, word "c" t (t + 200) Nothing, word "d" (t + 200) (t + 400) Nothing ]
    rowTexts (ws 701) `shouldEqual` [ "a b", "c d" ]
    rowTexts (ws 700) `shouldEqual` [ "a b c d" ]

  it "pads the row end, without overlapping the next row" do
    positions [ word "a" 0 200 Nothing, word "b" 250 450 Nothing, word "c" 1000 1200 Nothing, word "d" 1250 1450 Nothing ]
      `shouldEqual` [ { start: 0.0, end: 550.0 }, { start: 1000.0, end: 1550.0 } ]
    positions [ word "a" 0 200 Nothing, word "b" 250 450 Nothing, word "c" 500 700 Nothing, word "d" 750 950 Nothing, word "e" 1000 1200 Nothing, word "f" 1250 1450 Nothing, word "g" 1500 1700 Nothing, word "h" 1750 1950 Nothing ]
      `shouldEqual` [ { start: 0.0, end: 1500.0 }, { start: 1500.0, end: 2050.0 } ]

  it "uses the default subtitle style" do
    let rows = groupRows (steady [ "a", "b" ])
    map _.subtitle rows `shouldEqual`
      [ Subtitle
          { videoPosition: DurationRange { start: Milliseconds 0.0, end: Milliseconds 520.0 }
          , value: "a b"
          , font: Impact
          , fontSize: 36
          , color: White
          , screenPosition: Bottom
          }
      ]

  it "inherits the lowest word confidence" do
    map _.confidence (groupRows [ word "a" 0 200 (Just 0.9), word "b" 220 420 (Just 0.4), word "c" 440 640 (Just 0.7) ])
      `shouldEqual` [ Just 0.4 ]

  it "carries no confidence when no word has one" do
    map _.confidence (groupRows (steady [ "a", "b", "c" ])) `shouldEqual` [ Nothing ]

  it "gives no rows for no words" do
    Array.length (groupRows []) `shouldEqual` 0
