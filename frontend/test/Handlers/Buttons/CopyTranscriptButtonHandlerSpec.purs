module Test.Handlers.Buttons.CopyTranscriptButtonHandlerSpec where

import Prelude

import Handlers.Buttons.CopyTranscriptButtonHandler (isStaleTranscriptRequest, isStaleTranscriptRequestForInput)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = do
  describe "isStaleTranscriptRequest" do
    it "returns false when request and current filename match" do
      isStaleTranscriptRequest "abc_Hello" "abc_Hello" `shouldEqual` false

    it "returns true when selected transcript changed during request" do
      isStaleTranscriptRequest "abc_Hello" "abc_Other" `shouldEqual` true

  describe "isStaleTranscriptRequestForInput" do
    it "normalises the raw input before comparing" do
      isStaleTranscriptRequestForInput "abc_Hello" "abc_hello" `shouldEqual` false

    it "returns true when the normalised input differs" do
      isStaleTranscriptRequestForInput "abc_Hello" "abc_other" `shouldEqual` true
