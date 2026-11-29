module Test.Command.YtdlpSpec where

import Prelude

import Command.Ytdlp (RawYtdlpResult, mkExecaResult)
import Data.Maybe (Maybe(..))
import Node.ChildProcess.Types (Exit(..))
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

mkRaw :: Int -> Boolean -> String -> String -> String -> RawYtdlpResult
mkRaw exitCode failed stdout stderr command =
  { stdout
  , stderr
  , exitCode
  , failed
  , command
  }

spec :: Spec Unit
spec = do
  describe "mkExecaResult" do
    it "maps successful raw result to ExecaResult" do
      let r = mkExecaResult (mkRaw 0 false "out" "" "yt-dlp https://example.com")
      show r.exit `shouldEqual` "Normally 0"
      r.exitCode `shouldEqual` Just 0
      r.stdout `shouldEqual` "out"
      r.stderr `shouldEqual` ""
      r.escapedCommand `shouldEqual` "yt-dlp https://example.com"
      r.killed `shouldEqual` false
      r.canceled `shouldEqual` false

    it "maps failed raw result to ExecaResult with stderr message" do
      let r = mkExecaResult (mkRaw 1 true "" "boom" "yt-dlp url")
      show r.exit `shouldEqual` "Normally 1"
      r.exitCode `shouldEqual` Just 1
      r.message `shouldEqual` "boom"
      r.shortMessage `shouldEqual` "boom"
      r.stderr `shouldEqual` "boom"

    it "preserves command in escapedCommand" do
      let r = mkExecaResult (mkRaw 0 false "" "" "cmd --flag")
      r.escapedCommand `shouldEqual` "cmd --flag"
