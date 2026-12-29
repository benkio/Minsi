module Test.Handlers.ShareTargetSpec where

import Prelude

import Data.Maybe (Maybe(..))
import Handlers.Global.ShareTargetHandler (extractSharedUrl)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = describe "shared link from the Web Share Target" do
  -- obligation: rule-success.PageOpenedWithSharedLink
  it "rule-success.PageOpenedWithSharedLink: takes the url field when it holds a link" do
    extractSharedUrl [ "https://youtu.be/abc123", "", "" ] `shouldEqual` Just "https://youtu.be/abc123"

  -- obligation: rule-success.PageOpenedWithSharedLink
  it "rule-success.PageOpenedWithSharedLink: finds the link inside the shared text when the url field is empty" do
    extractSharedUrl [ "", "Funny clip https://youtu.be/abc123?si=x", "Funny clip" ]
      `shouldEqual` Just "https://youtu.be/abc123?si=x"

  -- obligation: rule-success.PageOpenedWithSharedLink
  it "rule-success.PageOpenedWithSharedLink: prefers the url field over the text" do
    extractSharedUrl [ "https://youtu.be/one", "see https://youtu.be/two", "" ] `shouldEqual` Just "https://youtu.be/one"

  -- obligation: rule-failure.PageOpenedWithSharedLink.1
  it "rule-failure.PageOpenedWithSharedLink.1: finds nothing when no field holds a link" do
    extractSharedUrl [ "", "just words", "a title" ] `shouldEqual` Nothing
