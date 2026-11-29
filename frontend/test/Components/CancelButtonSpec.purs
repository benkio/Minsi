module Test.Components.CancelButtonSpec where

import Components.HtmlIdAndClasses (loadingModalCancelButtonId)
import Endpoints.StatusPolling (PollingResult(..))
import Prelude
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = do
  describe "loading modal cancel button" do
    it "has a stable element id" do
      loadingModalCancelButtonId `shouldEqual` "loadingModalCancelButton"

  describe "status polling outcome" do
    it "distinguishes cancellation from completion" do
      (PollingCancelled == PollingCancelled) `shouldEqual` true
      (PollingCancelled == PollingCompleted) `shouldEqual` false
