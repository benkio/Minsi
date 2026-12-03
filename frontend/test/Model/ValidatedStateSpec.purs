module Test.Model.ValidatedStateSpec where

import Prelude

import Data.Either (Either(..), isRight)
import Data.Maybe (fromJust)
import Data.Time.Duration (Milliseconds(..))
import Data.URL (fromString)
import Model.State.State (Color(..), DurationRange(..), Font(..), Position(..), Source(..), State(..), Subtitle(..), WURL(..))
import Model.State.ValidatedState (validateFormState)
import Partial.Unsafe (unsafePartial)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = do
  describe "validateFormState" do
    it "accepts a valid form" $
      isRight (validateFormState "downloadAllButton" (mkState false [])) `shouldEqual` true
    it "accepts reverse loop without subtitles" $
      isRight (validateFormState "downloadAllButton" (mkState true [])) `shouldEqual` true
    it "accepts subtitles without reverse loop" $
      isRight (validateFormState "exportStateButton" (mkState false [ subtitle ])) `shouldEqual` true
    it "rejects reverse loop with subtitles as invalid_input for the given control" $
      map (const unit) (lmap' (validateFormState "copyTranscriptButton" (mkState true [ subtitle ])))
        `shouldEqual` Left "[copyTranscriptButton] Invalid Input: ReverseLoop and subtitles not supported"
  where
  lmap' = case _ of
    Left e -> Left (show e)
    Right s -> Right s

subtitle :: Subtitle
subtitle = Subtitle
  { videoPosition: DurationRange { start: Milliseconds 0.0, end: Milliseconds 500.0 }
  , value: "ciao"
  , font: Impact
  , fontSize: 24
  , color: White
  , screenPosition: Bottom
  }

mkState :: Boolean -> Array Subtitle -> State
mkState reverseLoop subtitles =
  State
    { cutVideo: DurationRange { start: Milliseconds 0.0, end: Milliseconds 1000.0 }
    , source: WebURL (WURL (unsafePartial fromJust (fromString "https://www.youtube.com/watch?v=dQw4w9WgXcQ")))
    , filename: "sgar_TestClip"
    , reverseLoop
    , loopbackSpeed: 1.0
    , uploadLocalFile: true
    , artist: "Xah Lee"
    , title: "Valid title"
    , subtitles
    , shiftVideoSync: Milliseconds 0.0
    }
