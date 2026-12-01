module Test.Model.StateSpec where

import Prelude

import Data.Either (Either(..), isLeft, isRight)
import Effect.Class (liftEffect)
import Model.State.State (Color(..), DurationRange(..), Font(..), Position(..), State(..), Subtitle(..), WURL(..), Source(..), validateFilename, validateRange, validateState, validateSubtitles)
import Test.Arbitrary (InvalidDurationRange(..), LongerThanNCharacters(..), NonEmptyInvalidDurationRanges(..), NonEmptyValidDurationRanges(..), ValidDurationRange(..))
import Test.QuickCheck (quickCheck)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (fail, shouldEqual)
import Yoga.JSON (readJSON)
import Partial.Unsafe (unsafePartial)
import Data.Maybe (fromJust)
import Data.Time.Duration (Milliseconds(..))
import Data.URL (fromString)

spec :: Spec Unit
spec = do
  describe "validateRange" do
    it "returns Left if the duration range is invalid" $ liftEffect $
      quickCheck \(InvalidDurationRange range) -> isLeft (validateRange range)
    it "returns Right if the duration range is valid" $ liftEffect $
      quickCheck \(ValidDurationRange range) -> isRight (validateRange range)
  describe "validateSubtitles" do
    it "returns Right if the subtitles are empty and reverseLoop is true" $ liftEffect $
      (isRight (validateSubtitles (buildSubtitle []) true)) `shouldEqual` true
    it "returns Right if the subtitles are non empty and valid and reverseLoop is false" $ liftEffect $
      quickCheck \(NonEmptyValidDurationRanges ranges) ->
        isRight (validateSubtitles (buildSubtitle ranges) false)
    it "returns Left if the subtitles are not empty and reverseLoop is true" $ liftEffect $
      quickCheck \(NonEmptyValidDurationRanges ranges) ->
        isLeft (validateSubtitles (buildSubtitle ranges) true)
    it "returns Left if the subtitles are not empty and invalid and reverseLoop is false" $ liftEffect $
      quickCheck \(NonEmptyInvalidDurationRanges ranges) ->
        isLeft (validateSubtitles (buildSubtitle ranges) false)
  describe "validateFilename" do
    it "returns Left if the filename is longer then 50 chars" $ liftEffect $
      quickCheck \(LongerThanNCharacters { value }) -> isLeft (validateFilename value)
  describe "validateState" do
    it "accepts a youtube.com live URL source from imported JSON" $ liftEffect $ do
      let
        json =
          """{"uploadLocalFile":true,"title":"Fak These Fakheads","subtitles":[],"source":"https://www.youtube.com/live/vyB7BnvGOE4?t=2130","shiftVideoSync":0,"reverseLoop":false,"loopbackSpeed":1,"filename":"xah_FakTheseFakheads","cutVideo":{"start":2130948,"end":2134189},"artist":"Xah Lee"}"""
      case readJSON json :: Either _ State of
        Left err -> fail ("JSON parse failed: " <> show err)
        Right state -> isRight (validateState state) `shouldEqual` true
    it "rejects empty title" $ liftEffect $ do
      let state = mkValidState { artist: "Xah Lee", title: "" }
      isLeft (validateState state) `shouldEqual` true
    it "rejects empty artist" $ liftEffect $ do
      let state = mkValidState { artist: "", title: "Valid title" }
      isLeft (validateState state) `shouldEqual` true
    it "rejects a filename without the prefix_Name pattern" $ liftEffect $ do
      isLeft (validateState (withState _ { filename = "nopattern" })) `shouldEqual` true
    it "rejects playback speed out of range instead of clamping" $ liftEffect $ do
      isLeft (validateState (withState _ { loopbackSpeed = 0.1 })) `shouldEqual` true
      isLeft (validateState (withState _ { loopbackSpeed = 4.1 })) `shouldEqual` true
    it "accepts playback speed at the boundaries" $ liftEffect $ do
      isRight (validateState (withState _ { loopbackSpeed = 0.25 })) `shouldEqual` true
      isRight (validateState (withState _ { loopbackSpeed = 4.0 })) `shouldEqual` true
    it "rejects reverse loop together with subtitles" $ liftEffect $ do
      let subs = buildSubtitle [ DurationRange { start: Milliseconds 0.0, end: Milliseconds 500.0 } ]
      isLeft (validateState (withState _ { reverseLoop = true, subtitles = subs })) `shouldEqual` true

withState :: ({ cutVideo :: DurationRange, source :: Source, filename :: String, reverseLoop :: Boolean, loopbackSpeed :: Number, uploadLocalFile :: Boolean, artist :: String, title :: String, subtitles :: Array Subtitle, shiftVideoSync :: Milliseconds } -> { cutVideo :: DurationRange, source :: Source, filename :: String, reverseLoop :: Boolean, loopbackSpeed :: Number, uploadLocalFile :: Boolean, artist :: String, title :: String, subtitles :: Array Subtitle, shiftVideoSync :: Milliseconds }) -> State
withState f = case mkValidState { artist: "Xah Lee", title: "Valid title" } of
  State r -> State (f r)

buildSubtitle :: Array DurationRange -> Array Subtitle
buildSubtitle ranges =
  map (\videoPosition -> Subtitle { videoPosition, value: "", font: Impact, fontSize: 24, color: White, screenPosition: Bottom }) ranges

mkValidState :: { artist :: String, title :: String } -> State
mkValidState { artist, title } =
  State
    { cutVideo: DurationRange { start: Milliseconds 0.0, end: Milliseconds 1000.0 }
    , source: WebURL (WURL (unsafePartial fromJust (fromString "https://www.youtube.com/watch?v=dQw4w9WgXcQ")))
    , filename: "sgar_TestClip"
    , reverseLoop: false
    , loopbackSpeed: 1.0
    , uploadLocalFile: true
    , artist
    , title
    , subtitles: []
    , shiftVideoSync: Milliseconds 0.0
    }
