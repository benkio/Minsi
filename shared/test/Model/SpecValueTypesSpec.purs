-- | Spec obligations for the value types, enums and known artists of
-- | specs/minsi.allium, against the shared model (`Model.State.State`,
-- | `Model.ArtistPrefix`).
module Test.Model.SpecValueTypesSpec where

import Prelude

import Data.Array (length, nub, (!!))
import Data.Either (Either(..), isRight)
import Data.Map as Map
import Data.Maybe (Maybe(..), fromJust)
import Data.Time.Duration (Milliseconds(..))
import Data.Tuple (Tuple(..))
import Data.URL (fromString)
import Effect.Class (liftEffect)
import Model.ArtistPrefix (artistPrefixMap)
import Model.State.State (Color(..), DurationRange(..), Font(..), Position(..), Source(..), State(..), Subtitle(..), WURL(..), importedLocalFilePlaceholder, isLocalFile)
import Partial.Unsafe (unsafePartial)
import Test.QuickCheck (quickCheck, (===))
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)
import Yoga.JSON (readJSON, writeJSON)

range :: Number -> Number -> DurationRange
range s e = DurationRange { start: Milliseconds s, end: Milliseconds e }

web :: String -> Source
web u = WebURL (WURL (unsafePartial fromJust (fromString u)))

aSubtitle :: Subtitle
aSubtitle = Subtitle
  { videoPosition: range 100.0 900.0
  , value: "ciao"
  , font: ArialBlack
  , fontSize: 32
  , color: Yellow
  , screenPosition: Top
  }

aRequest :: State
aRequest = State
  { cutVideo: range 0.0 1000.0
  , source: web "https://www.youtube.com/watch?v=dQw4w9WgXcQ"
  , filename: "xah_Clip"
  , reverseLoop: false
  , loopbackSpeed: 1.5
  , uploadLocalFile: false
  , artist: "Xah Lee"
  , title: "Title"
  , subtitles: [ aSubtitle ]
  , shiftVideoSync: Milliseconds (-250.0)
  }

type RequestShape =
  { filename :: String
  , source :: String
  , cutVideo :: { start :: Number, end :: Number }
  , reverseLoop :: Boolean
  , loopbackSpeed :: Number
  , shiftVideoSync :: Number
  , artist :: String
  , title :: String
  , subtitles :: Array SubtitleShape
  , uploadLocalFile :: Boolean
  }

type SubtitleShape =
  { videoPosition :: { start :: Number, end :: Number }
  , value :: String
  , font :: String
  , fontSize :: Int
  , color :: String
  , screenPosition :: String
  }

