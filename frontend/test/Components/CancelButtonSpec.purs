module Test.Components.CancelButtonSpec where

import Prelude

import Components.HtmlIdAndClasses (loadingModalCancelButtonId)
import Contracts.Api (StatusResponse)
import Control.Monad.Error.Class (try)
import Data.Array (index, length)
import Data.Either (isLeft)
import Data.Maybe (Maybe(..), fromMaybe)
import Data.Time.Duration (Milliseconds(..))
import Domain.ProcessStatus (ProcessStatus(..))
import Effect.Aff (Aff)
import Effect.Class (liftEffect)
import Effect.Ref as Ref
import Endpoints.StatusPolling (PollingResult(..), pollStatus)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

-- | A status endpoint replaying the given responses; the last one repeats.
scriptedStatus :: Array StatusResponse -> Aff { fetch :: String -> Aff StatusResponse, calls :: Aff Int }
scriptedStatus responses = do
  counter <- liftEffect $ Ref.new 0
  pure
    { fetch: \_ -> liftEffect do
        n <- Ref.modify (_ + 1) counter
        pure $ fromMaybe { status: "Pending", description: "" } (index responses (min (n - 1) (length responses - 1)))
    , calls: liftEffect $ Ref.read counter
    }

pending :: String -> StatusResponse
pending description = { status: "Pending", description }

spec :: Spec Unit
spec = do
  describe "loading modal cancel button" do
    it "has a stable element id" do
      loadingModalCancelButtonId `shouldEqual` "loadingModalCancelButton"

  describe "pollStatus" do
    let poll fetch = pollStatus fetch (Milliseconds 0.0) "clip" Succeed Nothing

    it "stops polling as soon as the backend reports Cancelled" do
      { fetch, calls } <- scriptedStatus [ pending "a", pending "b", { status: "Cancelled", description: "" }, pending "never" ]
      result <- poll fetch
      n <- calls
      { result, n } `shouldEqual` { result: PollingCancelled, n: 3 }

    it "completes when the target status is reached" do
      { fetch, calls } <- scriptedStatus [ pending "a", { status: "Succeed", description: "" } ]
      result <- poll fetch
      n <- calls
      { result, n } `shouldEqual` { result: PollingCompleted, n: 2 }

    it "fails when the backend reports Failed" do
      { fetch } <- scriptedStatus [ { status: "Failed", description: "boom" } ]
      result <- try (poll fetch)
      isLeft result `shouldEqual` true

    it "reports each pending description to the progress handler" do
      { fetch } <- scriptedStatus [ pending "a", pending "b", { status: "Succeed", description: "" } ]
      seen <- liftEffect $ Ref.new []
      let handler description idx = liftEffect $ Ref.modify_ (_ <> [ show idx <> ":" <> description ]) seen
      result <- pollStatus fetch (Milliseconds 0.0) "clip" Succeed (Just handler)
      progress <- liftEffect $ Ref.read seen
      { result, progress } `shouldEqual` { result: PollingCompleted, progress: [ "0:a", "1:b" ] }

  describe "PollingResult" do
    it "distinguishes cancellation from completion" do
      (PollingCancelled == PollingCompleted) `shouldEqual` false
