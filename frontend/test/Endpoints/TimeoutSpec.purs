module Test.Endpoints.TimeoutSpec where

import Prelude

import Data.Either (Either(..), isLeft)
import Data.Time.Duration (Milliseconds(..))
import Effect.Aff (Aff, delay, try)
import Effect.Class (liftEffect)
import Effect.Exception (name)
import Endpoints.Timeout (withTimeout)
import MinsiErrors (MinsiError(..), throwMinsiError)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = do
  describe "withTimeout" do
    it "returns the result of an action that finishes in time" do
      r <- withTimeout (Milliseconds 500.0) UploadTimeout (pure 42)
      r `shouldEqual` 42
    it "fails with the given error when the action is too slow" do
      r <- try (withTimeout (Milliseconds 20.0) StatusTimeout (delay (Milliseconds 2000.0) $> 1))
      (isLeft r) `shouldEqual` true
      (either' name r) `shouldEqual` "StatusTimeout"
    it "rethrows an action failure unchanged instead of a timeout" do
      r <- try (withTimeout (Milliseconds 2000.0) StatusTimeout (liftEffect (throwMinsiError (ComputeFailed "boom"))) :: Aff Int)
      (either' name r) `shouldEqual` "ComputeFailed"
  where
  either' f = case _ of
    Left e -> f e
    Right _ -> ""
