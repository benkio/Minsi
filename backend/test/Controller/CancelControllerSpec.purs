module Test.Controller.CancelControllerSpec where

import Prelude

import Controller.CancelController (shouldCancel)
import Data.Maybe (Maybe(..), isNothing)
import Domain.ProcessStatus (ProcessStatus(..))
import Effect.Aff.Class (liftAff)
import Effect.Class (liftEffect)
import Effect.Ref as Ref
import InMemoryDB (KillableProcess(..), clearStore, initStore, insert, insertProcessStatus, killProcesses, lookupProcessStatus, registerProcess)
import Response.StatusResponse (buildResponse)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

fakeProcess :: Ref.Ref (Array String) -> String -> KillableProcess
fakeProcess killedRef label = KillableProcess
  { killForced: \_ -> do
      liftEffect $ Ref.modify_ (_ <> [ label ]) killedRef
      pure true
  }

spec :: Spec Unit
spec = do
  describe "Cancelled status" do
    it "maps to the Cancelled API status" do
      buildResponse Cancelled `shouldEqual` { status: "Cancelled", description: "" }

  describe "late cancellation" do
    it "keeps outputs of succeeded and already-cancelled runs" do
      shouldCancel { state: Nothing, processStatus: Succeed } `shouldEqual` false
      shouldCancel { state: Nothing, processStatus: Cancelled } `shouldEqual` false

    it "still cancels pending, failed and uploaded runs" do
      shouldCancel { state: Nothing, processStatus: Pending "download" } `shouldEqual` true
      shouldCancel { state: Nothing, processStatus: Failed "boom" } `shouldEqual` true
      shouldCancel { state: Nothing, processStatus: LocalFileUploaded "" } `shouldEqual` true

  describe "in-memory status store" do
    it "keeps Cancelled as the terminal status until the store is cleared" do
      store <- liftEffect initStore
      liftEffect $ insert "clip" Nothing (Pending "download") store
      liftEffect $ insertProcessStatus "clip" Cancelled store
      cancelled <- liftEffect $ lookupProcessStatus "clip" store
      (map _.processStatus cancelled) `shouldEqual` Just Cancelled
      liftEffect $ clearStore store
      cleared <- liftEffect $ lookupProcessStatus "clip" store
      isNothing cleared `shouldEqual` true

  describe "process registry cancellation" do
    it "kills only processes registered for the cancelled filename" do
      store <- liftEffect initStore
      killedA <- liftEffect $ Ref.new []
      killedB <- liftEffect $ Ref.new []
      let processA = fakeProcess killedA "a"
      let processB = fakeProcess killedB "b"
      liftEffect $ registerProcess "clip-a" processA store
      liftEffect $ registerProcess "clip-b" processB store
      liftAff $ killProcesses "clip-a" store
      aCalls <- liftEffect $ Ref.read killedA
      bCalls <- liftEffect $ Ref.read killedB
      aCalls `shouldEqual` [ "a" ]
      bCalls `shouldEqual` []
