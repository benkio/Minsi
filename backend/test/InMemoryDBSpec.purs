module Test.InMemoryDBSpec where

import Prelude

import Data.Maybe (Maybe(..))
import Domain.ProcessStatus (ProcessStatus(..))
import Effect.Class (liftEffect)
import InMemoryDB (clearStore, initStore, insert, insertProcessStatus, lookupProcessStatus)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = do
  describe "InMemoryDB" do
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