spec :: Spec Unit
spec = do
  describe "value types" do
    -- obligation: value-equality.MediaRange
    it "value-equality.MediaRange: ranges are equal exactly when start and end are" do
      (range 0.0 1000.0 == range 0.0 1000.0) `shouldEqual` true
      (range 0.0 1000.0 == range 0.0 1001.0) `shouldEqual` false
      (range 1.0 1000.0 == range 0.0 1000.0) `shouldEqual` false
      liftEffect $ quickCheck \(Tuple a b) (Tuple c d) -> (range a b == range c d) === (a == c && b == d)

    -- obligation: entity-fields.MediaRange
    it "entity-fields.MediaRange: a range carries start and end in milliseconds" do
      readJSON (writeJSON (range 250.0 1250.0)) `shouldEqual` (Right { start: 250.0, end: 1250.0 } :: Either _ { start :: Number, end :: Number })

    -- obligation: value-equality.VideoSource
    -- obligation: enum-comparable.SourceKind
    it "value-equality.VideoSource: web sources are equal by URL; a local file source equals any other local file source" do
      (web "https://youtu.be/abc" == web "https://youtu.be/abc") `shouldEqual` true
      (web "https://youtu.be/abc" == web "https://youtu.be/def") `shouldEqual` false
      (LocalFile importedLocalFilePlaceholder == LocalFile importedLocalFilePlaceholder) `shouldEqual` true
      (LocalFile importedLocalFilePlaceholder == web "https://youtu.be/abc") `shouldEqual` false
      map isLocalFile [ LocalFile importedLocalFilePlaceholder, web "https://youtu.be/abc" ] `shouldEqual` [ true, false ]

    -- obligation: entity-fields.VideoSource
    it "entity-fields.VideoSource: the kind is recorded, with the URL only for web sources" do
      writeJSON (web "https://youtu.be/abc") `shouldEqual` "\"https://youtu.be/abc\""
      writeJSON (LocalFile importedLocalFilePlaceholder) `shouldEqual` "\"LocalFile\""

    -- obligation: entity-fields.Subtitle
    it "entity-fields.Subtitle: a subtitle carries position, text, font, size, colour and screen position" do
      readJSON (writeJSON aSubtitle)
        `shouldEqual`
          ( Right
              { videoPosition: { start: 100.0, end: 900.0 }
              , value: "ciao"
              , font: "Arial Black"
              , fontSize: 32
              , color: "#FFD400"
              , screenPosition: "Top"
              } :: Either _ SubtitleShape
          )

    -- obligation: entity-fields.ClipRequest
    it "entity-fields.ClipRequest: a request carries every declared field and survives the JSON exchange" do
      let shape = readJSON (writeJSON aRequest) :: Either _ RequestShape
      isRight shape `shouldEqual` true
      map _.shiftVideoSync shape `shouldEqual` Right (-250.0)
      map _.loopbackSpeed shape `shouldEqual` Right 1.5
      map (writeJSON :: State -> String) (readJSON (writeJSON aRequest) :: Either _ State) `shouldEqual` Right (writeJSON aRequest)

  describe "enums" do
    -- obligation: enum-comparable.Font
    it "enum-comparable.Font: fonts compare by value" do
      [ Impact == Impact, ArialBlack == ArialBlack, Impact == ArialBlack ] `shouldEqual` [ true, true, false ]

    -- obligation: enum-comparable.SubtitleColor
    it "enum-comparable.SubtitleColor: colours compare by value" do
      let colors = [ White, Black, LightGreen, LightOrange, Yellow ]
      length (nub (map show colors)) `shouldEqual` 5
      [ Yellow == Yellow, Yellow == LightOrange, White == Black ] `shouldEqual` [ true, false, false ]

    -- obligation: enum-comparable.ScreenPosition
    it "enum-comparable.ScreenPosition: screen positions compare by value" do
      [ Top == Top, Bottom == Bottom, Top == Bottom ] `shouldEqual` [ true, true, false ]

  describe "known artists" do
    -- obligation: entity-fields.KnownArtist
    it "entity-fields.KnownArtist: the shipped artists and their prefixes are the spec defaults" do
      Map.toUnfoldable artistPrefixMap
        `shouldEqual`
          [ Tuple "Alessandro Barbero" "abar_"
          , Tuple "Alessandro Orlando" "orl_"
          , Tuple "Germano Mosconi" "mos_"
          , Tuple "Omar Palermo" "ytai_"
          , Tuple "Pino Scotto" "pino_"
          , Tuple "Richard Philip Henry John Benson" "rphjb_"
          , Tuple "Vittorio Sgarbi" "sgar_"
          , Tuple "Xah Lee" "xah_"
          ]

    -- obligation: invariant.UniqueArtistPrefix
    it "invariant.UniqueArtistPrefix: two different known artists never share a prefix" do
      let
        entries :: Array (Tuple String String)
        entries = Map.toUnfoldable artistPrefixMap
        n = length entries
      length (nub (map (\(Tuple _ p) -> p) entries)) `shouldEqual` n
      liftEffect $ quickCheck \(i :: Int) (j :: Int) ->
        let
          a = entries !! (i `mod` n)
          b = entries !! (j `mod` n)
        in
          case a, b of
            Just (Tuple na pa), Just (Tuple nb pb) -> (na /= nb) === (pa /= pb)
            _, _ -> true === true
