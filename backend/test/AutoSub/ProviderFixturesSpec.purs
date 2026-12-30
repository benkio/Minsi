-- | Provider replies recorded as fixtures (#191): each provider's wire format
-- | goes through its parser and the shared grouping, with no network. The
-- | words come from a recorded evaluation clip (see
-- | test/fixtures/autosub/generate.py for how the fixtures are derived).
module Test.AutoSub.ProviderFixturesSpec where

import Prelude

import AutoSub.Parsers (parseGemini, parseJson3, parseWhisperCpp)
import AutoSub.RowGrouping (groupRows)
import AutoSub.Types (DraftRow)
import Data.Array as Array
import Data.Either (Either(..))
import Data.Maybe (Maybe(..))
import Data.Time.Duration (Milliseconds(..))
import Effect.Aff (Aff)
import Effect.Class (liftEffect)
import Model.State.State (DurationRange(..), Subtitle(..))
import Node.Encoding (Encoding(..))
import Node.FS.Sync (readTextFile)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (fail, shouldEqual)

fixture :: String -> Aff String
fixture name = liftEffect (readTextFile UTF8 ("test/fixtures/autosub/" <> name))

-- | Text and times of each row.
shape :: Array DraftRow -> Array { text :: String, start :: Number, end :: Number }
shape = map \r -> case r.subtitle of
  Subtitle { value, videoPosition: DurationRange { start: Milliseconds start, end: Milliseconds end } } -> { text: value, start, end }

-- | "con Hitler si può fare amicizia, tanto siamo anticomunisti tutti. Chi è
-- | più anticomunista di Hitler? Noi": rows close on punctuation, at 6 words
-- | or before a word that would pass the 30-character subtitle limit, end
-- | where the next row starts, and the last gets the 100 ms pad.
expectedRows :: Array { text :: String, start :: Number, end :: Number }
expectedRows =
  [ { text: "con Hitler si può fare", start: 120.0, end: 920.0 }
  , { text: "amicizia,", start: 920.0, end: 1600.0 }
  , { text: "tanto siamo anticomunisti", start: 1600.0, end: 2840.0 }
  , { text: "tutti.", start: 2840.0, end: 3480.0 }
  , { text: "Chi è più anticomunista di", start: 3480.0, end: 4560.0 }
  , { text: "Hitler?", start: 4560.0, end: 4920.0 }
  , { text: "Noi", start: 4920.0, end: 5140.0 }
  ]

spec :: Spec Unit
spec = describe "provider fixtures (no network)" do
  it "gemini: word_info annotations group into the expected rows, with no confidence" do
    raw <- fixture "gemini-response.json"
    case parseGemini raw of
      Left e -> fail e
      Right words -> do
        words `shouldEqualLength` 17
        let rows = groupRows words
        shape rows `shouldEqual` expectedRows
        map _.confidence rows `shouldEqual` [ Nothing, Nothing, Nothing, Nothing, Nothing, Nothing, Nothing ]

  it "ytdlp: automatic captions of a clip 12 s into the video give the same rows, dropping events outside the clip" do
    raw <- fixture "ytdlp-captions.json3"
    case parseJson3 12000 6000 raw of
      Left e -> fail e
      Right words -> do
        words `shouldEqualLength` 17
        shape (groupRows words) `shouldEqual` expectedRows
        map _.confidence (groupRows words) `shouldEqual` [ Nothing, Nothing, Nothing, Nothing, Nothing, Nothing, Nothing ]

  it "local: whisper.cpp words give the same rows, each with its lowest word probability" do
    raw <- fixture "whispercpp-words.json"
    case parseWhisperCpp raw of
      Left e -> fail e
      Right words -> do
        words `shouldEqualLength` 17
        let rows = groupRows words
        shape rows `shouldEqual` expectedRows
        -- row 1 holds "Hitler" (0.35), row 5 "anticomunista" (0.42)
        map _.confidence rows `shouldEqual` [ Just 0.35, Just 0.9, Just 0.9, Just 0.9, Just 0.42, Just 0.9, Just 0.9 ]
  where
  shouldEqualLength xs n = (Array.length xs) `shouldEqual` n
