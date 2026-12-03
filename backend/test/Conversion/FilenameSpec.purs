module Test.Conversion.FilenameSpec where

import Prelude

import Conversion.Filename (buildUploadedFilename, extractBaseName, extractFileExt, isSafeFileName)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = do
  describe "extractFileExt" do
    it "extracts .mp4 extension" $
      extractFileExt "video.mp4" `shouldEqual` ".mp4"

    it "extracts .txt extension" $
      extractFileExt "file.txt" `shouldEqual` ".txt"

    it "handles multiple dots by taking from the first dot" $
      extractFileExt "my.file.tar.gz" `shouldEqual` ".file.tar.gz"

    it "returns empty string when no extension" $
      extractFileExt "noext" `shouldEqual` ""

  describe "extractBaseName" do
    it "extracts base name before extension" $
      extractBaseName "video.mp4" `shouldEqual` "video"

    it "extracts base name with multiple dots" $
      extractBaseName "my.file.tar.gz" `shouldEqual` "my"

    it "returns whole string when no extension" $
      extractBaseName "noext" `shouldEqual` "noext"

  describe "buildUploadedFilename" do
    it "builds uploaded filename with extension" $
      buildUploadedFilename "video" ".mp4" `shouldEqual` "video_uploaded.mp4"

    it "builds uploaded filename without extension" $
      buildUploadedFilename "file" "" `shouldEqual` "file_uploaded"

  describe "isSafeFileName" do
    it "accepts plain file names" do
      isSafeFileName "video.mp4" `shouldEqual` true
      isSafeFileName "my.file.tar.gz" `shouldEqual` true
      isSafeFileName "noext" `shouldEqual` true
      isSafeFileName "a..b.mp4" `shouldEqual` true

    it "rejects empty and dot-only names" do
      isSafeFileName "" `shouldEqual` false
      isSafeFileName "." `shouldEqual` false
      isSafeFileName ".." `shouldEqual` false

    it "rejects path separators" do
      isSafeFileName "../evil.mp4" `shouldEqual` false
      isSafeFileName "dir/evil.mp4" `shouldEqual` false
      isSafeFileName "/etc/passwd" `shouldEqual` false
      isSafeFileName "..\\evil.mp4" `shouldEqual` false
      isSafeFileName "dir\\evil.mp4" `shouldEqual` false

    it "rejects control and escape characters" do
      isSafeFileName "bad\x00name.mp4" `shouldEqual` false
      isSafeFileName "bad\x1bname.mp4" `shouldEqual` false
      isSafeFileName "bad\nname.mp4" `shouldEqual` false
      isSafeFileName "bad\x7fname.mp4" `shouldEqual` false

    it "rejects names with an empty base name" do
      isSafeFileName ".hidden.mp4" `shouldEqual` false
      isSafeFileName ".mp4" `shouldEqual` false
      isSafeFileName "..." `shouldEqual` false

    it "still accepts names with a non-empty base name" do
      isSafeFileName "ok.mp4" `shouldEqual` true
      isSafeFileName "pino_Clip.mov" `shouldEqual` true
