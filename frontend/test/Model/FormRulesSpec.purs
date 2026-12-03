module Test.Model.FormRulesSpec where

import Prelude

import Model.FormRules (needsUploadAfterReset, subtitlesPanelVisible)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = do
  describe "subtitlesPanelVisible" do
    it "is visible when results are visible and reverse loop is off" $
      subtitlesPanelVisible true false `shouldEqual` true
    it "is hidden when reverse loop is on" $
      subtitlesPanelVisible true true `shouldEqual` false
    it "is hidden while the results are not visible" do
      subtitlesPanelVisible false false `shouldEqual` false
      subtitlesPanelVisible false true `shouldEqual` false

  describe "needsUploadAfterReset" do
    it "marks a chosen local file for upload" $
      needsUploadAfterReset true true `shouldEqual` true
    it "does not mark a local source without a chosen file" $
      needsUploadAfterReset true false `shouldEqual` false
    it "does not mark web sources" do
      needsUploadAfterReset false true `shouldEqual` false
      needsUploadAfterReset false false `shouldEqual` false
