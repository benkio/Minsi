module Test.Controller.UploadControllerSpec where

import Prelude

import Controller.UploadController (_getUploadedFileBuffer, _getUploadedFileOriginalName, uploadAllowed)
import Data.Maybe (Maybe(..))
import Data.Nullable (toMaybe)
import Node.Express.Types (Request)
import Unsafe.Coerce (unsafeCoerce)
import Domain.ProcessStatus (ProcessStatus(..))
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = do
  describe "uploadAllowed" do
    it "accepts an upload when there is no job" do
      uploadAllowed Nothing `shouldEqual` true

    it "rejects an upload while the job is pending" do
      uploadAllowed (Just (Pending "Starting Computing")) `shouldEqual` false

    it "accepts an upload once the job is finished" do
      uploadAllowed (Just Succeed) `shouldEqual` true
      uploadAllowed (Just (Failed "boom")) `shouldEqual` true
      uploadAllowed (Just (LocalFileUploaded "x")) `shouldEqual` true

  describe "uploaded file accessors" do
    it "yield nothing when the request has no file (no crash)" do
      let req = unsafeCoerce {} :: Request
      toMaybe (_getUploadedFileOriginalName req) `shouldEqual` Nothing
      map (const unit) (toMaybe (_getUploadedFileBuffer req)) `shouldEqual` Nothing
