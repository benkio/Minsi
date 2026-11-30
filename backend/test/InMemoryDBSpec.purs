module Test.InMemoryDBSpec where

import Prelude

import Data.Maybe (Maybe(..))
import Data.Tuple (Tuple(..))
import Domain.ProcessStatus (ProcessStatus(..), pending)
import Effect (Effect)
import Effect.Class (liftEffect)
import InMemoryDB (Store, clearStepProgress, initStore, insert, insertProcessStatus, lookupProcessStatus, startRun, updateStepProgress)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

statusOf :: Store -> Effect (Maybe ProcessStatus)
statusOf store = map (map _.processStatus) (lookupProcessStatus "f" store)

spec :: Spec Unit
spec = do
  describe "updateStepProgress" do
    it "records whole-percent progress for the current step" do
      store <- liftEffect initStore
      status <- liftEffect do
        run <- startRun "f" Nothing (pending "Download") store
        updateStepProgress run "f" "Download" 42.5 store
        statusOf store
      status `shouldEqual` Just (Pending "Download" (Just 42.0))

    it "ignores progress once another step is current" do
      store <- liftEffect initStore
      status <- liftEffect do
        run <- startRun "f" Nothing (pending "Download") store
        insertProcessStatus "f" (pending "Audio Normalization") store
        updateStepProgress run "f" "Download" 99.0 store
        statusOf store
      status `shouldEqual` Just (pending "Audio Normalization")

    it "does not resurrect a finished job" do
      store <- liftEffect initStore
      status <- liftEffect do
        run <- startRun "f" Nothing Succeed store
        updateStepProgress run "f" "Download" 50.0 store
        statusOf store
      status `shouldEqual` Just Succeed

    it "ignores changes within the same whole percent" do
      store <- liftEffect initStore
      status <- liftEffect do
        run <- startRun "f" Nothing (pending "Download") store
        updateStepProgress run "f" "Download" 42.1 store
        updateStepProgress run "f" "Download" 42.9 store
        statusOf store
      status `shouldEqual` Just (Pending "Download" (Just 42.0))

    it "never moves the percentage backwards, only a clear starts over" do
      store <- liftEffect initStore
      status <- liftEffect do
        run <- startRun "f" Nothing (pending "Download") store
        updateStepProgress run "f" "Download" 60.0 store
        updateStepProgress run "f" "Download" 10.0 store
        statusOf store
      status `shouldEqual` Just (Pending "Download" (Just 60.0))
      restarted <- liftEffect do
        run <- startRun "f" Nothing (Pending "Download" (Just 60.0)) store
        clearStepProgress run "f" "Download" store
        updateStepProgress run "f" "Download" 10.0 store
        statusOf store
      restarted `shouldEqual` Just (Pending "Download" (Just 10.0))

    it "ignores late progress from an abandoned run of the same file" do
      store <- liftEffect initStore
      Tuple runA status <- liftEffect do
        runA <- startRun "f" Nothing (pending "Download") store
        runB <- startRun "f" Nothing (pending "Download") store
        updateStepProgress runA "f" "Download" 80.0 store
        s <- statusOf store
        pure (Tuple (runA /= runB) s)
      runA `shouldEqual` true
      status `shouldEqual` Just (pending "Download")

  describe "insert" do
    it "keeps the run that owns the entry" do
      store <- liftEffect initStore
      status <- liftEffect do
        run <- startRun "f" Nothing (pending "Download") store
        insert "f" Nothing (pending "Download") store
        updateStepProgress run "f" "Download" 30.0 store
        statusOf store
      status `shouldEqual` Just (Pending "Download" (Just 30.0))

  describe "clearStepProgress" do
    it "clears progress for the current step" do
      store <- liftEffect initStore
      status <- liftEffect do
        run <- startRun "f" Nothing (pending "Download") store
        updateStepProgress run "f" "Download" 60.0 store
        clearStepProgress run "f" "Download" store
        statusOf store
      status `shouldEqual` Just (pending "Download")

    it "leaves other steps and other runs alone" do
      store <- liftEffect initStore
      other <- liftEffect do
        run <- startRun "f" Nothing (Pending "Loop" (Just 5.0)) store
        clearStepProgress run "f" "Download" store
        statusOf store
      other `shouldEqual` Just (Pending "Loop" (Just 5.0))
      stale <- liftEffect do
        run <- startRun "f" Nothing (Pending "Download" (Just 5.0)) store
        clearStepProgress (run - 1) "f" "Download" store
        statusOf store
      stale `shouldEqual` Just (Pending "Download" (Just 5.0))
