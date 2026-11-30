module Test.InMemoryDBSpec where

import Prelude

import Data.Maybe (Maybe(..))
import Domain.ProcessStatus (ProcessStatus(..), pending)
import Effect.Class (liftEffect)
import InMemoryDB (initStore, insert, insertProcessStatus, lookupProcessStatus, updateStepProgress)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

statusOf :: _ -> _
statusOf store = map (map _.processStatus) (lookupProcessStatus "f" store)

spec :: Spec Unit
spec = describe "updateStepProgress" do
  it "records progress for the current step" do
    store <- liftEffect initStore
    status <- liftEffect do
      insert "f" Nothing (pending "Download") store
      updateStepProgress "f" "Download" 42.5 store
      statusOf store
    status `shouldEqual` Just (Pending "Download" (Just 42.5))

  it "ignores progress once another step is current" do
    store <- liftEffect initStore
    status <- liftEffect do
      insert "f" Nothing (pending "Download") store
      insertProcessStatus "f" (pending "Audio Normalization") store
      updateStepProgress "f" "Download" 99.0 store
      statusOf store
    status `shouldEqual` Just (pending "Audio Normalization")

  it "does not resurrect a finished job" do
    store <- liftEffect initStore
    status <- liftEffect do
      insert "f" Nothing Succeed store
      updateStepProgress "f" "Download" 50.0 store
      statusOf store
    status `shouldEqual` Just Succeed

  it "keeps the stored value when the whole-number percentage is unchanged" do
    store <- liftEffect initStore
    status <- liftEffect do
      insert "f" Nothing (pending "Download") store
      updateStepProgress "f" "Download" 42.1 store
      updateStepProgress "f" "Download" 42.9 store
      statusOf store
    status `shouldEqual` Just (Pending "Download" (Just 42.1))

  it "allows the percentage to be reset" do
    store <- liftEffect initStore
    status <- liftEffect do
      insert "f" Nothing (pending "Download") store
      updateStepProgress "f" "Download" 60.0 store
      updateStepProgress "f" "Download" 0.0 store
      statusOf store
    status `shouldEqual` Just (Pending "Download" (Just 0.0))
