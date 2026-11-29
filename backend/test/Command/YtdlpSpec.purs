module Test.Command.YtdlpSpec where

import Prelude

import Command.Ytdlp.Progress (parsePercent)
import Data.Maybe (Maybe(..))
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = do
  describe "yt-dlp progress parsing" do
    it "reads a percentage from a progress line" do
      parsePercent "[download]  42.5% of 10.00MiB" `shouldEqual` Just 42.5

    it "returns Nothing for lines without a percentage" do
      parsePercent "[download] Destination: video.mp4" `shouldEqual` Nothing
