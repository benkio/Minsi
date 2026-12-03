-- | Spec obligations for contract SharedClipValidation (specs/minsi.allium):
-- | the signatures and their @invariant rules, checked as properties of the
-- | shared predicates, and the SingleDefinition invariant through the request
-- | validation (`validateState`) both sides run.
module Test.Validations.SharedClipValidationContractSpec where

import Prelude

import Data.Array (replicate)
import Data.Either (isLeft, isRight)
import Data.Maybe (fromJust)
import Data.String (length)
import Data.String.CodeUnits (fromCharArray)
import Data.Time.Duration (Milliseconds(..))
import Data.URL (fromString)
import Effect.Class (liftEffect)
import Model.State.State (DurationRange(..), Source(..), State(..), WURL(..), validateState)
import Partial.Unsafe (unsafePartial)
import Test.QuickCheck (quickCheck, (===))
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)
import Validations.ClipValidation (isValidOutputName, isValidPlaybackSpeed, isValidRange)

withName :: String -> State
withName n = withSpeedAndCut n 1.0 0.0 1000.0

withSpeedAndCut :: String -> Number -> Number -> Number -> State
withSpeedAndCut n speed start end = State
  { cutVideo: DurationRange { start: Milliseconds start, end: Milliseconds end }
  , source: WebURL (WURL (unsafePartial fromJust (fromString "https://www.youtube.com/watch?v=dQw4w9WgXcQ")))
  , filename: n
  , reverseLoop: false
  , loopbackSpeed: speed
  , uploadLocalFile: false
  , artist: "Xah Lee"
  , title: "Title"
  , subtitles: []
  , shiftVideoSync: Milliseconds 0.0
  }

spec :: Spec Unit
spec = do
  describe "contract SharedClipValidation" do
    -- obligation: contract-signature.SharedClipValidation.is_valid_output_name
    it "contract-signature.SharedClipValidation.is_valid_output_name: OutputNameRule, prefix_Name of at most 50 characters" do
      map isValidOutputName [ "a_X", "abcde_1Clip", "xah_Clip2" ] `shouldEqual` [ true, true, true ]
      map isValidOutputName [ "abcdef_Clip", "xah_clip", "Xah_Clip", "xah_", "xah_Cl ip", "xah_Clip.mp4" ] `shouldEqual` [ false, false, false, false, false, false ]
      let long n = "xah_C" <> fromCharArray (replicate (n - 5) 'x')
      map (\n -> isValidOutputName (long n)) [ 50, 51 ] `shouldEqual` [ true, false ]
      liftEffect $ quickCheck \(s :: String) -> not (isValidOutputName s) || length s <= 50

    -- obligation: contract-signature.SharedClipValidation.is_valid_playback_speed
    it "contract-signature.SharedClipValidation.is_valid_playback_speed: PlaybackSpeedRule, 0.25 <= speed <= 4" do
      liftEffect $ quickCheck \(s :: Number) -> isValidPlaybackSpeed s === (0.25 <= s && s <= 4.0)
      map isValidPlaybackSpeed [ 0.25, 4.0, 0.2499, 4.0001 ] `shouldEqual` [ true, true, false, false ]

    -- obligation: contract-signature.SharedClipValidation.is_valid_range
    it "contract-signature.SharedClipValidation.is_valid_range: RangeRule, start < end - 100" do
      liftEffect $ quickCheck \(a :: Number) (b :: Number) -> isValidRange a b === (a < b - 100.0)
      map (\e -> isValidRange 1000.0 e) [ 1100.0, 1100.5 ] `shouldEqual` [ false, true ]

    it "invariant SharedClipValidation.SingleDefinition: request validation accepts exactly what the shared predicates accept" do
      liftEffect $ quickCheck \(speed :: Number) -> isRight (validateState (withSpeedAndCut "xah_Clip" speed 0.0 1000.0)) === isValidPlaybackSpeed speed
      liftEffect $ quickCheck \(a :: Number) (b :: Number) -> isRight (validateState (withSpeedAndCut "xah_Clip" 1.0 a b)) === isValidRange a b
      isLeft (validateState (withName "xah_clip")) `shouldEqual` true
      isRight (validateState (withName "xah_Clip")) `shouldEqual` true
