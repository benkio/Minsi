module Test.InMemoryDBSpec where

import Prelude

import Data.Maybe (Maybe(..))
import Domain.ProcessStatus (ProcessStatus(..), pending)
import Effect.Class (liftEffect)
import Effect (Effect)
import InMemoryDB (Store, clearStepProgress, initStore, insert, insertProcessStatus, lookupProcessStatus, updateStepProgress)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

statusOf :: Store -> Effect (Maybe ProcessStatus)
statusOf store = map (map _.processStatus) (lookupProcessStatus "f" store)

spec :: Spec Unit
spec = do
  describe "updateStepProgress" do
    it "records progress for the current step" do
      store <- liftEffect initStore
      status <- liftEffect do
        insert "f" Nothing (pending "Download") store
        updateStepProgress "f" "Download" 42.5 store
        statusOf store
      status `shouldEqual` Just (Pending "Download" (Just 42.0))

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

    it "stores whole percentages and ignores changes within the same one" do
      store <- liftEffect initStore
      status <- liftEffect do
        insert "f" Nothing (pending "Download") store
        updateStepProgress "f" "Download" 42.1 store
        updateStepProgress "f" "Download" 42.9 store
        statusOf store
      status `shouldEqual` Just (Pending "Download" (Just 42.0))

    it "never moves the percentage backwards, only a clear starts over" do
      store <- liftEffect initStore
      status <- liftEffect do
        insert "f" Nothing (pending "Download") store
        updateStepProgress "f" "Download" 60.0 store
        updateStepProgress "f" "Download" 10.0 store
        statusOf store
      status `shouldEqual` Just (Pending "Download" (Just 60.0))
      restarted <- liftEffect do
        clearStepProgress "f" "Download" store
        updateStepProgress "f" "Download" 10.0 store
        statusOf store
      restarted `shouldEqual` Just (Pending "Download" (Just 10.0))

  describe "clearStepProgress" do
    it "clears progress for the current step" do
      store <- liftEffect initStore
      status <- liftEffect do
        insert "f" Nothing (pending "Download") store
        updateStepProgress "f" "Download" 60.0 store
        clearStepProgress "f" "Download" store
        statusOf store
      status `shouldEqual` Just (pending "Download")

    it "leaves other steps and terminal statuses alone" do
      store <- liftEffect initStore
      status <- liftEffect do
        insert "f" Nothing (Pending "Loop" (Just 5.0)) store
        clearStepProgress "f" "Download" store
        statusOf store
      status `shouldEqual` Just (Pending "Loop" (Just 5.0))
