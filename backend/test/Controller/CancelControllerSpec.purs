module Test.Controller.CancelControllerSpec where

import Prelude

import Command.Command (withTrackedProcess)
import Control.Monad.Error.Class (throwError, try)
import Controller.CancelController (shouldCancel)
import Data.Array as Array
import Data.Either (isLeft)
import Data.Maybe (Maybe(..), isNothing)
import Domain.ProcessStatus (ProcessStatus(..))
import Effect.Aff (Aff)
import Effect.Aff.Class (liftAff)
import Effect.Class (liftEffect)
import Effect.Exception (error)
import Effect.Ref as Ref
import InMemoryDB (KillableProcess(..), clearStore, initStore, insert, insertProcessStatus, isCancelled, killProcesses, lookupProcessStatus, lookupProcesses, registerProcess)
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
      _ <- liftEffect $ registerProcess "clip-a" processA store
      _ <- liftEffect $ registerProcess "clip-b" processB store
      liftAff $ killProcesses "clip-a" store
      aCalls <- liftEffect $ Ref.read killedA
      bCalls <- liftEffect $ Ref.read killedB
      aCalls `shouldEqual` [ "a" ]
      bCalls `shouldEqual` []

    it "does not kill a process whose registration was released" do
      store <- liftEffect initStore
      killed <- liftEffect $ Ref.new []
      release <- liftEffect $ registerProcess "clip" (fakeProcess killed "done") store
      liftEffect release
      liftAff $ killProcesses "clip" store
      calls <- liftEffect $ Ref.read killed
      calls `shouldEqual` []

    it "releases only its own registration when runs share a filename" do
      store <- liftEffect initStore
      killed <- liftEffect $ Ref.new []
      releaseFirst <- liftEffect $ registerProcess "clip" (fakeProcess killed "first") store
      _ <- liftEffect $ registerProcess "clip" (fakeProcess killed "second") store
      liftEffect releaseFirst
      liftEffect releaseFirst
      liftAff $ killProcesses "clip" store
      calls <- liftEffect $ Ref.read killed
      calls `shouldEqual` [ "second" ]

    it "kills every process of a computation and forgets them" do
      store <- liftEffect initStore
      killed <- liftEffect $ Ref.new []
      _ <- liftEffect $ registerProcess "clip" (fakeProcess killed "one") store
      _ <- liftEffect $ registerProcess "clip" (fakeProcess killed "two") store
      liftAff $ killProcesses "clip" store
      liftAff $ killProcesses "clip" store
      calls <- liftEffect $ Ref.read killed
      Array.sort calls `shouldEqual` [ "one", "two" ]

  describe "isCancelled" do
    it "is true only for a Cancelled run" do
      store <- liftEffect initStore
      liftEffect $ insert "clip" Nothing (Pending "download") store
      before <- liftEffect $ isCancelled "clip" store
      liftEffect $ insertProcessStatus "clip" Cancelled store
      after <- liftEffect $ isCancelled "clip" store
      unknown <- liftEffect $ isCancelled "other" store
      { before, after, unknown } `shouldEqual` { before: false, after: true, unknown: false }

  describe "withTrackedProcess" do
    it "registers while running and releases afterwards, even on failure" do
      store <- liftEffect initStore
      killed <- liftEffect $ Ref.new []
      liftEffect $ insert "clip" Nothing (Pending "download") store
      duringRun <- withTrackedProcess store "clip" (fakeProcess killed "p") (liftEffect $ lookupProcesses "clip" store)
      let during = Array.length duringRun
      failure <- try $ withTrackedProcess store "clip" (fakeProcess killed "p") (throwError (error "boom") :: Aff Unit)
      after <- liftEffect $ lookupProcesses "clip" store
      { during, failed: isLeft failure, after: Array.length after } `shouldEqual` { during: 1, failed: true, after: 0 }

    it "kills the process and aborts when the run was cancelled meanwhile" do
      store <- liftEffect initStore
      killed <- liftEffect $ Ref.new []
      liftEffect $ insert "clip" Nothing (Pending "download") store
      liftEffect $ insertProcessStatus "clip" Cancelled store
      ran <- liftEffect $ Ref.new false
      result <- try $ withTrackedProcess store "clip" (fakeProcess killed "late") (liftEffect $ Ref.write true ran)
      calls <- liftEffect $ Ref.read killed
      didRun <- liftEffect $ Ref.read ran
      remaining <- liftEffect $ lookupProcesses "clip" store
      { aborted: isLeft result, calls, didRun, remaining: Array.length remaining }
        `shouldEqual` { aborted: true, calls: [ "late" ], didRun: false, remaining: 0 }
