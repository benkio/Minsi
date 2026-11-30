module Test.InMemoryDBSpec where

import Prelude

import Data.Maybe (Maybe(..))
import Data.Tuple (Tuple(..))
import Domain.ProcessStatus (ProcessStatus(..), pending)
import Effect (Effect)
import Effect.Class (liftEffect)
import InMemoryDB (Store, clearStepProgress, clearStore, finishRun, initStore, insertProcessStatus, lookupProcessStatus, startRun, updateStepProgress)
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
      status `shouldEqual` Just (Pending "Download" (Just 42))

    it "ignores progress once another step is current" do
      store <- liftEffect initStore
      status <- liftEffect do
        run <- startRun "f" Nothing (pending "Download") store
        insertProcessStatus run "f" (pending "Audio Normalization") store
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
      status `shouldEqual` Just (Pending "Download" (Just 42))

    it "never moves the percentage backwards, only a clear starts over" do
      store <- liftEffect initStore
      Tuple status restarted <- liftEffect do
        run <- startRun "f" Nothing (pending "Download") store
        updateStepProgress run "f" "Download" 60.0 store
        updateStepProgress run "f" "Download" 10.0 store
        held <- statusOf store
        clearStepProgress run "f" "Download" store
        updateStepProgress run "f" "Download" 10.0 store
        again <- statusOf store
        pure (Tuple held again)
      status `shouldEqual` Just (Pending "Download" (Just 60))
      restarted `shouldEqual` Just (Pending "Download" (Just 10))

  describe "run ownership" do
    it "lets a superseded run neither report progress nor change the status" do
      store <- liftEffect initStore
      Tuple distinct status <- liftEffect do
        runA <- startRun "f" Nothing (pending "Download") store
        runB <- startRun "f" Nothing (pending "Download") store
        updateStepProgress runA "f" "Download" 80.0 store
        insertProcessStatus runA "f" (pending "Loop") store
        finishRun runA "f" Nothing Succeed store
        s <- statusOf store
        pure (Tuple (runA /= runB) s)
      distinct `shouldEqual` true
      status `shouldEqual` Just (pending "Download")

    it "lets the owning run finish" do
      store <- liftEffect initStore
      status <- liftEffect do
        run <- startRun "f" Nothing (pending "Download") store
        finishRun run "f" Nothing Succeed store
        statusOf store
      status `shouldEqual` Just Succeed

    it "does not let an abandoned run recreate an entry after a reset" do
      store <- liftEffect initStore
      status <- liftEffect do
        run <- startRun "f" Nothing (pending "Download") store
        clearStore store
        insertProcessStatus run "f" (pending "Loop") store
        finishRun run "f" Nothing Succeed store
        statusOf store
      status `shouldEqual` Nothing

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
        run <- startRun "f" Nothing (Pending "Loop" (Just 5)) store
        clearStepProgress run "f" "Download" store
        statusOf store
      other `shouldEqual` Just (Pending "Loop" (Just 5))
      stale <- liftEffect do
        run <- startRun "f" Nothing (Pending "Download" (Just 5)) store
        clearStepProgress (run - 1) "f" "Download" store
        statusOf store
      stale `shouldEqual` Just (Pending "Download" (Just 5))
