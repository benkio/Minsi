module Test.Model.ProcessStatusSpec where

import Data.Maybe (Maybe(..))
import Domain.ProcessStatus (ProcessStatus(..), isFinished, statusFromResponse)
import Prelude
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = do
  describe "isFinished" do
    it "returns false for Pending" do
      isFinished (Pending "still running") `shouldEqual` false

    it "returns true for Succeed" do
      isFinished Succeed `shouldEqual` true

    it "returns true for Failed" do
      isFinished (Failed "") `shouldEqual` true

    it "returns true for Cancelled" do
      isFinished Cancelled `shouldEqual` true

  describe "statusFromResponse" do
    it "decodes a Cancelled status" do
      statusFromResponse { status: "Cancelled", description: "" } `shouldEqual` Just Cancelled

    it "decodes statuses with their descriptions" do
      statusFromResponse { status: "Pending", description: "MP3 extraction" } `shouldEqual` Just (Pending "MP3 extraction")

    it "returns Nothing for an unknown status" do
      statusFromResponse { status: "Unknown", description: "" } `shouldEqual` Nothing

  describe "show" do
    it "hides LocalFileUploaded payload in status string" do
      show (LocalFileUploaded "tmp.mp4") `shouldEqual` "LocalFileUploaded"

    it "hides Failed payload in status string" do
      show (Failed "some backend error") `shouldEqual` "Failed"
