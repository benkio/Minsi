module Test.Conversion.OutputFilenameSpec where

import Prelude

import Conversion.OutputFilename (normalizeOutputFilename)
import Validations.ClipValidation (isValidOutputName)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

spec :: Spec Unit
spec = do
  describe "normalizeOutputFilename" do
    it "capitalizes first character when no known prefix" $
      normalizeOutputFilename "myfile" `shouldEqual` "Myfile"

    it "preserves known prefix and capitalizes the rest" $
      normalizeOutputFilename "rphjb_hello" `shouldEqual` "rphjb_Hello"

    it "handles prefix-only input" $
      normalizeOutputFilename "rphjb_" `shouldEqual` "rphjb_"

    it "capitalizes single character input" $
      normalizeOutputFilename "a" `shouldEqual` "A"

    it "handles already capitalized input" $
      normalizeOutputFilename "Already" `shouldEqual` "Already"

    it "keeps an unknown prefix and capitalizes the part after the first underscore" $
      normalizeOutputFilename "foo_bar" `shouldEqual` "foo_Bar"

    it "leaves an already normalized unknown-prefix name unchanged" $
      normalizeOutputFilename "foo_Bar" `shouldEqual` "foo_Bar"

    it "only splits at the first underscore for an unknown prefix" $
      normalizeOutputFilename "foo_bar_baz" `shouldEqual` "foo_Bar_baz"

    it "produces a valid output name for an unknown prefix (raw valid name stays valid after normalization)" $
      isValidOutputName (normalizeOutputFilename "foo_Bar") `shouldEqual` true

    it "never turns a raw-valid name into an invalid one (normalisation is the identity on valid names)" $
      let
        valid = [ "pino_Clip", "pino_Giffy", "pino_GifClip", "pino_Clipgif", "xah_Hello1", "rphjb_Hello", "a_1Test" ]
      in
        map (\n -> isValidOutputName n && isValidOutputName (normalizeOutputFilename n) && normalizeOutputFilename n == n) valid
          `shouldEqual` map (const true) valid

    it "rejects names whose normalised form ends in Gif, raw or normalised" $
      map (\n -> isValidOutputName n || isValidOutputName (normalizeOutputFilename n)) [ "pino_gif", "pino_Gif", "pino_clipGif", "pino_ClipGif" ]
        `shouldEqual` [ false, false, false, false ]
