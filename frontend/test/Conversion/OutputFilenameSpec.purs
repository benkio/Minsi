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
