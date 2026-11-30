module Test.Api.StatusResponseSpec where

import Prelude

import Data.Maybe (Maybe(..))
import Domain.ProcessStatus (ProcessStatus(..), pending)
import Response.StatusResponse (buildResponse)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = describe "buildResponse" do
  it "reports pending progress" do
    buildResponse (Pending "Video Download / Extraction" (Just 42.0))
      `shouldEqual` { status: "Pending", description: "Video Download / Extraction", progress: Just 42.0 }

  it "has no progress for a plain pending step" do
    (buildResponse (pending "Loop")).progress `shouldEqual` Nothing

  it "has no progress for terminal statuses" do
    (buildResponse Succeed).progress `shouldEqual` Nothing
    (buildResponse (Failed "boom")).progress `shouldEqual` Nothing
