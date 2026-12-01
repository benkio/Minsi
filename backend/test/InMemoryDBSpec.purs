module Test.InMemoryDBSpec where

import Prelude

import Data.Maybe (Maybe(..), isNothing)
import Domain.ProcessStatus (ProcessStatus(..))
import Effect.Class (liftEffect)
import InMemoryDB (clearStore, deleteFinished, finishCompute, initStore, insert, insertProcessStatus, lookupProcessStatus)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = do
  describe "InMemoryDB" do
    it "deleteFinished forgets a finished job" do
      store <- liftEffect initStore
      liftEffect $ insert "a" Nothing Succeed store
      liftEffect $ deleteFinished "a" store
      result <- liftEffect $ lookupProcessStatus "a" store
      isNothing result `shouldEqual` true

    it "deleteFinished never removes a pending job" do
      store <- liftEffect initStore
      liftEffect $ insert "a" Nothing (Pending "start") store
      liftEffect $ deleteFinished "a" store
      result <- liftEffect $ lookupProcessStatus "a" store
      map _.processStatus result `shouldEqual` Just (Pending "start")

    it "deleteFinished does nothing for an unknown job" do
      store <- liftEffect initStore
      liftEffect $ deleteFinished "nope" store

    it "returns Nothing for an unknown filename" do
      store <- liftEffect initStore
      result <- liftEffect $ lookupProcessStatus "unknown" store
      map _.processStatus result `shouldEqual` Nothing

    it "returns what was inserted" do
      store <- liftEffect initStore
      liftEffect $ insert "a" Nothing (Pending "start") store
      result <- liftEffect $ lookupProcessStatus "a" store
      map _.processStatus result `shouldEqual` Just (Pending "start")

    it "insert overwrites an existing entry" do
      store <- liftEffect initStore
      liftEffect $ insert "a" Nothing (Pending "start") store
      liftEffect $ insert "a" Nothing Succeed store
      result <- liftEffect $ lookupProcessStatus "a" store
      map _.processStatus result `shouldEqual` Just Succeed

    it "keeps entries for different filenames separate" do
      store <- liftEffect initStore
      liftEffect $ insert "a" Nothing Succeed store
      liftEffect $ insert "b" Nothing (Failed "boom") store
      a <- liftEffect $ lookupProcessStatus "a" store
      b <- liftEffect $ lookupProcessStatus "b" store
      map _.processStatus a `shouldEqual` Just Succeed
      map _.processStatus b `shouldEqual` Just (Failed "boom")

    it "insertProcessStatus updates the status of an existing entry" do
      store <- liftEffect initStore
      liftEffect $ insert "a" Nothing (Pending "one") store
      liftEffect $ insertProcessStatus "a" (Pending "two") store
      result <- liftEffect $ lookupProcessStatus "a" store
      map _.processStatus result `shouldEqual` Just (Pending "two")

    it "insertProcessStatus does not create a missing entry" do
      store <- liftEffect initStore
      liftEffect $ insertProcessStatus "ghost" Succeed store
      result <- liftEffect $ lookupProcessStatus "ghost" store
      map _.processStatus result `shouldEqual` Nothing

    it "clearStore removes every entry" do
      store <- liftEffect initStore
      liftEffect $ insert "a" Nothing Succeed store
      liftEffect $ insert "b" Nothing Succeed store
      liftEffect $ clearStore store
      a <- liftEffect $ lookupProcessStatus "a" store
      b <- liftEffect $ lookupProcessStatus "b" store
      map _.processStatus a `shouldEqual` Nothing
      map _.processStatus b `shouldEqual` Nothing

    it "finishCompute does not re-create a job that was removed (reset)" do
      store <- liftEffect initStore
      liftEffect $ insert "a" Nothing (Pending "run") store
      liftEffect $ clearStore store
      liftEffect $ finishCompute "a" Succeed Nothing store
      result <- liftEffect $ lookupProcessStatus "a" store
      map _.processStatus result `shouldEqual` Nothing

    it "finishCompute updates the status of an existing job" do
      store <- liftEffect initStore
      liftEffect $ insert "a" Nothing (Pending "run") store
      liftEffect $ finishCompute "a" (Failed "boom") Nothing store
      result <- liftEffect $ lookupProcessStatus "a" store
      map _.processStatus result `shouldEqual` Just (Failed "boom")

    it "insert (upload) clears the produced request" do
      store <- liftEffect initStore
      liftEffect $ insert "a" Nothing Succeed store
      result <- liftEffect $ lookupProcessStatus "a" store
      map (isNothing <<< _.producedState) result `shouldEqual` Just true
